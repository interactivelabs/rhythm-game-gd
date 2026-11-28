extends Node
## Global game state (autoloaded as `GameManager`).

signal scroll_speed_changed(speed: float)
signal score_changed(score: int)
signal health_changed(health: int, max_health: int)
## Emitted once per whole second of run time (not every frame).
signal run_seconds_changed(seconds: int)
## Emitted when the run starts (the player pressed right).
signal run_started
## Emitted when the run is over and the world stops. completed = true when the
## level was finished (the song ended), false when health reached 0. A
## finished level doesn't end the run yet: the player picks Next Level
## (next_level()) or End Run.
signal run_ended(completed: bool)
## Emitted once when night falls; fade_time is how long the change takes, so
## night-only things (e.g. building campfires) can fade in along with it.
signal night_started(fade_time: float)

## Tilemap rows of the canyon the player can move between (top to bottom).
const LANE_ROWS: Array[int] = [3, 4, 5]
## Lane the player starts in (index into LANE_ROWS) - the middle row.
const START_LANE := 1
## Vertical nudge applied to every lane (negative = up), so the player's feet
## don't sit too close to the plateau edge on the bottom lane.
const LANE_Y_OFFSET := -15.0
## Starting speed (pixels/second) at which the world scrolls right-to-left.
const BASE_SCROLL_SPEED := 300.0
const START_HEALTH := 100
const MAX_HEALTH := 100

## Current world scroll speed in pixels/second. Everything that fakes forward
## motion (terrain, decorations, pickups) follows it, so raising it speeds up
## the whole level at once. Stays at 0 until start_run() is called.
var scroll_speed: float = 0.0:
	set(value):
		if value == scroll_speed:
			return
		scroll_speed = value
		scroll_speed_changed.emit(scroll_speed)
## Difficulty knob: multiplies every speed increase (e.g. the speed_gain of
## collected pickups). 1 = normal, 2 = speed ramps up twice as fast, 0 = the
## world never speeds up. Exported so it shows in the Remote inspector while
## testing.
@export_range(0.0, 10.0, 0.05, "or_greater") var speed_scaling: float = 1.0
## Extra speed_scaling per level after the first: 0.5 = level 2 speeds up 1.5x
## as fast as level 1, level 3 2x, and so on (see difficulty()).
@export_range(0.0, 5.0, 0.05, "or_greater") var difficulty_per_level: float = 0.5
## Level of the current run, 0 = the first. Picks the song (see Music) and the
## difficulty. Score, health and run time carry over from level to level.
var level := 0
## Score when the current level started, so per-level things (e.g. night falling
## after enough gold) can count only this level's gold (see level_score()).
var level_start_score := 0
## True while the start screen is up (only when the game first launches). No
## run can start and the player can't move until it's dismissed.
var start_screen_open := true
## True once the player has started the run (pressed right), until it ends.
var is_running := false
## True once the run has ended (finished or died). A new run needs a restart.
var is_over := false
## True if the run ended by finishing the level (the song played to the end).
var level_completed := false
## True once night has fallen this run (see NightOverlay).
var is_night := false
var _night_start_ms := 0
var _night_fade_time := 0.0
## Points from collected gold.
var score := 0
var health := START_HEALTH
## Seconds since the run started.
var run_time := 0.0
## Global y position of each lane's centre, filled by register_lanes().
var lane_y: Array[float] = []


func _process(delta: float) -> void:
	if not is_running:
		return
	var before := int(run_time)
	run_time += delta
	var now := int(run_time)
	if now != before:
		run_seconds_changed.emit(now)


## Starts the run: the world begins scrolling. Does nothing if already running
## or while the start screen is up.
func start_run() -> void:
	if is_running or is_over or start_screen_open:
		return
	is_running = true
	scroll_speed = BASE_SCROLL_SPEED
	run_started.emit()


## Puts every value back to the start of a new run (level 1). Call before
## reloading the level scene (GameManager is an autoload, so it outlives the scene).
func reset() -> void:
	_reset_level_state()
	level = 0
	level_start_score = 0
	run_time = 0.0
	score = 0
	health = START_HEALTH


## Moves on to the next level of the same run: score, health and run time are
## kept, the difficulty goes up. Call before reloading the level scene.
func next_level() -> void:
	_reset_level_state()
	level += 1
	level_start_score = score


## Speed-up multiplier of the current level: 1 on level 1, then
## difficulty_per_level more on each following level.
func difficulty() -> float:
	return 1.0 + level * difficulty_per_level


## Gold collected in the current level only.
func level_score() -> int:
	return score - level_start_score


## Clears what belongs to a single level (shared by reset() and next_level()).
func _reset_level_state() -> void:
	is_running = false
	is_over = false
	level_completed = false
	is_night = false
	scroll_speed = 0.0
	lane_y.clear()


## The level was finished (the song ended).
func complete_level() -> void:
	end_run(true)


## Ends the run: the world stops scrolling and the run timer freezes.
## completed = true if the level was finished, false if the player died.
func end_run(completed := false) -> void:
	if not is_running:
		return
	is_running = false
	is_over = true
	level_completed = completed
	scroll_speed = 0.0
	run_ended.emit(completed)


func add_score(amount: int) -> void:
	if amount == 0:
		return
	score += amount
	score_changed.emit(score)


## Changes health by amount (negative to damage), clamped to 0..MAX_HEALTH.
## Ignored once the run is over (nothing can hurt or heal you after the end).
func change_health(amount: int) -> void:
	if is_over:
		return
	var new_health := clampi(health + amount, 0, MAX_HEALTH)
	if new_health == health:
		return
	health = new_health
	health_changed.emit(health, MAX_HEALTH)
	if health == 0:
		end_run()


## Applies a collected pickup's effects.
func collect(pickup: PickupData) -> void:
	if is_over:
		return
	add_score(pickup.score)
	change_health(pickup.heal)
	add_speed(pickup.speed_gain)


## Speeds the world up by amount px/s, scaled by speed_scaling and the level's
## difficulty(). Only while running.
func add_speed(amount: float) -> void:
	if not is_running or amount == 0.0:
		return
	scroll_speed += amount * speed_scaling * difficulty()


## Makes it night (once per run). Things that change at night listen to
## night_started or check is_night when they appear.
func start_night(fade_time: float) -> void:
	if is_night:
		return
	is_night = true
	_night_start_ms = Time.get_ticks_msec()
	_night_fade_time = fade_time
	night_started.emit(fade_time)


## How far night has fallen: 0 = day, 1 = full night, easing in and out over
## the fade time. One shared value, so everything that changes at night (the
## colour grade, campfires, ...) stays in step, even things that only appear
## halfway through the fade.
func night_amount() -> float:
	if not is_night:
		return 0.0
	if _night_fade_time <= 0.0:
		return 1.0
	var t := clampf((Time.get_ticks_msec() - _night_start_ms) / 1000.0 / _night_fade_time, 0.0, 1.0)
	return 0.5 - 0.5 * cos(PI * t)


## Multiplies the world speed by factor (e.g. 0.8 to slow down by 20%), never
## going below BASE_SCROLL_SPEED. Only while running.
func scale_speed(factor: float) -> void:
	if not is_running:
		return
	scroll_speed = maxf(BASE_SCROLL_SPEED, scroll_speed * factor)


## Computes lane positions from the given tilemap layer.
func register_lanes(layer: TileMapLayer) -> void:
	lane_y.clear()
	for row in LANE_ROWS:
		lane_y.append(layer.to_global(layer.map_to_local(Vector2i(0, row))).y + LANE_Y_OFFSET)


func lane_count() -> int:
	return lane_y.size()


func get_lane_y(lane: int) -> float:
	return lane_y[clampi(lane, 0, lane_y.size() - 1)]

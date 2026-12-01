extends CanvasLayer
## Shown when a level ends.
##
## Level finished (the song played to the end): "Level N Complete!" with the
## run's gold and time so far, and Next Level (next song, faster speed-up,
## keeping gold and health) or Restart Run (back to level 1).
##
## Health ran out: "Game Over". That's the end of the run, so the player types a
## name, which adds the run to the Leaderboard; the screen then shows the top
## scores with the new one highlighted, and Restart Run / Quit.
##
## Like the HUD, it only reacts to GameManager's signals.

## Seconds to wait after the run ends before the screen appears, so the
## player sees what happened (e.g. the death) first.
@export var show_delay_lost: float = 1.0
@export var show_delay_won: float = 0.4
## Seconds the screen takes to fade in.
@export var fade_time: float = 0.35
## %d is replaced by the level number.
@export var win_title: String = "Level %d Complete!"
@export var lose_title: String = "Game Over"
## Leaderboard rows shown (the player's own row is added below if lower).
@export var leaderboard_rows: int = 5

## Brightness of the keyboard-focused button, so it's clear which one Enter hits.
const FOCUS_TINT := Color(1.2, 1.2, 1.2)

@onready var root: Control = $Root
@onready var ribbon: PanelContainer = %Ribbon
@onready var title_label: Label = %TitleLabel
@onready var score_label: Label = %ScoreLabel
@onready var time_label: Label = %TimeLabel
@onready var name_entry: Control = %NameEntry
@onready var name_edit: LineEdit = %NameEdit
@onready var save_button: Button = %SaveButton
@onready var scores: GridContainer = %Scores
@onready var next_level_button: Button = %NextLevelButton
@onready var restart_button: Button = %RestartButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	hide()
	GameManager.run_ended.connect(_on_run_ended)
	next_level_button.pressed.connect(_on_next_level_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	save_button.pressed.connect(_submit_name)
	name_edit.text_submitted.connect(_submit_name.unbind(1))
	name_edit.max_length = Leaderboard.MAX_NAME_LENGTH
	for button: Button in [next_level_button, restart_button, quit_button, save_button]:
		button.focus_entered.connect(func(): button.modulate = FOCUS_TINT)
		button.focus_exited.connect(func(): button.modulate = Color.WHITE)


func _on_run_ended(completed: bool) -> void:
	title_label.text = (win_title % (GameManager.level + 1)) if completed else lose_title
	ribbon.theme_type_variation = &"WinRibbon" if completed else &"LoseRibbon"
	score_label.text = str(GameManager.score)
	time_label.text = _format_time(GameManager.run_time)
	scores.visible = false
	name_entry.visible = not completed
	next_level_button.visible = completed
	# Quitting makes no sense in a browser tab, and mid-run there's Restart Run.
	quit_button.visible = not completed and not OS.has_feature("web")
	# The main choice is blue: Next Level on a win, Restart Run after dying.
	restart_button.theme_type_variation = &"RedButton" if completed else &"BlueButton"

	await get_tree().create_timer(show_delay_won if completed else show_delay_lost).timeout
	root.modulate.a = 0.0
	show()
	create_tween().tween_property(root, "modulate:a", 1.0, fade_time)
	if completed:
		next_level_button.grab_focus()
	else:
		name_edit.grab_focus()


## Saves the run under the typed name and swaps the name entry for the scores.
func _submit_name() -> void:
	if not name_entry.visible:
		return
	var rank := Leaderboard.add_entry(name_edit.text, GameManager.score, GameManager.run_time, GameManager.level + 1)
	name_entry.hide()
	_show_scores(rank)
	restart_button.grab_focus()


## Fills the scores grid (rank, name, level, gold, time), highlighting `highlight`.
func _show_scores(highlight: int) -> void:
	for child in scores.get_children():
		scores.remove_child(child)
		child.queue_free()
	var shown := mini(leaderboard_rows, Leaderboard.entries.size())
	for rank in shown:
		_add_score_row(rank, rank == highlight)
	if highlight >= shown:
		_add_score_row(highlight, true)
	scores.show()


func _add_score_row(rank: int, highlighted: bool) -> void:
	var entry: Dictionary = Leaderboard.entries[rank]
	var cells := ["%d." % (rank + 1), entry.name, "Lv %d" % entry.get("level", 1), str(entry.score), _format_time(entry.time)]
	for i in cells.size():
		var label := Label.new()
		label.text = cells[i]
		label.theme_type_variation = &"ScoreRowHighlight" if highlighted else &"ScoreRowLabel"
		# Numbers line up on the right, the name on the left.
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 1 else HORIZONTAL_ALIGNMENT_RIGHT
		scores.add_child(label)


## Run time as mm:ss.
static func _format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%02d:%02d" % [floori(s / 60.0), s % 60]


func _on_next_level_pressed() -> void:
	GameManager.next_level()
	get_tree().reload_current_scene()


## Throws the current run away and starts a new one from level 1.
func _on_restart_pressed() -> void:
	GameManager.reset()
	get_tree().reload_current_scene()


func _on_quit_pressed() -> void:
	get_tree().quit()

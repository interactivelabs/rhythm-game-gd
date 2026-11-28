extends CanvasLayer
## Title screen shown over the level when the game first launches: the game's
## name, the controls and a Start Run button. The paused world shows behind it.
##
## Only appears once per session (GameManager.start_screen_open): Next Level and
## Restart Run reload the level and go straight back into play. While it's up,
## GameManager won't start a run and the player can't move.
##
## Start Run (or pressing right, the in-game "go" key) closes it and starts the run.

@export var game_title: String = "Rhythm Run"
## Seconds the screen takes to fade out when the run starts.
@export var fade_time: float = 0.25

## Brightness of the keyboard-focused button, so it's clear which one Enter hits.
const FOCUS_TINT := Color(1.2, 1.2, 1.2)

@onready var root: Control = $Root
@onready var title_label: Label = %TitleLabel
@onready var start_button: Button = %StartButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	if not GameManager.start_screen_open:
		queue_free()
		return
	title_label.text = game_title
	start_button.pressed.connect(_start)
	quit_button.pressed.connect(func(): get_tree().quit())
	# Quitting makes no sense in a browser tab.
	quit_button.visible = not OS.has_feature("web")
	for button: Button in [start_button, quit_button]:
		button.focus_entered.connect(func(): button.modulate = FOCUS_TINT)
		button.focus_exited.connect(func(): button.modulate = Color.WHITE)
	start_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_right"):
		get_viewport().set_input_as_handled()
		_start()


func _start() -> void:
	if not GameManager.start_screen_open:
		return
	GameManager.start_screen_open = false
	GameManager.start_run()
	set_process_unhandled_input(false)
	var tween := create_tween()
	tween.tween_property(root, "modulate:a", 0.0, fade_time)
	tween.tween_callback(queue_free)

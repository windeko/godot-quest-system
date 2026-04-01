extends HBoxContainer

const COLOR_GREEN := Color("4caf50")
const COLOR_CYAN := Color("00c8ff")
const COLOR_MUTED := Color("4a5a75")
const COLOR_PRIMARY := Color("e8edf5")

@onready var _status_icon: Label = %StatusIcon
@onready var _status_circle: PanelContainer = %StatusCircle
@onready var _step_name: Label = %StepName
@onready var _hint_button: Button = %HintButton

var _hint_text: String = ""


func setup(step: Dictionary) -> void:
	var status: String = step.get("status", "LOCKED")
	var name_text: String = step.get("name", "")
	_hint_text = step.get("hint", "")

	match status:
		"COMPLETED":
			_status_icon.text = "✓"
			_status_icon.add_theme_color_override("font_color", COLOR_GREEN)
			_style_circle(COLOR_GREEN, true)
			_step_name.text = name_text
			_step_name.add_theme_color_override("font_color", COLOR_MUTED)
		"ACTIVE":
			_status_icon.text = ""
			_style_circle(COLOR_CYAN, false)
			var dot := TextureRect.new()
			dot.texture = preload("res://assets/textures/glowing_circle.png")
			dot.custom_minimum_size = Vector2(15, 15)
			dot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			dot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			dot.modulate = COLOR_CYAN
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_status_circle.add_child(dot)
			_status_circle.sort_children.connect(func() -> void:
				dot.size = dot.custom_minimum_size
				dot.position = (_status_circle.size - dot.size) / 2
			)
			_step_name.text = name_text
			_step_name.add_theme_color_override("font_color", COLOR_PRIMARY)
		"LOCKED", _:
			_status_icon.text = ""
			_style_circle(COLOR_MUTED, false)
			_step_name.text = "..."
			_step_name.add_theme_color_override("font_color", COLOR_MUTED)

	_hint_button.visible = not _hint_text.is_empty() and status != "LOCKED"
	if status == "LOCKED":
		modulate.a = 0.4


func _style_circle(color: Color, filled: bool) -> void:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(5)
	style.bg_color = Color(color, 0.15) if filled else Color.TRANSPARENT
	style.border_color = color
	style.set_border_width_all(2)
	_status_circle.add_theme_stylebox_override("panel", style)


func _ready() -> void:
	_hint_button.pressed.connect(_on_hint_pressed)


func _on_hint_pressed() -> void:
	if _hint_text.is_empty():
		return
	NotificationManager.show_notification(&"atlas_hint", "ATLAS", _hint_text)

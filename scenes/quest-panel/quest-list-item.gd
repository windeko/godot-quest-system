extends PanelContainer

signal selected(quest_id: String)

const COLOR_GOLD := Color("ffc107")
const COLOR_CYAN := Color("00c8ff")
const COLOR_PRIMARY := Color("e8edf5")
const COLOR_SECONDARY := Color("8a9bb5")
const COLOR_MUTED := Color("4a5a75")
const COLOR_ACCENT_DIM := Color(0, 0.784, 1, 0.15)
const COLOR_BORDER := Color(0, 0.784, 1, 0.25)

@onready var _type_badge: Label = %TypeBadge
@onready var _progress_count: Label = %ProgressCount
@onready var _title: Label = %Title
@onready var _progress_bar: ProgressBar = %ProgressBar

var quest_id: String = ""
var quest_type: String = "SIDE"
var _is_selected: bool = false


func setup(quest: Dictionary) -> void:
	quest_id = quest.get("id", "")
	quest_type = quest.get("type", "SIDE")
	_title.text = quest.get("title", "")

	_type_badge.text = quest_type
	_style_badge(COLOR_GOLD if quest_type == "MAIN" else COLOR_CYAN)

	var steps: Array = quest.get("steps", [])
	var visible_steps: Array = steps.filter(func(s: Dictionary) -> bool: return not s.get("hidden", false))
	var completed: int = visible_steps.filter(func(s: Dictionary) -> bool: return s.get("status", "") == "COMPLETED").size()
	var total: int = visible_steps.size()
	_progress_count.text = "%d/%d" % [completed, total]
	_progress_bar.max_value = total
	_progress_bar.value = completed

	# Gold fill for MAIN, cyan for SIDE
	var fill_color: Color = COLOR_GOLD if quest_type == "MAIN" else COLOR_CYAN
	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill_color
	fill_style.set_corner_radius_all(1)
	_progress_bar.add_theme_stylebox_override("fill", fill_style)


func set_selected(is_selected: bool) -> void:
	_is_selected = is_selected
	_apply_panel_style()
	_title.add_theme_color_override("font_color", COLOR_PRIMARY if is_selected else COLOR_SECONDARY)


func _style_badge(color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.15)
	style.border_color = Color(color, 0.3)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	_type_badge.add_theme_stylebox_override("normal", style)
	_type_badge.add_theme_color_override("font_color", color)


func _apply_panel_style() -> void:
	var style := StyleBoxFlat.new()
	if _is_selected:
		style.bg_color = COLOR_ACCENT_DIM
		style.border_color = COLOR_BORDER
		style.set_border_width_all(1)
	else:
		style.bg_color = Color.TRANSPARENT
		style.border_color = Color.TRANSPARENT
	style.set_corner_radius_all(3)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", style)


func _ready() -> void:
	gui_input.connect(_on_gui_input)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_panel_style()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		selected.emit(quest_id)

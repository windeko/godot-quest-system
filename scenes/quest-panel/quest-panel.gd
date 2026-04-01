extends CanvasLayer

@export var show_quest_button: bool = true

@onready var _button_bar: HBoxContainer = %ButtonBar
@onready var _quest_button: PanelContainer = %QuestButton
@onready var _cargo_button: PanelContainer = %CargoButton
@onready var _map_button: PanelContainer = %MapButton
@onready var _overlay: Control = %Overlay
@onready var _panel: PanelContainer = %Panel
@onready var _close_button: Button = %CloseButton
@onready var _quest_list_container: VBoxContainer = %QuestListContainer
@onready var _detail_container: VBoxContainer = %DetailContainer
@onready var _empty_state: Control = %EmptyState
@onready var _detail_type_badge: Label = %DetailTypeBadge
@onready var _detail_status: Label = %DetailStatus
@onready var _detail_title: Label = %DetailTitle
@onready var _detail_description: Label = %DetailDescription
@onready var _steps_container: VBoxContainer = %StepsContainer
@onready var _rewards_container: HFlowContainer = %RewardsContainer
@onready var _abandon_button: Button = %AbandonButton

var _quest_list_scene: PackedScene = preload("res://scenes/ui/quest-panel/quest-list-item.tscn")
var _step_scene: PackedScene = preload("res://scenes/ui/quest-panel/quest-step-item.tscn")

var _is_open: bool = false
var _selected_quest_id: String = ""
var _list_items: Array[Node] = []

const COLOR_GOLD := Color("ffc107")
const COLOR_CYAN := Color("00c8ff")
const COLOR_GREEN := Color("4caf50")
const COLOR_PURPLE := Color("bb86fc")
const COLOR_ORANGE := Color("ff9800")
const COLOR_PRIMARY := Color("e8edf5")
const COLOR_MUTED := Color("4a5a75")

func _ready() -> void:
	layer = 3
	_overlay.visible = false
	_button_bar.visible = show_quest_button

	_quest_button.gui_input.connect(_on_quest_button_input)
	_quest_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cargo_button.gui_input.connect(_on_cargo_button_input)
	_cargo_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_map_button.gui_input.connect(_on_map_button_input)
	_map_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_close_button.pressed.connect(close)
	_abandon_button.pressed.connect(_on_abandon_pressed)
	_populate_quest_list()
	_show_empty()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_quest_log"):
		if _is_open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif _is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if _is_open:
		return
	_populate_quest_list()
	_show_empty()
	_selected_quest_id = ""
	_is_open = true
	get_tree().paused = true
	_overlay.visible = true
	_overlay.modulate.a = 0.0
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_overlay, "modulate:a", 1.0, 0.2).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_overlay, "modulate:a", 0.0, 0.15)
	tween.tween_callback(func() -> void:
		_overlay.visible = false
		get_tree().paused = false
	)


func _on_quest_button_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		open()


func _on_cargo_button_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var cargo_hold: Node = get_parent().get_node_or_null("CargoHold")
		if cargo_hold and cargo_hold.has_method("toggle"):
			cargo_hold.toggle()


func _on_map_button_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var galaxy_map: Node = get_parent().get_node_or_null("GalaxyMap")
		if galaxy_map and galaxy_map.has_method("toggle"):
			galaxy_map.toggle()


func _populate_quest_list() -> void:
	for child: Node in _quest_list_container.get_children():
		child.queue_free()
	_list_items.clear()

	var quests: Array[Dictionary] = QuestManager.get_active_quests_for_ui()
	for quest: Dictionary in quests:
		var item: PanelContainer = _quest_list_scene.instantiate()
		_quest_list_container.add_child(item)
		item.setup(quest)
		item.selected.connect(_on_quest_selected)
		_list_items.append(item)


func _on_quest_selected(quest_id: String) -> void:
	_selected_quest_id = quest_id
	for item: Node in _list_items:
		item.set_selected(item.quest_id == quest_id)

	var quest: Dictionary = _find_quest(quest_id)
	if quest.is_empty():
		_show_empty()
		return
	_show_detail(quest)


func _find_quest(quest_id: String) -> Dictionary:
	for q: Dictionary in QuestManager.get_active_quests_for_ui():
		if q.get("id", "") == quest_id:
			return q
	return {}


func _show_empty() -> void:
	_detail_container.visible = false
	_empty_state.visible = true


func _show_detail(quest: Dictionary) -> void:
	_empty_state.visible = false
	_detail_container.visible = true

	var quest_type: String = quest.get("type", "SIDE")

	# Type badge
	_detail_type_badge.text = quest_type
	var badge_color: Color = COLOR_GOLD if quest_type == "MAIN" else COLOR_CYAN
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(badge_color, 0.15)
	badge_style.border_color = Color(badge_color, 0.3)
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(2)
	badge_style.content_margin_left = 10.0
	badge_style.content_margin_right = 10.0
	badge_style.content_margin_top = 2.0
	badge_style.content_margin_bottom = 2.0
	_detail_type_badge.add_theme_stylebox_override("normal", badge_style)
	_detail_type_badge.add_theme_color_override("font_color", badge_color)

	# Status — green for ACTIVE per spec
	var status: String = quest.get("status", "ACTIVE")
	_detail_status.text = status
	_detail_status.add_theme_color_override("font_color", COLOR_GREEN if status == "ACTIVE" else COLOR_MUTED)

	# Title + Description
	_detail_title.text = quest.get("title", "")
	_detail_description.text = quest.get("description", "")

	# Steps
	for child: Node in _steps_container.get_children():
		child.queue_free()
	var steps: Array = quest.get("steps", [])
	for step: Dictionary in steps:
		if step.get("hidden", false):
			continue
		var step_item: HBoxContainer = _step_scene.instantiate()
		_steps_container.add_child(step_item)
		step_item.setup(step)

	# Rewards
	for child: Node in _rewards_container.get_children():
		child.queue_free()
	var rewards: Array = quest.get("rewards", [])
	for reward: Dictionary in rewards:
		var tag: Label = _create_reward_tag(reward)
		_rewards_container.add_child(tag)

	# Abandon only for SIDE quests
	_abandon_button.visible = quest_type == "SIDE"


func _format_amount(reward: Dictionary) -> String:
	var amount: int = int(reward.get("amount", 0))
	var amount_max: int = int(reward.get("amount_max", 0))
	if amount_max > 0 and amount_max != amount:
		return "%d-%d" % [amount, amount_max]
	return "+%d" % amount


func _create_reward_tag(reward: Dictionary) -> Label:
	var reward_type: String = reward.get("type", "XP")
	var color: Color
	var icon_char: String
	var label_text: String

	match reward_type:
		"XP":
			color = COLOR_PURPLE
			icon_char = "✦"
			label_text = "%s XP" % _format_amount(reward)
		"MONEY":
			color = COLOR_GOLD
			icon_char = "●"
			label_text = "%s c" % _format_amount(reward)
		"FACTION_REP":
			color = COLOR_CYAN
			icon_char = "▲"
			label_text = "%s %s" % [_format_amount(reward), reward.get("target", "")]
		"CREW_TRUST":
			color = COLOR_GREEN
			icon_char = "♥"
			label_text = "%s %s" % [_format_amount(reward), reward.get("target", "")]
		"ITEM":
			color = COLOR_ORANGE
			icon_char = "■"
			label_text = str(reward.get("target", ""))
		"UNLOCK":
			color = COLOR_CYAN
			icon_char = "⚿"
			label_text = str(reward.get("target", ""))
		_:
			color = COLOR_CYAN
			icon_char = "•"
			label_text = str(reward)

	var tag := Label.new()
	tag.text = "%s %s" % [icon_char, label_text]
	tag.add_theme_font_size_override("font_size", 13)
	tag.add_theme_color_override("font_color", color)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.08)
	style.border_color = Color(color, 0.2)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	tag.add_theme_stylebox_override("normal", style)

	return tag


func _on_abandon_pressed() -> void:
	if _selected_quest_id.is_empty():
		return
	QuestManager.abandon_quest(_selected_quest_id)
	_populate_quest_list()
	_show_empty()
	_selected_quest_id = ""

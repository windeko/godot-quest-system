# Quest UI Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build 3 UI pieces (TopLineBar, NotificationManager, QuestPanel) with stub data, matching the visual design from `ideas/quest-system/QuestUI.jsx`.

**Architecture:** Three independent CanvasLayers. NotificationManager is an autoload singleton (reusable by any system). TopLineBar and QuestPanel are instanced scenes added to universe and planet-surface. All data is hardcoded stubs for now.

**Tech Stack:** Godot 4.6, GDScript, StyleBoxFlat for theming, Tween for animations.

**Reference files:**
- Visual spec: `ideas/quest-system/QuestUI.jsx`
- Design doc: `docs/plans/2026-03-16-quest-ui-design.md`
- Color palette: lines 4-29 of QuestUI.jsx
- Existing planet menu pattern: `scenes/planet-surface/planet-menu/planet-menu.tscn` + `.gd`
- Existing GUI pattern: `scenes/ui/gui/gui.tscn` + `.gd`
- Key bindings: `scenes/main-menu/key-bindings/key-bindings.gd`
- Input actions: `project.godot` lines 122-131
- Autoloads: `project.godot` lines 28-37
- Events bus: `scripts/events.gd`
- Translations: `data/translations/ui.csv`

---

### Task 0: Copy icon assets

**Files:**
- Copy: all `.png` from `ideas/quest-system/assets/icons/` → `assets/icons/`

**Step 1: Copy icons**

```bash
cp ideas/quest-system/assets/icons/*.png assets/icons/
```

Only copy the `.png` files, not `.import` files (Godot regenerates those).

**Step 2: Verify**

```bash
ls assets/icons/icon_quest_*.png assets/icons/icon_notif_*.png assets/icons/icon_step_*.png assets/icons/icon_reward_*.png assets/icons/icon_hint_*.png
```

All 34 PNGs should be present (17 pairs of 24px + 48px).

**Step 3: Commit**

```bash
git add assets/icons/icon_quest_*.png assets/icons/icon_notif_*.png assets/icons/icon_step_*.png assets/icons/icon_reward_*.png assets/icons/icon_hint_*.png
git commit -m "assets: add quest system icons (24px + 48px sets)"
```

---

### Task 1: Add `ui_quest_log` input action and keybinding entry

**Files:**
- Modify: `project.godot` (add input action after `ui_galaxy_map`)
- Modify: `scenes/main-menu/key-bindings/key-bindings.gd:7-18` (add to `_get_action_names`)
- Modify: `data/translations/ui.csv` (add `ACTION_QUEST_LOG` translation key)

**Step 1: Add input action to project.godot**

After the `ui_galaxy_map` block (line 131), add:

```
ui_quest_log={
"deadzone": 0.2,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":74,"key_label":0,"unicode":106,"location":0,"echo":false,"script":null)
]
}
```

`physical_keycode=74` = J key, `unicode=106` = 'j'.

**Step 2: Add to key-bindings.gd**

In `_get_action_names()`, add after `"ui_galaxy_map"`:

```gdscript
"ui_quest_log": tr("ACTION_QUEST_LOG"),
```

**Step 3: Add translation key**

Append to `data/translations/ui.csv`:

```
ACTION_QUEST_LOG,Quest log,Журнал заданий,Dnevnik misija,Questlog
```

**Step 4: Commit**

```bash
git add project.godot scenes/main-menu/key-bindings/key-bindings.gd data/translations/ui.csv
git commit -m "feat: add ui_quest_log input action (J key) with keybinding support"
```

---

### Task 2: NotificationManager autoload (script + toast scene)

This is built first because other UI pieces (quest panel hint button) will use it.

**Files:**
- Create: `scenes/ui/notifications/notification-manager.gd`
- Create: `scenes/ui/notifications/notification-toast.gd`
- Create: `scenes/ui/notifications/notification-toast.tscn`
- Create: `scenes/ui/notifications/notification-manager.tscn`
- Modify: `project.godot` (add autoload)

**Step 1: Create notification-toast.gd**

```gdscript
# scenes/ui/notifications/notification-toast.gd
class_name NotificationToast
extends PanelContainer

signal dismissed

var _type_color: Color = Color("00c8ff")

@onready var _icon: TextureRect = %Icon
@onready var _type_label: Label = %TypeLabel
@onready var _time_label: Label = %TimeLabel
@onready var _title_label: Label = %TitleLabel
@onready var _message_label: Label = %MessageLabel


func setup(config: Dictionary, data: Dictionary) -> void:
	_type_color = config.get("color", Color("00c8ff"))
	var label_text: String = data.get("label", "")
	if label_text.is_empty():
		label_text = config.get("label", "INFO")

	_type_label.text = label_text
	_type_label.add_theme_color_override("font_color", _type_color)

	_title_label.text = data.get("title", "")
	_message_label.text = data.get("message", "")
	_time_label.text = data.get("time", "now")

	# Icon — use custom if provided, else load default from config
	var icon_tex: Texture2D = data.get("icon", null) as Texture2D
	if icon_tex == null:
		var icon_name: String = config.get("default_icon", "icon_notif_mission")
		var icon_path := "res://assets/icons/%s_24.png" % icon_name
		if ResourceLoader.exists(icon_path):
			icon_tex = load(icon_path)
	if icon_tex:
		_icon.texture = icon_tex
	_icon.modulate = _type_color

	# Style the panel
	_apply_style()


func _ready() -> void:
	gui_input.connect(_on_gui_input)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		dismissed.emit()


func _apply_style() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.031, 0.063, 0.125, 0.92)  # rgba(8, 16, 32, 0.92)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.border_color = Color(_type_color, 0.4)
	style.set_corner_radius_all(2)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 4
	add_theme_stylebox_override("panel", style)
```

**Step 2: Create notification-toast.tscn**

Minimal `.tscn` with NO uid:// fabrication — only a relative path ext_resource (Godot assigns UIDs on first editor open):

```tscn
[gd_scene format=3]

[ext_resource type="Script" path="res://scenes/ui/notifications/notification-toast.gd" id="1_script"]

[node name="NotificationToast" type="PanelContainer"]
custom_minimum_size = Vector2(320, 0)
script = ExtResource("1_script")

[node name="VBoxContainer" type="VBoxContainer" parent="."]
layout_mode = 2
theme_override_constants/separation = 2

[node name="Header" type="HBoxContainer" parent="VBoxContainer"]
layout_mode = 2
theme_override_constants/separation = 8

[node name="Icon" type="TextureRect" parent="VBoxContainer/Header"]
unique_name_in_owner = true
custom_minimum_size = Vector2(20, 20)
layout_mode = 2
expand_mode = 1
stretch_mode = 5

[node name="TypeLabel" type="Label" parent="VBoxContainer/Header"]
unique_name_in_owner = true
layout_mode = 2
theme_override_font_sizes/font_size = 10
text = "INFO"

[node name="Spacer" type="Control" parent="VBoxContainer/Header"]
layout_mode = 2
size_flags_horizontal = 3

[node name="TimeLabel" type="Label" parent="VBoxContainer/Header"]
unique_name_in_owner = true
layout_mode = 2
theme_override_font_sizes/font_size = 10
text = "now"

[node name="TitleLabel" type="Label" parent="VBoxContainer"]
unique_name_in_owner = true
layout_mode = 2
theme_override_font_sizes/font_size = 13
text = "Title"

[node name="MessageLabel" type="Label" parent="VBoxContainer"]
unique_name_in_owner = true
layout_mode = 2
theme_override_font_sizes/font_size = 12
text = "Message"
autowrap_mode = 2
```

**Step 3: Create notification-manager.gd**

```gdscript
# scenes/ui/notifications/notification-manager.gd
extends CanvasLayer

signal notification_requested(type: StringName, data: Dictionary)

const MAX_VISIBLE := 4
const TOAST_SPACING := 8
const DEFAULT_DURATION := 5.0

var _active_toasts: Array[Control] = []
var _toast_scene: PackedScene = preload("res://scenes/ui/notifications/notification-toast.tscn")

var type_config := {
	&"info":           { "color": Color("00c8ff"), "label": "INFO",               "default_icon": "icon_notif_mission" },
	&"success":        { "color": Color("4caf50"), "label": "SUCCESS",            "default_icon": "icon_notif_complete" },
	&"warning":        { "color": Color("ff9800"), "label": "WARNING",            "default_icon": "icon_notif_mission" },
	&"error":          { "color": Color("f44336"), "label": "ERROR",              "default_icon": "icon_notif_mission" },
	&"step_completed": { "color": Color("4caf50"), "label": "OBJECTIVE COMPLETE", "default_icon": "icon_notif_complete" },
	&"reward":         { "color": Color("ffc107"), "label": "REWARD",             "default_icon": "icon_notif_reward" },
	&"crew_trust":     { "color": Color("4caf50"), "label": "CREW",              "default_icon": "icon_notif_crew" },
	&"atlas_hint":     { "color": Color("00c8ff"), "label": "ATLAS",             "default_icon": "icon_notif_atlas" },
}


func _ready() -> void:
	layer = 2
	notification_requested.connect(_on_notification_requested)


func show_notification(type: StringName, title: String, message: String, label: String = "", icon: Texture2D = null, duration: float = DEFAULT_DURATION) -> void:
	var data := {
		"title": title,
		"message": message,
		"label": label,
		"icon": icon,
		"duration": duration,
		"time": "now",
	}
	notification_requested.emit(type, data)


func _on_notification_requested(type: StringName, data: Dictionary) -> void:
	if _active_toasts.size() >= MAX_VISIBLE:
		_dismiss_oldest()

	var toast: NotificationToast = _toast_scene.instantiate()
	var cfg: Dictionary = type_config.get(type, type_config[&"info"])
	add_child(toast)
	toast.setup(cfg, data)
	_active_toasts.append(toast)
	_reposition_toasts()

	toast.dismissed.connect(_dismiss_toast.bind(toast))

	var duration: float = data.get("duration", DEFAULT_DURATION)
	var timer := get_tree().create_timer(duration)
	timer.timeout.connect(_dismiss_toast.bind(toast))

	toast.modulate.a = 0.0
	toast.position.x = -40.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(toast, "modulate:a", 1.0, 0.3).set_ease(Tween.EASE_OUT)
	tween.tween_property(toast, "position:x", 16.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _dismiss_toast(toast: Control) -> void:
	if toast not in _active_toasts:
		return
	_active_toasts.erase(toast)
	var tween := create_tween()
	tween.tween_property(toast, "modulate:a", 0.0, 0.2)
	tween.tween_callback(toast.queue_free)
	tween.tween_callback(_reposition_toasts)


func _dismiss_oldest() -> void:
	if _active_toasts.size() > 0:
		_dismiss_toast(_active_toasts[0])


func _reposition_toasts() -> void:
	var viewport_h: float = get_viewport().get_visible_rect().size.y
	var y_offset := 16.0
	for i in range(_active_toasts.size() - 1, -1, -1):
		var toast: Control = _active_toasts[i]
		if not is_instance_valid(toast):
			continue
		var target_y: float = viewport_h - y_offset - toast.size.y
		var tween := create_tween()
		tween.tween_property(toast, "position:y", target_y, 0.15).set_ease(Tween.EASE_OUT)
		y_offset += toast.size.y + TOAST_SPACING
```

**Step 4: Create notification-manager.tscn**

```tscn
[gd_scene format=3]

[ext_resource type="Script" path="res://scenes/ui/notifications/notification-manager.gd" id="1_script"]

[node name="NotificationManager" type="CanvasLayer"]
layer = 2
script = ExtResource("1_script")
```

**Step 5: Register autoload in project.godot**

After `Economy="*res://scripts/economy.gd"`, add:

```
NotificationManager="*res://scenes/ui/notifications/notification-manager.tscn"
```

**Step 6: Add notification translation keys to `data/translations/ui.csv`**

```
NOTIF_INFO,INFO,ИНФО,INFO,INFO
NOTIF_SUCCESS,SUCCESS,УСПЕХ,USPEH,ERFOLG
NOTIF_WARNING,WARNING,ВНИМАНИЕ,UPOZORENJE,WARNUNG
NOTIF_ERROR,ERROR,ОШИБКА,GREŠKA,FEHLER
NOTIF_NEW_MISSION,NEW MISSION,НОВАЯ МИССИЯ,NOVA MISIJA,NEUE MISSION
NOTIF_OBJECTIVE_COMPLETE,OBJECTIVE COMPLETE,ЦЕЛЬ ВЫПОЛНЕНА,CILJ ZAVRŠEN,ZIEL ABGESCHLOSSEN
NOTIF_REWARD,REWARD,НАГРАДА,NAGRADA,BELOHNUNG
NOTIF_CREW,CREW,ЭКИПАЖ,POSADA,BESATZUNG
NOTIF_ATLAS,ATLAS,АТЛАС,ATLAS,ATLAS
```

**Step 7: Commit**

```bash
git add scenes/ui/notifications/ project.godot data/translations/ui.csv
git commit -m "feat: add NotificationManager autoload — reusable toast notification system"
```

---

### Task 3: TopLineBar CanvasLayer

**Files:**
- Create: `scenes/ui/top-line-bar/top-line-bar.gd`
- Create: `scenes/ui/top-line-bar/top-line-bar.tscn`
- Modify: `scenes/universe/universe.tscn` (add TopLineBar instance)
- Modify: `scenes/planet-surface/planet-surface.tscn` (add TopLineBar instance)
- Modify: `data/translations/ui.csv` (add translation keys)

**Step 1: Create top-line-bar.gd**

```gdscript
# scenes/ui/top-line-bar/top-line-bar.gd
extends CanvasLayer

@onready var _star_name: Label = %StarName
@onready var _factions: Label = %Factions
@onready var _weight_bar: ProgressBar = %WeightBar
@onready var _weight_label: Label = %WeightLabel
@onready var _fuel_label: Label = %FuelLabel
@onready var _credits_label: Label = %CreditsLabel


func _ready() -> void:
	layer = 1
	_update_star("SOLARI SPACE")
	_update_factions("NEUTRAL")
	_update_weight(42.0, 200.0)
	_update_fuel(50, 50)
	_update_credits(0)


func _update_star(system_name: String) -> void:
	_star_name.text = system_name


func _update_factions(faction_text: String) -> void:
	_factions.text = tr("TOPBAR_FACTIONS_FORMAT").format({"factions": faction_text})


func _update_weight(current: float, maximum: float) -> void:
	_weight_bar.max_value = maximum
	_weight_bar.value = current
	_weight_label.text = "%d/%d KG" % [int(current), int(maximum)]


func _update_fuel(current: int, maximum: int) -> void:
	_fuel_label.text = tr("TOPBAR_FUEL_FORMAT").format({"current": str(current), "max": str(maximum)})


func _update_credits(amount: int) -> void:
	_credits_label.text = str(amount)
```

**Step 2: Create top-line-bar.tscn**

Structure:
```
TopLineBar (CanvasLayer, layer=1)
└── PanelContainer (full width, 40px tall, top-anchored, StyleBoxFlat: bg rgba(0,0,0,0.5), border-bottom 1px rgba(0,200,255,0.25))
    └── HBoxContainer (separation=20)
        ├── TextureRect "StarDot" (glowing_circle.png, 12x12, modulate=cyan)
        ├── Label "StarName" (cyan, 11px, bold, unique)
        ├── Label "Factions" (muted, 11px, unique)
        ├── Control "Spacer" (h_size_flags=EXPAND)
        ├── HBoxContainer "WeightGroup" (sep=6)
        │   ├── Label "WeightTitle" (10px, muted, text="TOPBAR_WEIGHT")
        │   ├── ProgressBar "WeightBar" (80x8, custom style, unique)
        │   └── Label "WeightLabel" (11px, primary, unique)
        ├── Label "FuelLabel" (11px, cyan, unique)
        └── HBoxContainer "CreditsGroup" (sep=4)
            ├── ColorRect "CoinIcon" (12x12, gold)
            └── Label "CreditsLabel" (12px, bold, primary, unique)
```

Use existing `glowing_circle.png` UID — read from its `.import` file with:
```bash
grep uid assets/textures/glowing_circle.png.import
```

Colors: cyan `#00c8ff`, primary `#e8edf5`, muted `#4a5a75`, gold `#ffc107`.

**Step 3: Add translation keys to `data/translations/ui.csv`**

```
TOPBAR_FACTIONS_FORMAT,FACTIONS: {factions},ФРАКЦИИ: {factions},FRAKCIJE: {factions},FRAKTIONEN: {factions}
TOPBAR_FUEL_FORMAT,FUEL: {current} / {max},ТОПЛИВО: {current} / {max},GORIVO: {current} / {max},TREIBSTOFF: {current} / {max}
TOPBAR_WEIGHT,WEIGHT,ВЕС,TEŽINA,GEWICHT
```

**Step 4: Instance TopLineBar in universe.tscn and planet-surface.tscn**

Add as child of the root node in each scene.

**Step 5: Commit**

```bash
git add scenes/ui/top-line-bar/ scenes/universe/universe.tscn scenes/planet-surface/planet-surface.tscn data/translations/ui.csv
git commit -m "feat: add TopLineBar — top status strip with star, factions, weight, fuel, credits"
```

---

### Task 4: QuestPanel CanvasLayer — quest button + panel overlay

**Files:**
- Create: `scenes/ui/quest-panel/quest-panel.gd`
- Create: `scenes/ui/quest-panel/quest-panel.tscn`
- Create: `scenes/ui/quest-panel/quest-list-item.gd`
- Create: `scenes/ui/quest-panel/quest-list-item.tscn`
- Create: `scenes/ui/quest-panel/quest-step-item.gd`
- Create: `scenes/ui/quest-panel/quest-step-item.tscn`
- Modify: `scenes/universe/universe.tscn` (add QuestPanel instance)

**Step 1: Create quest-step-item.gd + .tscn**

Script handles one quest objective — status circle, name, hint button.

```gdscript
# scenes/ui/quest-panel/quest-step-item.gd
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
			_status_icon.text = "●"
			_status_icon.add_theme_color_override("font_color", COLOR_CYAN)
			_style_circle(COLOR_CYAN, false)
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
	style.set_corner_radius_all(11)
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
```

Scene structure:
```
HBoxContainer "QuestStepItem" (separation=12)
├── PanelContainer "StatusCircle" (22x22, unique)
│   └── Label "StatusIcon" (centered, 12px, unique)
├── Label "StepName" (h_expand, 13px, unique)
└── Button "HintButton" (20x20, text="?", flat, unique)
```

**Step 2: Create quest-list-item.gd + .tscn**

Each quest entry in left sidebar.

```gdscript
# scenes/ui/quest-panel/quest-list-item.gd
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
```

Scene structure:
```
PanelContainer "QuestListItem" (h_expand)
└── VBoxContainer (separation=6)
    ├── HBoxContainer
    │   ├── Label "TypeBadge" (10px, bold, unique)
    │   ├── Control (spacer, h_expand)
    │   └── Label "ProgressCount" (10px, muted, unique)
    ├── Label "Title" (13px, weight 600, unique)
    └── ProgressBar "ProgressBar" (2px tall, unique)
```

**Step 3: Create quest-panel.gd**

Main controller with stub data — 3 sample quests from QuestUI.jsx. Handles:
- Open/close with fade animation
- Quest list population from stub data
- Quest selection → detail view update
- Reward tag generation
- Abandon button visibility (SIDE only)
- `ui_quest_log` (J) and `ui_cancel` (ESC) input handling

Export var `show_quest_button: bool = true` — set to false on planet surface instances.

Full stub data: `SAMPLE_QUESTS` array with Solari Question (MAIN), Fragments of Rey (SIDE), Core Protocol (SIDE).

**Step 4: Create quest-panel.tscn**

```
QuestPanel (CanvasLayer, layer=3)
├── QuestButton (PanelContainer, bottom-right, 64x64, unique)
│   └── VBoxContainer
│       ├── TextureRect (icon_quest_button_48.png)
│       └── Label "QUEST_BUTTON" (9px, bold)
└── Overlay (Control, full screen, hidden, unique)
    └── CenterContainer
        └── Panel (PanelContainer, 780x520, unique)
            └── VBoxContainer
                ├── Header (HBoxContainer)
                │   ├── Label "QUEST_PANEL_TITLE"
                │   ├── Label "QUEST_PANEL_SUBTITLE"
                │   ├── Control (spacer)
                │   └── Button "CloseButton" "QUEST_CLOSE" (unique)
                └── HSplitContainer
                    ├── ScrollContainer (280px min width)
                    │   └── VBoxContainer "QuestListContainer" (unique)
                    └── ScrollContainer
                        ├── VBoxContainer "DetailContainer" (unique)
                        │   ├── HBoxContainer (badge + status)
                        │   │   ├── Label "DetailTypeBadge" (unique)
                        │   │   └── Label "DetailStatus" (unique)
                        │   ├── Label "DetailTitle" (18px, bold, unique)
                        │   ├── Label "DetailDescription" (13px, unique)
                        │   ├── HSeparator (glow line)
                        │   ├── Label "QUEST_ATLAS_NOTES"
                        │   ├── VBoxContainer "StepsContainer" (unique)
                        │   ├── HSeparator
                        │   ├── Label "QUEST_PROJECTED_OUTCOME"
                        │   ├── HFlowContainer "RewardsContainer" (unique)
                        │   └── Button "AbandonButton" "QUEST_ABANDON" (unique)
                        └── Control "EmptyState" (unique)
                            └── Label "QUEST_SELECT"
```

Panel style: `StyleBoxFlat`, bg `rgba(8,16,32,0.92)`, border `rgba(0,200,255,0.25)`, radius 4.
Header bg: `rgba(0,200,255,0.03)`, border-bottom `rgba(0,200,255,0.25)`.

**Step 5: Add QuestPanel to universe.tscn**

**Step 6: Add translation keys to `data/translations/ui.csv`**

```
QUEST_PANEL_TITLE,ATLAS MISSION LOG,ЖУРНАЛ МИССИЙ АТЛАС,ATLAS DNEVNIK MISIJA,ATLAS MISSIONSLOG
QUEST_PANEL_SUBTITLE,SHIP COMPUTER // DECK 2,КОРАБЕЛЬНЫЙ КОМПЬЮТЕР // ПАЛУБА 2,BRODSKI KOMPJUTER // PALUBA 2,SCHIFFSCOMPUTER // DECK 2
QUEST_CLOSE,CLOSE [ESC],ЗАКРЫТЬ [ESC],ZATVORI [ESC],SCHLIEßEN [ESC]
QUEST_ATLAS_NOTES,ATLAS NOTES,ЗАМЕТКИ АТЛАС,ATLAS BELEŠKE,ATLAS NOTIZEN
QUEST_PROJECTED_OUTCOME,PROJECTED OUTCOME,ПРЕДПОЛАГАЕМЫЙ РЕЗУЛЬТАТ,OČEKIVANI ISHOD,ERWARTETES ERGEBNIS
QUEST_ABANDON,ABANDON MISSION,ОТМЕНИТЬ МИССИЮ,NAPUSTI MISIJU,MISSION AUFGEBEN
QUEST_SELECT,SELECT A MISSION,ВЫБЕРИТЕ МИССИЮ,IZABERITE MISIJU,MISSION AUSWÄHLEN
QUEST_BUTTON,QUESTS,ЗАДАНИЯ,MISIJE,QUESTS
```

**Step 7: Commit**

```bash
git add scenes/ui/quest-panel/ scenes/universe/universe.tscn data/translations/ui.csv
git commit -m "feat: add QuestPanel — ship computer overlay with quest list, detail, and rewards"
```

---

### Task 5: Add QUESTS button to planet-menu

**Files:**
- Modify: `scenes/planet-surface/planet-menu/planet-menu.tscn` (add QuestsButton node)
- Modify: `scenes/planet-surface/planet-menu/planet-menu.gd` (add quest button handling)
- Modify: `scenes/planet-surface/planet-surface.tscn` (add QuestPanel instance with show_quest_button=false)
- Modify: `scenes/planet-surface/planet-surface.gd` (wire quest_requested signal)

**Step 1: Add QuestsButton to planet-menu.tscn**

Insert `PanelContainer "QuestsButton"` between ShipButton and TakeoffButton. Same structure as ShopButton (116x100, same StyleBoxFlat). Icon: `icon_quest_button_48.png`. Label: `"QUEST_BUTTON"`.

**Step 2: Update planet-menu.gd**

Add `signal quest_requested`, `@onready var quests_button`, wire in `_ready()`, add `_on_quests_input` handler.

**Step 3: Add QuestPanel to planet-surface.tscn** with `show_quest_button = false`

**Step 4: Wire in planet-surface.gd** — `planet_menu.quest_requested.connect(...)` → `$QuestPanel.open()`

**Step 5: Commit**

```bash
git add scenes/planet-surface/ scenes/ui/quest-panel/
git commit -m "feat: add QUESTS button to planet menu, wire QuestPanel on planet surface"
```

---

### Task 6: Style polish pass

**Step 1:** Verify all colors match JSX palette (QuestUI.jsx lines 4-29)
**Step 2:** Apply Exo 2 font (Bold for headings/badges, Medium/Regular for body)
**Step 3:** Implement glow line separators (1px gradient: transparent → cyan → transparent)
**Step 4:** Style progress bars (2px tall, gold gradient for MAIN, cyan for SIDE)
**Step 5:** Commit

```bash
git add scenes/ui/
git commit -m "style: polish quest UI — fonts, colors, glow lines, progress bars"
```

---

### Task 7: Manual testing checklist

**Universe screen:**
- [ ] Top bar visible with star, factions, weight, fuel, credits
- [ ] QUESTS button visible bottom-right (64x64)
- [ ] J key opens quest panel with fade
- [ ] 3 quests listed (1 MAIN gold, 2 SIDE cyan)
- [ ] Click quest → detail shows description, steps, rewards
- [ ] Step "?" button → ATLAS notification bottom-left
- [ ] Notifications slide in, auto-dismiss after 5s, click-dismiss
- [ ] Multiple notifications stack upward
- [ ] ESC / click outside closes panel

**Planet surface:**
- [ ] Top bar visible
- [ ] QUESTS in planet menu row (Shop, Ship, Quests, Takeoff)
- [ ] Click QUESTS → panel opens
- [ ] J key works on planet too

**Notification API:**
- [ ] `show_notification(&"info", ...)` → cyan, "INFO"
- [ ] `show_notification(&"success", ...)` → green, "SUCCESS"
- [ ] `show_notification(&"warning", ...)` → orange, "WARNING"
- [ ] `show_notification(&"error", ...)` → red, "ERROR"
- [ ] Custom label override works

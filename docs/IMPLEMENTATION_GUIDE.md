# Wrong Universe — Quest System Implementation Guide

> **For use with Claude Code.** This file describes exactly what to build, how files connect, and what conventions to follow. Reference `Quest System Architecture.md` for data structures and `QuestUI.jsx` for visual design.

---

## Project Context

- **Engine**: Godot 4.6 (GDScript)
- **Game**: Wrong Universe — sci-fi narrative RPG with space sim elements
- **Existing systems**: DialogueManager (uses `show_dialogue` signal), EventBus, SaveManager
- **Style**: Dark navy UI with cyan/teal accents (see `QuestUI.jsx` for exact color values)

---

## File Structure to Create

```
res://
├── autoloads/
│   └── quest_manager.gd              # Autoload singleton — register in Project Settings
│
├── systems/
│   └── quests/
│       ├── quest_runtime_data.gd      # Runtime tracking class (not a Resource)
│       └── resources/
│           ├── quest_resource.gd       # QuestResource class
│           ├── quest_step_resource.gd  # QuestStepResource class
│           ├── condition_resource.gd   # ConditionResource class
│           ├── reward_resource.gd      # RewardResource class
│           └── quest_chain_entry.gd    # QuestChainEntry class
│
├── ui/
│   └── notifications/
│       ├── notification_manager.gd     # Autoload singleton for reusable notifications
│       ├── notification_toast.gd       # Single toast script
│       ├── notification_toast.tscn     # Toast scene
│       └── notification_container.tscn # Container that holds active toasts
│
├── ui/
│   └── quest_panel/
│       ├── quest_panel.gd             # Ship computer / quest log panel
│       ├── quest_panel.tscn
│       ├── quest_list_item.gd
│       ├── quest_list_item.tscn
│       ├── quest_detail.gd
│       ├── quest_detail.tscn
│       ├── quest_step_item.gd
│       └── quest_step_item.tscn
│
├── data/
│   └── quests/
│       ├── main/                       # .tres files for main quests
│       └── side/                       # .tres files for side quests
│
└── assets/
    └── ui/
        └── icons/
            ├── icon_quest_main.svg
            ├── icon_quest_side.svg
            ├── icon_step_completed.svg
            ├── icon_step_active.svg
            ├── icon_step_locked.svg
            ├── icon_hint.svg
            ├── icon_notif_mission.svg
            ├── icon_notif_complete.svg
            ├── icon_notif_reward.svg
            ├── icon_notif_crew.svg
            ├── icon_notif_atlas.svg
            ├── icon_reward_xp.svg
            ├── icon_reward_money.svg
            ├── icon_reward_faction.svg
            ├── icon_reward_crew_trust.svg
            ├── icon_reward_item.svg
            ├── icon_reward_unlock.svg
            └── icon_quest_button.svg
```

---

## Implementation Order

Follow this exact order. Each step should be fully working before moving to the next.

### Step 1: Resource Classes

Create the 5 resource scripts. These are pure data — no logic, just `@export` vars. See `Quest System Architecture.md` for the exact field definitions.

**Files**: `quest_resource.gd`, `quest_step_resource.gd`, `condition_resource.gd`, `reward_resource.gd`, `quest_chain_entry.gd`

**Key rules**:
- Each must use `class_name` so they're available globally
- Each extends `Resource`
- Use `@export` for all fields
- Enums should be defined inside the resource class they belong to
- `QuestStepResource` does NOT store runtime status — that lives in `QuestRuntimeData`

### Step 2: QuestRuntimeData

A plain GDScript class (NOT a Resource) that tracks the runtime state of an active quest.

```gdscript
# quest_runtime_data.gd
class_name QuestRuntimeData

var quest_resource: QuestResource
var step_statuses: Dictionary = {}   # {StringName: QuestStepResource.StepStatus}
var started_at: float = 0.0
var completed_hidden_steps: Array[StringName] = []

func _init(quest_res: QuestResource = null) -> void:
    if quest_res:
        quest_resource = quest_res
        for step in quest_res.steps:
            step_statuses[step.id] = QuestStepResource.StepStatus.LOCKED

func get_active_steps() -> Array[StringName]:
    var result: Array[StringName] = []
    for step_id in step_statuses:
        if step_statuses[step_id] == QuestStepResource.StepStatus.ACTIVE:
            result.append(step_id)
    return result

func get_step_resource(step_id: StringName) -> QuestStepResource:
    for step in quest_resource.steps:
        if step.id == step_id:
            return step
    return null

func is_quest_complete() -> bool:
    # Quest completes when at least one "leaf" step (no next_step_ids) is COMPLETED
    for step in quest_resource.steps:
        if step.next_step_ids.is_empty() and step_statuses.get(step.id) == QuestStepResource.StepStatus.COMPLETED:
            return true
    return false

func serialize() -> Dictionary:
    return {
        "quest_id": quest_resource.id,
        "step_statuses": step_statuses.duplicate(),
        "started_at": started_at,
        "completed_hidden_steps": completed_hidden_steps.duplicate(),
    }
```

### Step 3: NotificationManager (Autoload)

**This must be built BEFORE QuestManager** because QuestManager will emit signals that trigger notifications.

The notification system is **reusable** — any system can show notifications, not just quests. It is signal-driven.

```gdscript
# notification_manager.gd
class_name NotificationManager
extends CanvasLayer

## Emitted by ANY system to show a notification toast.
## type: StringName — one of: "quest_started", "step_completed", "reward",
##                             "crew_trust", "atlas_hint", "info", "warning"
## data: Dictionary with keys:
##   - "title": String (required)
##   - "message": String (required)
##   - "icon": Texture2D (optional, falls back to type default)
##   - "duration": float (optional, default 5.0)
signal notification_requested(type: StringName, data: Dictionary)

const MAX_VISIBLE := 4
const TOAST_SPACING := 20  # px gap between notifications (matches QuestUI.jsx)

var _active_toasts: Array[Control] = []
var _toast_scene: PackedScene = preload("res://ui/notifications/notification_toast.tscn")
var _container: Control

# ── Type Configuration ──
# Colors match QuestUI.jsx palette exactly
var type_config := {
    "quest_started":  { "color": Color("00c8ff"), "label": "NEW MISSION",       "default_icon": "icon_notif_mission" },
    "step_completed": { "color": Color("4caf50"), "label": "OBJECTIVE COMPLETE", "default_icon": "icon_notif_complete" },
    "reward":         { "color": Color("ffc107"), "label": "REWARD",             "default_icon": "icon_notif_reward" },
    "crew_trust":     { "color": Color("4caf50"), "label": "CREW",               "default_icon": "icon_notif_crew" },
    "atlas_hint":     { "color": Color("00c8ff"), "label": "ATLAS",              "default_icon": "icon_notif_atlas" },
    "info":           { "color": Color("00c8ff"), "label": "INFO",               "default_icon": "icon_notif_atlas" },
    "warning":        { "color": Color("ff9800"), "label": "WARNING",            "default_icon": "icon_notif_mission" },
}

func _ready() -> void:
    notification_requested.connect(_on_notification_requested)
    # Create container anchored to bottom-left
    _container = Control.new()
    _container.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    _container.position = Vector2(16, 0)
    add_child(_container)

func show_notification(type: StringName, title: String, message: String, icon: Texture2D = null, duration: float = 5.0) -> void:
    notification_requested.emit(type, {
        "title": title,
        "message": message,
        "icon": icon,
        "duration": duration,
    })

func _on_notification_requested(type: StringName, data: Dictionary) -> void:
    if _active_toasts.size() >= MAX_VISIBLE:
        _dismiss_oldest()

    var toast := _toast_scene.instantiate()
    var cfg := type_config.get(type, type_config["info"])
    toast.setup(cfg, data)
    _container.add_child(toast)
    _active_toasts.append(toast)
    _reposition_toasts()

    # Auto-dismiss
    var duration: float = data.get("duration", 5.0)
    var timer := get_tree().create_timer(duration)
    timer.timeout.connect(_dismiss_toast.bind(toast))

    # Animate in from left
    toast.modulate.a = 0.0
    toast.position.x = -40
    var tween := create_tween()
    tween.set_parallel(true)
    tween.tween_property(toast, "modulate:a", 1.0, 0.3)
    tween.tween_property(toast, "position:x", 0.0, 0.3).set_ease(Tween.EASE_OUT)

func _dismiss_toast(toast: Control) -> void:
    if toast in _active_toasts:
        _active_toasts.erase(toast)
        var tween := create_tween()
        tween.tween_property(toast, "modulate:a", 0.0, 0.2)
        tween.tween_callback(toast.queue_free)
        tween.tween_callback(_reposition_toasts)

func _dismiss_oldest() -> void:
    if _active_toasts.size() > 0:
        _dismiss_toast(_active_toasts[0])

func _reposition_toasts() -> void:
    # Stack from bottom, newest at bottom
    var y_offset := 0.0
    for i in range(_active_toasts.size() - 1, -1, -1):
        var toast: Control = _active_toasts[i]
        var target_y := -y_offset - toast.size.y - 16
        var tween := create_tween()
        tween.tween_property(toast, "position:y", target_y, 0.15).set_ease(Tween.EASE_OUT)
        y_offset += toast.size.y + TOAST_SPACING
```

#### notification_toast.tscn structure

```
PanelContainer "NotificationToast"
├── MarginContainer
│   └── VBoxContainer
│       ├── HBoxContainer "Header"
│       │   ├── TextureRect "Icon" (20x20)
│       │   ├── Label "TypeLabel" (uppercase, bold, 10px tracking)
│       │   └── Label "TimeLabel" (right-aligned, muted)
│       ├── Label "TitleLabel" (13px, bold)
│       └── Label "MessageLabel" (12px, secondary color)
```

**Toast script** should have:
```gdscript
func setup(config: Dictionary, data: Dictionary) -> void:
    # Apply config color to border (use StyleBoxFlat with border_color)
    # Set left border width to 3px
    # Set labels from data
    # Set icon from data or config default
    # Connect click to dismiss
```

**Visual specs from QuestUI.jsx**:
- Width: 320px
- Background: `rgba(8, 16, 32, 0.92)` — use StyleBoxFlat with bg_color
- Border: `1px solid {color}40` on all sides + `3px solid {color}` on left
- Border radius: 2px
- Padding: 12px top/bottom, 16px left/right
- Shadow: use a subtle shadow via `StyleBoxFlat.shadow_color`

### Step 4: QuestManager (Autoload)

The core quest logic. See Architecture doc for full API.

**Critical implementation details**:

```gdscript
# quest_manager.gd
class_name QuestManager
extends Node

# ── Signals ──
signal quest_started(quest_id: StringName)
signal quest_completed(quest_id: StringName)
signal quest_failed(quest_id: StringName)
signal quest_cancelled(quest_id: StringName)
signal quest_step_activated(quest_id: StringName, step_id: StringName)
signal quest_step_completed(quest_id: StringName, step_id: StringName)
signal quest_step_failed(quest_id: StringName, step_id: StringName)
signal rewards_granted(rewards: Array)  # Array[RewardResource]

# ── State ──
var quest_registry: Dictionary = {}       # {StringName: QuestResource}
var active_quests: Dictionary = {}        # {StringName: QuestRuntimeData}
var completed_quests: Array[StringName] = []
var failed_quests: Array[StringName] = []

# ── Loading ──
func _ready() -> void:
    _load_quest_registry()
    _connect_to_notifications()

func _load_quest_registry() -> void:
    # Scan res://data/quests/main/ and res://data/quests/side/
    # Load each .tres file and register by id
    for dir_path in ["res://data/quests/main/", "res://data/quests/side/"]:
        var dir := DirAccess.open(dir_path)
        if dir:
            dir.list_dir_begin()
            var file_name := dir.get_next()
            while file_name != "":
                if file_name.ends_with(".tres"):
                    var quest: QuestResource = load(dir_path + file_name)
                    if quest:
                        quest_registry[quest.id] = quest
                file_name = dir.get_next()

func _connect_to_notifications() -> void:
    # Connect quest signals to NotificationManager
    var notif_mgr := NotificationManager  # autoload reference
    quest_started.connect(func(qid):
        var q := quest_registry.get(qid) as QuestResource
        if q:
            notif_mgr.show_notification("quest_started", q.title, "New mission available")
    )
    quest_step_completed.connect(func(qid, sid):
        var runtime := active_quests.get(qid) as QuestRuntimeData
        if runtime:
            var step := runtime.get_step_resource(sid)
            if step and not step.is_hidden:
                notif_mgr.show_notification("step_completed", runtime.quest_resource.title, step.description)
    )
    quest_completed.connect(func(qid):
        var q := quest_registry.get(qid) as QuestResource
        if q:
            notif_mgr.show_notification("step_completed", q.title, "Mission complete")
    )
    rewards_granted.connect(func(rewards):
        var parts: Array[String] = []
        for r in rewards:
            match r.type:
                RewardResource.RewardType.XP:
                    parts.append("+%d XP" % r.amount)
                RewardResource.RewardType.MONEY:
                    parts.append("+%d c" % r.amount)
                RewardResource.RewardType.FACTION_REP:
                    parts.append("+%d %s" % [r.amount, r.target])
                RewardResource.RewardType.CREW_TRUST:
                    notif_mgr.show_notification("crew_trust", "CREW TRUST", "%s trusts you more (+%d)" % [r.target, r.amount])
                RewardResource.RewardType.ITEM:
                    parts.append("Acquired: %s" % r.target)
                RewardResource.RewardType.UNLOCK:
                    parts.append("Unlocked: %s" % r.target)
        if parts.size() > 0:
            notif_mgr.show_notification("reward", "REWARD", ", ".join(parts))
    )

# ── Core API ──

func start_quest(quest_id: StringName) -> void:
    if active_quests.has(quest_id) or quest_id in completed_quests:
        return
    var quest := quest_registry.get(quest_id) as QuestResource
    if not quest:
        push_warning("Quest not found: %s" % quest_id)
        return

    var runtime := QuestRuntimeData.new(quest)
    runtime.started_at = Time.get_ticks_msec() / 1000.0
    active_quests[quest_id] = runtime

    # Activate first step
    _activate_step(runtime, quest.steps[0].id)
    quest_started.emit(quest_id)

func cancel_quest(quest_id: StringName) -> void:
    var runtime := active_quests.get(quest_id) as QuestRuntimeData
    if not runtime:
        return
    if runtime.quest_resource.quest_type == QuestResource.QuestType.MAIN:
        push_warning("Cannot cancel main quest: %s" % quest_id)
        return
    active_quests.erase(quest_id)
    quest_cancelled.emit(quest_id)

func notify_event(event_type: StringName, event_data: Dictionary) -> void:
    # Iterate all active quests and their active steps
    # Check completion conditions and fail conditions
    # Use _evaluate_conditions() helper
    for quest_id in active_quests.keys():
        var runtime := active_quests[quest_id] as QuestRuntimeData
        _check_quest_fail_conditions(runtime)
        for step_id in runtime.get_active_steps():
            var step := runtime.get_step_resource(step_id)
            if _evaluate_conditions(step.fail_conditions):
                _fail_step(runtime, step_id)
            elif _evaluate_conditions(step.completion_conditions):
                _complete_step(runtime, step_id)

func get_current_hints() -> Array[Dictionary]:
    var hints: Array[Dictionary] = []
    for quest_id in active_quests:
        var runtime := active_quests[quest_id] as QuestRuntimeData
        for step_id in runtime.get_active_steps():
            var step := runtime.get_step_resource(step_id)
            if step and not step.is_hidden and step.hint != "":
                hints.append({
                    "quest_id": quest_id,
                    "step_id": step_id,
                    "hint_text": step.hint,
                    "quest_type": runtime.quest_resource.quest_type,
                })
    # Sort: MAIN quests first
    hints.sort_custom(func(a, b):
        return a.quest_type == QuestResource.QuestType.MAIN and b.quest_type != QuestResource.QuestType.MAIN
    )
    return hints

# ── Internal ──

func _activate_step(runtime: QuestRuntimeData, step_id: StringName) -> void:
    runtime.step_statuses[step_id] = QuestStepResource.StepStatus.ACTIVE
    var step := runtime.get_step_resource(step_id)
    quest_step_activated.emit(runtime.quest_resource.id, step_id)
    # Trigger dialogue if configured
    if step.dialogue_on_activate != "":
        EventBus.show_dialogue.emit(step.dialogue_on_activate, runtime.quest_resource.title)

func _complete_step(runtime: QuestRuntimeData, step_id: StringName) -> void:
    runtime.step_statuses[step_id] = QuestStepResource.StepStatus.COMPLETED
    var step := runtime.get_step_resource(step_id)
    var quest_id := runtime.quest_resource.id

    if step.is_hidden:
        runtime.completed_hidden_steps.append(step_id)

    # Grant step rewards
    if step.rewards.size() > 0:
        rewards_granted.emit(step.rewards)

    quest_step_completed.emit(quest_id, step_id)

    # Trigger dialogue if configured
    if step.dialogue_on_complete != "":
        EventBus.show_dialogue.emit(step.dialogue_on_complete, runtime.quest_resource.title)

    # Activate next steps
    var activated_any := false
    for next_id in step.next_step_ids:
        var next_step := runtime.get_step_resource(next_id)
        if next_step:
            # Hidden steps only activate if conditions are potentially reachable
            if not next_step.is_hidden or _has_potential(next_step):
                _activate_step(runtime, next_id)
                activated_any = true

    # If no next steps and this is a leaf → check quest completion
    if not activated_any and step.next_step_ids.is_empty():
        _try_complete_quest(runtime)

func _fail_step(runtime: QuestRuntimeData, step_id: StringName) -> void:
    runtime.step_statuses[step_id] = QuestStepResource.StepStatus.FAILED
    quest_step_failed.emit(runtime.quest_resource.id, step_id)

func _try_complete_quest(runtime: QuestRuntimeData) -> void:
    if runtime.is_quest_complete():
        var quest_id := runtime.quest_resource.id
        active_quests.erase(quest_id)
        completed_quests.append(quest_id)

        # Grant quest completion rewards
        if runtime.quest_resource.completion_rewards.size() > 0:
            rewards_granted.emit(runtime.quest_resource.completion_rewards)

        quest_completed.emit(quest_id)

        # Process chain entries
        for chain_entry in runtime.quest_resource.next_quests:
            if chain_entry.condition == null or _evaluate_single_condition(chain_entry.condition):
                start_quest(chain_entry.quest_id)

func _check_quest_fail_conditions(runtime: QuestRuntimeData) -> void:
    if _evaluate_conditions(runtime.quest_resource.fail_conditions):
        var quest_id := runtime.quest_resource.id
        active_quests.erase(quest_id)
        failed_quests.append(quest_id)
        quest_failed.emit(quest_id)
        # Process fail chain entries
        for chain_entry in runtime.quest_resource.next_quests_on_fail:
            if chain_entry.condition == null or _evaluate_single_condition(chain_entry.condition):
                start_quest(chain_entry.quest_id)

func _evaluate_conditions(conditions: Array) -> bool:
    # ALL conditions must be true (AND logic)
    if conditions.is_empty():
        return false  # Empty conditions = not auto-completable
    for condition in conditions:
        if not _evaluate_single_condition(condition):
            return false
    return true

func _evaluate_single_condition(condition: ConditionResource) -> bool:
    # Implement each condition type by querying the relevant system
    match condition.type:
        ConditionResource.ConditionType.ITEM_HELD:
            # return InventoryManager.has_item(condition.target)
            pass
        ConditionResource.ConditionType.DIALOGUE_COMPLETED:
            # return DialogueManager.is_completed(condition.target)
            pass
        ConditionResource.ConditionType.AREA_VISITED:
            # return AreaManager.has_visited(condition.target)
            pass
        ConditionResource.ConditionType.QUEST_COMPLETED:
            return condition.target in completed_quests
        ConditionResource.ConditionType.QUEST_STEP_COMPLETED:
            # target format: "quest_id:step_id"
            var parts := condition.target.split(":")
            if parts.size() == 2:
                var runtime := active_quests.get(StringName(parts[0]))
                if runtime:
                    return runtime.step_statuses.get(StringName(parts[1])) == QuestStepResource.StepStatus.COMPLETED
                return StringName(parts[0]) in completed_quests
            return false
        ConditionResource.ConditionType.FACTION_REP:
            # var rep := FactionManager.get_reputation(condition.target)
            # return _compare(rep, int(condition.value), condition.operator)
            pass
        ConditionResource.ConditionType.CREW_TRUST:
            # var trust := CrewManager.get_trust(condition.target)
            # return _compare(trust, int(condition.value), condition.operator)
            pass
        ConditionResource.ConditionType.FLAG_SET:
            # return GameState.has_flag(condition.target)
            pass
        ConditionResource.ConditionType.QUEST_ACTIVE:
            return active_quests.has(StringName(condition.target))
        ConditionResource.ConditionType.CUSTOM:
            # Call registered evaluator
            pass
    return false

func _compare(actual: int, expected: int, op: ConditionResource.Operator) -> bool:
    match op:
        ConditionResource.Operator.EQ:  return actual == expected
        ConditionResource.Operator.GT:  return actual > expected
        ConditionResource.Operator.LT:  return actual < expected
        ConditionResource.Operator.GTE: return actual >= expected
        ConditionResource.Operator.LTE: return actual <= expected
        ConditionResource.Operator.NEQ: return actual != expected
    return false

func _has_potential(step: QuestStepResource) -> bool:
    # For hidden steps: check if activation is even possible
    # Simple version: always return true (they'll just sit active but hidden)
    return true

# ── Save / Load ──

func save_data() -> Dictionary:
    var active := {}
    for quest_id in active_quests:
        active[quest_id] = active_quests[quest_id].serialize()
    return {
        "active_quests": active,
        "completed_quests": completed_quests.duplicate(),
        "failed_quests": failed_quests.duplicate(),
    }

func load_data(data: Dictionary) -> void:
    completed_quests = data.get("completed_quests", [])
    failed_quests = data.get("failed_quests", [])
    active_quests.clear()
    var active: Dictionary = data.get("active_quests", {})
    for quest_id in active:
        var quest_res := quest_registry.get(StringName(quest_id)) as QuestResource
        if quest_res:
            var runtime := QuestRuntimeData.new(quest_res)
            var saved: Dictionary = active[quest_id]
            runtime.step_statuses = saved.get("step_statuses", {})
            runtime.started_at = saved.get("started_at", 0.0)
            runtime.completed_hidden_steps = saved.get("completed_hidden_steps", [])
            active_quests[StringName(quest_id)] = runtime
```

### Step 5: Quest Panel UI (Ship Computer)

The quest panel opens when the player clicks the QUESTS button. Reference `QuestUI.jsx` for exact layout.

**Layout structure**:
```
CanvasLayer "QuestPanel"
└── PanelContainer "Root" (centered, 780x520)
    ├── VBoxContainer
    │   ├── HBoxContainer "Header"
    │   │   ├── Label "ATLAS MISSION LOG"
    │   │   ├── Label "SHIP COMPUTER // DECK 2"
    │   │   └── Button "CLOSE [ESC]"
    │   └── HSplitContainer "Body"
    │       ├── ScrollContainer "QuestList" (280px wide)
    │       │   └── VBoxContainer
    │       │       └── (QuestListItem instances)
    │       └── ScrollContainer "QuestDetail"
    │           └── VBoxContainer
    │               ├── HBoxContainer (TypeBadge + Status)
    │               ├── Label "Title"
    │               ├── Label "Description"
    │               ├── HSeparator (glow line)
    │               ├── Label "ATLAS NOTES"
    │               ├── VBoxContainer "StepsList"
    │               │   └── (QuestStepItem instances)
    │               ├── HSeparator
    │               ├── Label "PROJECTED OUTCOME"
    │               ├── HFlowContainer "RewardTags"
    │               └── Button "ABANDON MISSION" (SIDE only)
```

**QuestStepItem** must include:
- Status circle (completed=green checkmark, active=cyan dot, locked=gray empty)
- Step name (or "..." if locked)
- **A "?" TextureButton** next to steps that have a `hint` — clicking it calls:
  ```gdscript
  NotificationManager.show_notification("atlas_hint", "ATLAS", step.hint)
  ```

**Colors (from QuestUI.jsx)**:
```
Background:       #080c18 (bg)
Panel:            rgba(8, 16, 32, 0.92) (bgPanel)
Border:           rgba(0, 200, 255, 0.25)
Border bright:    rgba(0, 200, 255, 0.5)
Accent:           #00c8ff
Accent dim:       rgba(0, 200, 255, 0.15)
Text primary:     #e8edf5
Text secondary:   #8a9bb5
Text muted:       #4a5a75
Gold:             #ffc107
Green:            #4caf50
Red:              #f44336
Orange:           #ff9800
Purple:           #b388ff
Button teal:      #00bfa5
```

**MAIN badge**: gold text, gold border, dark gold bg
**SIDE badge**: cyan text, cyan border, dark cyan bg
**Progress bar**: gold gradient for MAIN, cyan gradient for SIDE

### Step 6: Integration with Existing Systems

#### EventBus connections

In your existing EventBus (or wherever `show_dialogue` is defined), add these quest-related signals if they don't exist:

```gdscript
# In EventBus or equivalent
signal quest_event(event_type: StringName, event_data: Dictionary)
```

#### DialogueManager integration

When a dialogue completes or a choice triggers a quest:

```gdscript
# After dialogue finishes:
QuestManager.notify_event("dialogue_completed", {"id": dialogue_id})

# When a dialogue choice should start a quest:
QuestManager.start_quest("quest_id_here")
```

#### Other systems (add these calls where appropriate)

```gdscript
# AreaManager — when player enters a new area:
QuestManager.notify_event("area_visited", {"id": area_id})

# InventoryManager — when player gets/loses items:
QuestManager.notify_event("item_acquired", {"id": item_id})
QuestManager.notify_event("item_removed", {"id": item_id})

# FactionManager — when reputation changes:
QuestManager.notify_event("faction_rep_changed", {"id": faction_id, "value": new_value})

# CrewManager — when trust changes:
QuestManager.notify_event("crew_trust_changed", {"id": crew_member_id, "value": new_value})

# General flags:
QuestManager.notify_event("flag_set", {"flag": flag_name})
```

#### SaveManager integration

```gdscript
# In your save function:
var save_data := {
    # ... other save data ...
    "quests": QuestManager.save_data(),
}

# In your load function:
QuestManager.load_data(save_data.get("quests", {}))
```

### Step 7: Autoload Registration

Register in **Project > Project Settings > Autoload** (in this order):

| Name | Path |
|---|---|
| NotificationManager | `res://ui/notifications/notification_manager.gd` |
| QuestManager | `res://autoloads/quest_manager.gd` |

NotificationManager must load BEFORE QuestManager since QuestManager connects to it in `_ready()`.

---

## Notification System — Reusable API Reference

Any system can show notifications. The API:

```gdscript
# Simple usage:
NotificationManager.show_notification("info", "Title", "Message text")

# With custom duration:
NotificationManager.show_notification("atlas_hint", "ATLAS", "Hint text here", null, 8.0)

# With custom icon:
var my_icon := preload("res://assets/ui/icons/custom.svg")
NotificationManager.show_notification("reward", "FOUND", "Ancient relic", my_icon)

# Notification types available:
# "quest_started"   — cyan, "NEW MISSION"
# "step_completed"  — green, "OBJECTIVE COMPLETE"
# "reward"          — gold, "REWARD"
# "crew_trust"      — green, "CREW"
# "atlas_hint"      — cyan, "ATLAS"
# "info"            — cyan, "INFO"
# "warning"         — orange, "WARNING"

# Custom types can be registered:
NotificationManager.type_config["my_custom_type"] = {
    "color": Color("ff00ff"),
    "label": "CUSTOM",
    "default_icon": "icon_name"
}
```

**Signal-based usage** (for decoupled systems):

```gdscript
# Emit from anywhere:
NotificationManager.notification_requested.emit("reward", {
    "title": "RARE FIND",
    "message": "You found a Void Crystal",
    "duration": 6.0,
})
```

---

## Icon Assets

SVG icons are provided in `Quest System/assets/icons/`. Import them into `res://assets/ui/icons/` in your Godot project.

Each icon is 24x24, single-color (white), designed to be tinted with `modulate` in Godot to match notification/UI colors.

---

## Testing Checklist

After implementation, verify:

- [ ] Quest .tres files load and appear in QuestManager registry
- [ ] `start_quest()` activates first step and emits `quest_started`
- [ ] Notification toast appears on quest start (bottom-left, slides from left)
- [ ] Multiple notifications stack with 20px gap
- [ ] Notifications auto-dismiss after duration
- [ ] Clicking notification dismisses it
- [ ] `notify_event()` correctly evaluates step conditions
- [ ] Step completion grants rewards and shows reward notification
- [ ] Hidden steps don't appear in quest panel or hints
- [ ] "?" button on step shows ATLAS hint as blue notification
- [ ] Quest chaining works: completing quest A starts quest B
- [ ] Conditional chaining: hidden step completion gates which next quest starts
- [ ] Side quests can be cancelled, main quests cannot
- [ ] Save/load preserves all quest state
- [ ] Quest panel shows correct progress bars and step statuses
- [ ] ABANDON MISSION button only appears for SIDE quests

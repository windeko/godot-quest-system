# Quest Manager + "Find Astro" Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build QuestManager autoload (quest backend) and implement the first quest "Find Astro" with branching moral choice.

**Architecture:** QuestManager singleton holds quest definitions and runtime state. Quest definitions are Dictionary constants (same format as the existing quest panel UI). State is serialized through GameState's save/load system. Dialogue files call QuestManager methods for conditions and progression. Universe.gd and astro-capsule.gd trigger step completions.

**Tech Stack:** Godot 4.6, GDScript, DialogueManager addon, existing quest panel UI.

**Design doc:** `docs/plans/2026-03-27-quest-manager-find-astro-design.md`

**Reference files:**
- Quest panel: `scenes/ui/quest-panel/quest-panel.gd` (SAMPLE_QUESTS format at lines 38-88)
- GameState: `scripts/game-state.gd` (save_to_slot at line 210, reset at line 91, has_planet_quests stub at line 54)
- Universe: `scenes/universe/universe.gd` (_try_spawn_astro_capsule at line 340, _do_system_transition at line 129)
- Astro capsule: `scenes/space/astro-capsule/astro-capsule.gd` (_collect at line 37)
- Planet dialog: `scenes/planet-surface/planet-dialog/planet-dialog.gd` (setup at line 25)
- Default dialogue: `data/dialogue/planets/default.dialogue`
- Existing astro dialogue: `data/dialogue/astro_rescue.dialogue`
- Autoloads: `project.godot` lines 28-38
- Item paths: `data/items/frozen-water-crystals.tres`, `data/items/circuit-boards.tres`, `data/items/quantum-cells.tres`, `data/items/metal-ore.tres`
- Characters: `docs/characters.md`, `docs/characters/08_Астро.md`
- Translation keys: `data/translations/ui.csv`

---

### Task 1: Create QuestManager autoload script

**Files:**
- Create: `scripts/quest-manager.gd`

**Step 1: Create the QuestManager script**

```gdscript
# scripts/quest-manager.gd
extends Node

signal quest_accepted(quest_id: String)
signal quest_completed(quest_id: String)
signal quest_abandoned(quest_id: String)
signal step_completed(quest_id: String, step_id: String)

## All quest definitions keyed by quest ID.
var _definitions: Dictionary = {}

## Runtime state for active quests. Keys = quest_id, values = state dict.
var active_quests: Dictionary = {}

## IDs of completed quests.
var completed_quests: Array[String] = []

## IDs of abandoned quests.
var abandoned_quests: Array[String] = []


func _ready() -> void:
	_register_quests()


# ---------------------------------------------------------------------------
#  Quest Definitions
# ---------------------------------------------------------------------------

func _register_quests() -> void:
	_define_quest({
		"id": "find_astro",
		"title": "QUEST_FIND_ASTRO_TITLE",
		"type": "SIDE",
		"planet": "Prime",
		"system": "Haven Mark",
		"description": "QUEST_FIND_ASTRO_DESC",
		"steps": [
			{ "id": "go_to_echo", "name": "QUEST_FIND_ASTRO_STEP_1", "hidden": false, "hint": "QUEST_FIND_ASTRO_HINT_1" },
			{ "id": "find_capsule", "name": "QUEST_FIND_ASTRO_STEP_2", "hidden": false },
			{ "id": "give_water", "name": "QUEST_FIND_ASTRO_STEP_3", "hidden": false },
			{ "id": "gather_fake_evidence", "name": "QUEST_FIND_ASTRO_STEP_4", "hidden": true },
			{ "id": "return_to_prime", "name": "QUEST_FIND_ASTRO_STEP_5", "hidden": false },
			{ "id": "deliver_report", "name": "QUEST_FIND_ASTRO_STEP_6", "hidden": false },
		],
		"rewards": {
			"give_astro": [
				{ "type": "MONEY", "amount": 10000 },
				{ "type": "FACTION_REP", "target": "Lizards", "amount": 5 },
			],
			"trick": [
				{ "type": "MONEY", "amount": 3000 },
				{ "type": "FACTION_REP", "target": "Lizards", "amount": 5 },
			],
		},
		"abandon_penalty": { "type": "FACTION_REP", "target": "Lizards", "amount": -10 },
	})


func _define_quest(definition: Dictionary) -> void:
	_definitions[definition["id"]] = definition


# ---------------------------------------------------------------------------
#  Query API (callable from .dialogue files)
# ---------------------------------------------------------------------------

func has_quests_for_planet(planet: String, system: String) -> bool:
	for quest_id: String in _definitions:
		var def: Dictionary = _definitions[quest_id]
		if def.get("planet", "") != planet or def.get("system", "") != system:
			continue
		# Quest available if not active, not completed, not abandoned
		if quest_id not in active_quests and quest_id not in completed_quests and quest_id not in abandoned_quests:
			return true
	# Also check if there's an active quest with a return step for this planet
	for quest_id: String in active_quests:
		var def: Dictionary = _definitions.get(quest_id, {})
		if def.get("planet", "") == planet and def.get("system", "") == system:
			var state: Dictionary = active_quests[quest_id]
			var step: String = state.get("current_step", "")
			if step == "return_to_prime" or step == "deliver_report":
				return true
	return false


func is_quest_available(quest_id: String) -> bool:
	return quest_id in _definitions and quest_id not in active_quests and quest_id not in completed_quests and quest_id not in abandoned_quests


func is_quest_active(quest_id: String) -> bool:
	return quest_id in active_quests and active_quests[quest_id].get("status", "") == "ACTIVE"


func is_quest_completed(quest_id: String) -> bool:
	return quest_id in completed_quests


func get_step_status(quest_id: String, step_id: String) -> String:
	if quest_id not in active_quests:
		return "LOCKED"
	var state: Dictionary = active_quests[quest_id]
	return state.get("step_statuses", {}).get(step_id, "LOCKED")


# ---------------------------------------------------------------------------
#  Progression API
# ---------------------------------------------------------------------------

func accept_quest(quest_id: String) -> void:
	if quest_id not in _definitions:
		push_warning("QuestManager: unknown quest '%s'" % quest_id)
		return
	if quest_id in active_quests:
		return

	var def: Dictionary = _definitions[quest_id]
	var steps: Array = def.get("steps", [])
	var step_statuses: Dictionary = {}
	for i: int in range(steps.size()):
		var step: Dictionary = steps[i]
		step_statuses[step["id"]] = "ACTIVE" if i == 0 else "LOCKED"

	active_quests[quest_id] = {
		"status": "ACTIVE",
		"current_step": steps[0]["id"] if steps.size() > 0 else "",
		"step_statuses": step_statuses,
		"flags": {},
	}

	quest_accepted.emit(quest_id)
	NotificationManager.show_notification(&"info", tr("NOTIF_NEW_MISSION"), tr(def.get("title", "")))


func complete_step(quest_id: String, step_id: String) -> void:
	if quest_id not in active_quests:
		return
	var state: Dictionary = active_quests[quest_id]
	var statuses: Dictionary = state["step_statuses"]
	if statuses.get(step_id, "") != "ACTIVE":
		return

	statuses[step_id] = "COMPLETED"
	step_completed.emit(quest_id, step_id)

	var def: Dictionary = _definitions[quest_id]
	var step_name: String = ""
	for s: Dictionary in def.get("steps", []):
		if s["id"] == step_id:
			step_name = tr(s.get("name", ""))
			break
	NotificationManager.show_notification(&"step_completed", step_name, "")

	# Advance to next non-completed, non-locked step
	_advance_to_next_step(quest_id)


func reveal_step(quest_id: String, step_id: String) -> void:
	if quest_id not in active_quests:
		return
	var state: Dictionary = active_quests[quest_id]
	# Unhide in definition runtime copy
	# (hidden is visual only — the step_statuses dict controls progression)

	# If step is LOCKED and should become ACTIVE, caller must also set it
	# This method just marks it visible in the UI
	var def: Dictionary = _definitions[quest_id]
	for step: Dictionary in def.get("steps", []):
		if step["id"] == step_id:
			step["hidden"] = false
			break


func activate_step(quest_id: String, step_id: String) -> void:
	if quest_id not in active_quests:
		return
	var state: Dictionary = active_quests[quest_id]
	state["step_statuses"][step_id] = "ACTIVE"


func set_flag(quest_id: String, flag: String, value: Variant) -> void:
	if quest_id not in active_quests:
		return
	active_quests[quest_id]["flags"][flag] = value


func get_flag(quest_id: String, flag: String) -> Variant:
	if quest_id not in active_quests:
		return false
	return active_quests[quest_id].get("flags", {}).get(flag, false)


func complete_quest(quest_id: String, reward_key: String = "") -> void:
	if quest_id not in active_quests:
		return

	var def: Dictionary = _definitions[quest_id]
	active_quests[quest_id]["status"] = "COMPLETED"

	# Apply rewards
	var rewards_dict: Variant = def.get("rewards", {})
	var rewards: Array = []
	if rewards_dict is Dictionary and reward_key != "":
		rewards = rewards_dict.get(reward_key, [])
	elif rewards_dict is Array:
		rewards = rewards_dict

	for reward: Dictionary in rewards:
		_apply_reward(reward)

	active_quests.erase(quest_id)
	completed_quests.append(quest_id)
	quest_completed.emit(quest_id)


func abandon_quest(quest_id: String) -> void:
	if quest_id not in active_quests:
		return

	var def: Dictionary = _definitions[quest_id]

	# TODO: Apply abandon_penalty via reputation system when implemented
	var penalty: Dictionary = def.get("abandon_penalty", {})
	if not penalty.is_empty():
		push_warning("QuestManager: abandon penalty for '%s' not applied — reputation system not yet implemented. Penalty: %s" % [quest_id, str(penalty)])

	active_quests.erase(quest_id)
	abandoned_quests.append(quest_id)
	quest_abandoned.emit(quest_id)
	NotificationManager.show_notification(&"warning", tr("QUEST_ABANDONED_NOTIF"), tr(def.get("title", "")))


# ---------------------------------------------------------------------------
#  Cargo helpers (delegate to player storage)
# ---------------------------------------------------------------------------

func has_item_in_cargo(item_path: String, count: int) -> bool:
	var storage: StorageComponent = _get_player_storage()
	if storage == null:
		return false
	return storage.count_item_by_path(item_path) >= count


func remove_from_cargo(item_path: String, count: int) -> void:
	var storage: StorageComponent = _get_player_storage()
	if storage == null:
		return
	storage.remove_item_by_path(item_path, count)


func _get_player_storage() -> StorageComponent:
	# On planet surface, use the landing storage
	if GameState.landing_storage != null:
		return GameState.landing_storage
	# In space, find the Player node
	var player: Node = get_tree().get_first_node_in_group("Player")
	if player and player.has_node("StorageComponent"):
		return player.get_node("StorageComponent") as StorageComponent
	return null


# ---------------------------------------------------------------------------
#  Reward application
# ---------------------------------------------------------------------------

func _apply_reward(reward: Dictionary) -> void:
	var reward_type: String = reward.get("type", "")
	match reward_type:
		"MONEY":
			var amount: int = reward.get("amount", 0)
			_add_money(amount)
			NotificationManager.show_notification(&"reward", tr("NOTIF_REWARD"), "+%d c" % amount)
		"FACTION_REP":
			# TODO: Apply to reputation system when implemented
			var target: String = reward.get("target", "")
			var amount: int = reward.get("amount", 0)
			push_warning("QuestManager: faction rep reward not applied — reputation system not yet implemented. +%d %s" % [amount, target])
		"XP":
			# TODO: Apply to player XP
			push_warning("QuestManager: XP reward not applied — system not yet connected")
		_:
			push_warning("QuestManager: unknown reward type '%s'" % reward_type)


func _add_money(amount: int) -> void:
	# On planet surface
	if GameState.landing_player_ref != null:
		GameState.landing_player_ref.money += amount
		GameState.player_snapshot["money"] = GameState.landing_player_ref.money
		return
	# In space
	var player: Node = get_tree().get_first_node_in_group("Player")
	if player and "money" in player:
		player.money += amount


# ---------------------------------------------------------------------------
#  UI API
# ---------------------------------------------------------------------------

func get_active_quests_for_ui() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest_id: String in active_quests:
		var def: Dictionary = _definitions.get(quest_id, {})
		var state: Dictionary = active_quests[quest_id]
		var statuses: Dictionary = state.get("step_statuses", {})

		# Build steps with runtime statuses merged
		var ui_steps: Array[Dictionary] = []
		for step_def: Dictionary in def.get("steps", []):
			var step_copy: Dictionary = step_def.duplicate()
			step_copy["status"] = statuses.get(step_def["id"], "LOCKED")
			# Translate name and hint
			step_copy["name"] = tr(step_def.get("name", ""))
			if step_def.has("hint"):
				step_copy["hint"] = tr(step_def["hint"])
			ui_steps.append(step_copy)

		# Build rewards — use the first available reward set for display
		var rewards_raw: Variant = def.get("rewards", [])
		var ui_rewards: Array = []
		if rewards_raw is Dictionary:
			# Multiple reward paths — show all unique reward types
			for key: String in rewards_raw:
				for r: Dictionary in rewards_raw[key]:
					var already: bool = false
					for existing: Dictionary in ui_rewards:
						if existing.get("type", "") == r.get("type", "") and existing.get("target", "") == r.get("target", ""):
							already = true
							break
					if not already:
						ui_rewards.append(r)
		elif rewards_raw is Array:
			ui_rewards = rewards_raw

		result.append({
			"id": quest_id,
			"title": tr(def.get("title", "")),
			"type": def.get("type", "SIDE"),
			"status": state.get("status", "ACTIVE"),
			"description": tr(def.get("description", "")),
			"steps": ui_steps,
			"rewards": ui_rewards,
		})
	return result


# ---------------------------------------------------------------------------
#  Step advancement
# ---------------------------------------------------------------------------

func _advance_to_next_step(quest_id: String) -> void:
	var def: Dictionary = _definitions[quest_id]
	var state: Dictionary = active_quests[quest_id]
	var statuses: Dictionary = state["step_statuses"]
	var steps: Array = def.get("steps", [])

	for step: Dictionary in steps:
		var sid: String = step["id"]
		if statuses.get(sid, "LOCKED") == "LOCKED":
			statuses[sid] = "ACTIVE"
			state["current_step"] = sid
			return

	# All steps completed or no more locked steps
	state["current_step"] = ""


# ---------------------------------------------------------------------------
#  Serialization
# ---------------------------------------------------------------------------

func serialize() -> Dictionary:
	return {
		"active_quests": active_quests.duplicate(true),
		"completed_quests": completed_quests.duplicate(),
		"abandoned_quests": abandoned_quests.duplicate(),
	}


func deserialize(data: Dictionary) -> void:
	active_quests = data.get("active_quests", {})
	# Ensure proper types after JSON round-trip
	var loaded_completed: Variant = data.get("completed_quests", [])
	completed_quests.clear()
	for id: Variant in loaded_completed:
		completed_quests.append(str(id))
	var loaded_abandoned: Variant = data.get("abandoned_quests", [])
	abandoned_quests.clear()
	for id: Variant in loaded_abandoned:
		abandoned_quests.append(str(id))


func reset() -> void:
	active_quests.clear()
	completed_quests.clear()
	abandoned_quests.clear()
```

**Step 2: Verify no syntax errors**

Open the file in the IDE and check for red squiggles. `StorageComponent.count_item_by_path()` and `StorageComponent.remove_item_by_path()` may not exist yet — they will be added in Task 3.

---

### Task 2: Add StorageComponent cargo query methods

**Files:**
- Modify: `scripts/components/storage-component/storage-component.gd`

QuestManager needs `count_item_by_path()` and `remove_item_by_path()` on StorageComponent.

**Step 1: Read the existing StorageComponent to find where to add methods**

Read `scripts/components/storage-component/storage-component.gd` — find the existing `get_slot()`, `add_item()`, `remove_item()` methods and add new ones nearby.

**Step 2: Add count_item_by_path()**

```gdscript
## Counts total quantity of an item across all slots matching the resource path.
func count_item_by_path(item_path: String) -> int:
	var total: int = 0
	for i: int in range(max_slots):
		var slot: Variant = get_slot(i)
		if slot == null:
			continue
		var item: ItemData = slot["item"]
		if item.resource_path == item_path:
			total += slot["quantity"]
	return total
```

**Step 3: Add remove_item_by_path()**

```gdscript
## Removes up to `count` of an item by resource path across all slots.
func remove_item_by_path(item_path: String, count: int) -> void:
	var remaining: int = count
	for i: int in range(max_slots):
		if remaining <= 0:
			break
		var slot: Variant = get_slot(i)
		if slot == null:
			continue
		var item: ItemData = slot["item"]
		if item.resource_path != item_path:
			continue
		var qty: int = slot["quantity"]
		if qty <= remaining:
			remaining -= qty
			clear_slot(i)
		else:
			set_slot(i, item, qty - remaining, slot.get("avg_purchase_price", 0))
			remaining = 0
```

---

### Task 3: Register QuestManager autoload + integrate save/load

**Files:**
- Modify: `project.godot:38` (add autoload after NotificationManager)
- Modify: `scripts/game-state.gd` (save/load/reset integration)

**Step 1: Add autoload to project.godot**

After line 38 (`NotificationManager=...`), add:
```
QuestManager="*res://scripts/quest-manager.gd"
```

**Step 2: Update GameState.reset() (line 91)**

Add after `landing_player_ref = null` (line 102):
```gdscript
	QuestManager.reset()
```

**Step 3: Update GameState.save_to_slot() (line 215)**

After `data["economy"] = Economy.serialize()` (line 264), add:
```gdscript
	data["quests"] = QuestManager.serialize()
```

**Step 4: Update GameState.apply_loaded_data() (line 311)**

After `Economy.deserialize(data.get("economy", {}))` (line 323), add:
```gdscript
	QuestManager.deserialize(data.get("quests", {}))
```

**Step 5: Update GameState.load_and_route() planet branch (line 456)**

After `Economy.deserialize(data.get("economy", {}))` (line 456), add:
```gdscript
		QuestManager.deserialize(data.get("quests", {}))
```

**Step 6: Update GameState.has_planet_quests()**

Replace the stub (lines 52-57) with:
```gdscript
func has_planet_quests() -> bool:
	var planet_name: String = landed_planet.get("name", "")
	var system_name: String = landed_planet.get("system", "")
	if system_name.is_empty():
		system_name = current_system
	return QuestManager.has_quests_for_planet(planet_name, system_name)
```

**Note:** `landed_planet` currently does not store `"system"`. We need to add it. In `scenes/ships/player/player.gd` or wherever `landed_planet` is populated, add `"system": GameState.current_system`. Check `scenes/space/_planet/planet.gd` for where `landed_planet` is built.

---

### Task 4: Add "system" key to landed_planet

**Files:**
- Find and modify: the code that populates `GameState.landed_planet`

**Step 1: Find where landed_planet is set**

Grep for `landed_planet =` or `landed_planet[` in `.gd` files to find where the dictionary is constructed.

**Step 2: Add system key**

Add `"system": GameState.current_system` to the dictionary where `landed_planet` is constructed.

---

### Task 5: Quest Panel — replace SAMPLE_QUESTS with QuestManager

**Files:**
- Modify: `scenes/ui/quest-panel/quest-panel.gd`

**Step 1: Remove SAMPLE_QUESTS constant**

Delete lines 38-88 (the entire `const SAMPLE_QUESTS` block).

**Step 2: Update _populate_quest_list()**

Replace:
```gdscript
	for quest: Dictionary in SAMPLE_QUESTS:
```
with:
```gdscript
	var quests: Array[Dictionary] = QuestManager.get_active_quests_for_ui()
	for quest: Dictionary in quests:
```

**Step 3: Update _find_quest()**

Replace:
```gdscript
func _find_quest(quest_id: String) -> Dictionary:
	for q: Dictionary in SAMPLE_QUESTS:
		if q.get("id", "") == quest_id:
			return q
	return {}
```
with:
```gdscript
func _find_quest(quest_id: String) -> Dictionary:
	for q: Dictionary in QuestManager.get_active_quests_for_ui():
		if q.get("id", "") == quest_id:
			return q
	return {}
```

**Step 4: Update open() to refresh quest list**

Add `_populate_quest_list()` call at the start of `open()`:
```gdscript
func open() -> void:
	if _is_open:
		return
	_populate_quest_list()
	_show_empty()
	_selected_quest_id = ""
	# ... rest of existing open code
```

**Step 5: Update _on_abandon_pressed()**

Replace the stub with actual QuestManager call:
```gdscript
func _on_abandon_pressed() -> void:
	if _selected_quest_id.is_empty():
		return
	QuestManager.abandon_quest(_selected_quest_id)
	_populate_quest_list()
	_show_empty()
	_selected_quest_id = ""
```

---

### Task 6: Update default.dialogue routing

**Files:**
- Modify: `data/dialogue/planets/default.dialogue`
- Modify: `data/dialogue/planets/default.csv`

**Step 1: Update default.dialogue**

The `quests_available` section needs to route based on quest state:

```
~ start
Governor: Greetings, traveller.
- Tell me about this planet.
	Governor: There is little to say. Life goes on.
	=> END
- Do you have any quests for me?
	=> check_quests
- I'll be on my way.
	=> END

~ check_quests
if GameState.has_planet_quests()
	=> quests_available
else
	=> no_quests

~ quests_available
if QuestManager.is_quest_active("find_astro")
	if QuestManager.get_step_status("find_astro", "deliver_report") == "ACTIVE"
		Governor: You're back. What did you find?
		=> END
	else
		Governor: You have an active assignment. Complete it first.
		=> END
else
	Governor: We detected an unknown signal coming from the Echo Refuge system. We need someone to investigate.
	Governor: Go there, find the source, and bring back whatever you discover. We'll compensate you for your trouble.
	- I'll take the job.
		do QuestManager.accept_quest("find_astro")
		Governor: Good. Head to Echo Refuge and report back when you have something.
		=> END
	- Not interested.
		Governor: Suit yourself.
		=> END

~ no_quests
Governor: Not at the moment. Check back later, traveller.
=> END
```

**Step 2: Update default.csv**

Update with all new lines and translations for 4 languages (en, ru, sr_Latn, de).

---

### Task 7: Update capsule spawn logic

**Files:**
- Modify: `scenes/universe/universe.gd:340-349`

**Step 1: Replace _try_spawn_astro_capsule()**

```gdscript
func _try_spawn_astro_capsule() -> void:
	if GameState.current_system != "Echo Refuge":
		return
	if GameState.has_crew_member("astro"):
		return
	if QuestManager.get_step_status("find_astro", "find_capsule") != "ACTIVE":
		return
	var capsule: Node2D = _astro_capsule_scene.instantiate()
	capsule.position = Vector2(1200, -800)
	add_child(capsule)
```

---

### Task 8: Auto-detect system entry for quest step

**Files:**
- Modify: `scenes/universe/universe.gd`

**Step 1: Add quest step check in _do_system_transition()**

After `_try_spawn_astro_capsule()` (line 147), add:

```gdscript
	# Quest: auto-complete "go_to_echo" step when entering Echo Refuge
	if system_name == "Echo Refuge" and QuestManager.get_step_status("find_astro", "go_to_echo") == "ACTIVE":
		QuestManager.complete_step("find_astro", "go_to_echo")
```

**Step 2: Also check on initial load and takeoff**

Add the same check after each `_try_spawn_astro_capsule()` call in `_ready()` (lines 48, 53, 57):

```gdscript
	_check_system_quest_steps()
```

Add helper:
```gdscript
func _check_system_quest_steps() -> void:
	if GameState.current_system == "Echo Refuge" and QuestManager.get_step_status("find_astro", "go_to_echo") == "ACTIVE":
		QuestManager.complete_step("find_astro", "go_to_echo")
```

---

### Task 9: Update astro-capsule.gd — quest step on collect

**Files:**
- Modify: `scenes/space/astro-capsule/astro-capsule.gd:37-42`

**Step 1: Add quest step completion in _collect()**

```gdscript
func _collect() -> void:
	prompt_label.hide()
	_player_in_range = false
	GameState.add_crew_member("astro", GameState.current_system)
	if QuestManager.get_step_status("find_astro", "find_capsule") == "ACTIVE":
		QuestManager.complete_step("find_astro", "find_capsule")
	Events.show_dialogue.emit("res://data/dialogue/astro_rescue.dialogue", "start")
	queue_free()
```

---

### Task 10: Create astro_rescue_water.dialogue

**Files:**
- Create: `data/dialogue/astro_rescue_water.dialogue`
- Create: `data/dialogue/astro_rescue_water.csv`

**Step 1: Write the dialogue file**

Read `docs/characters/08_Астро.md` and `docs/characters.md` for Astro's voice. Astro is a cat — he communicates through actions, not words. The dialogue should be narrated/described rather than spoken. Use the godot-dialogue-writer skill conventions.

```
~ start
Astro: *stares at your cargo hold, then at you, then back at the cargo hold* [#portrait=astro_hungry]
Astro: *meows insistently* [#portrait=astro_hungry]
- Give 5 Frozen Water Crystals
	do QuestManager.remove_from_cargo("res://data/items/frozen-water-crystals.tres", 5)
	do QuestManager.complete_step("find_astro", "give_water")
	Astro: *drinks eagerly, then purrs* [#portrait=astro_happy]
	Astro: *drags a circuit board across the floor toward you and looks up expectantly* [#portrait=astro_serious]
	Astro: *pushes a datapad toward you with his paw — it shows a list of components* [#portrait=astro_serious]
	do QuestManager.set_flag("find_astro", "water_given", true)
	do QuestManager.reveal_step("find_astro", "gather_fake_evidence")
	do QuestManager.activate_step("find_astro", "gather_fake_evidence")
	=> END
- Not now.
	Astro: *turns away and curls up* [#portrait=astro_tired]
	=> END
```

**Step 2: Write the CSV translations**

`data/dialogue/astro_rescue_water.csv` with keys, en, ru, sr_Latn, de columns. Follow translation rules from the godot-dialogue-writer skill — preserve Astro's non-verbal action descriptions.

**Step 3: Trigger mechanism**

The water dialogue needs to trigger when the player has 5 water and the `give_water` step is ACTIVE. Add a check in `astro-capsule.gd` — after the initial rescue dialogue ends, or as a periodic check. The simplest approach: after `astro_rescue.dialogue` ends, if `give_water` step is ACTIVE, auto-trigger the water dialogue.

Modify `scenes/space/astro-capsule/astro-capsule.gd` `_collect()` or add a listener in `universe.gd` that watches for the rescue dialogue to end and then checks cargo for water.

Alternative (simpler): In `universe.gd._process()` or on a timer, check if `give_water` is ACTIVE and player has 5 water, then trigger the dialogue. Use `Events.show_dialogue.emit(...)`.

Add to `universe.gd`:
```gdscript
func _process(_delta: float) -> void:
	_check_water_quest_trigger()

var _water_dialogue_triggered: bool = false

func _check_water_quest_trigger() -> void:
	if _water_dialogue_triggered:
		return
	if GameState.dialogue_active:
		return
	if QuestManager.get_step_status("find_astro", "give_water") != "ACTIVE":
		return
	if not GameState.has_crew_member("astro"):
		return
	if not QuestManager.has_item_in_cargo("res://data/items/frozen-water-crystals.tres", 5):
		return
	_water_dialogue_triggered = true
	Events.show_dialogue.emit("res://data/dialogue/astro_rescue_water.dialogue", "start")
```

Reset `_water_dialogue_triggered = false` in `_do_system_transition()` and `_do_takeoff_spawn()`.

---

### Task 11: Create beginning_astro_rescue.dialogue (return branch)

**Files:**
- Create: `data/dialogue/planets/beginning_astro_rescue.dialogue`
- Create: `data/dialogue/planets/beginning_astro_rescue.csv`

The quest-giving part is handled in `default.dialogue` (Task 6). This file handles the RETURN branch when the player comes back to Prime with Astro.

**Step 1: Write the dialogue**

```
~ return
Governor: You're back. Show me what you found in Echo Refuge.
if GameState.has_crew_member("astro") and QuestManager.has_item_in_cargo("res://data/items/circuit-boards.tres", 2) and QuestManager.has_item_in_cargo("res://data/items/quantum-cells.tres", 2) and QuestManager.has_item_in_cargo("res://data/items/metal-ore.tres", 5)
	=> choice_both
elif GameState.has_crew_member("astro")
	=> choice_give_only
else
	Governor: Where is the specimen? You were supposed to bring it back.
	=> END

~ choice_both
- Here is the specimen we found. [Hand over Astro]
	=> give_astro
- The artifact was destroyed by pirates. Here's what's left of it.
	=> trick

~ choice_give_only
- Here is the specimen we found. [Hand over Astro]
	=> give_astro
- I'm still working on it.
	Governor: Don't take too long.
	=> END

~ give_astro
Governor: Excellent. This biological specimen is remarkable. Our researchers will study it thoroughly.
do GameState.crew.erase("astro")
do QuestManager.complete_step("find_astro", "deliver_report")
do QuestManager.complete_quest("find_astro", "give_astro")
Governor: Here is your payment. 10,000 credits, as promised.
=> END

~ trick
do QuestManager.remove_from_cargo("res://data/items/circuit-boards.tres", 2)
do QuestManager.remove_from_cargo("res://data/items/quantum-cells.tres", 2)
do QuestManager.remove_from_cargo("res://data/items/metal-ore.tres", 5)
Governor: Hmm. These components are... interesting. Not what we expected, but they may prove useful for research.
do QuestManager.set_flag("find_astro", "chose_trick", true)
do QuestManager.complete_step("find_astro", "deliver_report")
do QuestManager.complete_quest("find_astro", "trick")
Governor: Here is your payment. 3,000 credits for the salvage.
=> END
```

**Step 2: Write the CSV translations**

**Step 3: Wire the routing in default.dialogue**

The `quests_available` section in `default.dialogue` (Task 6) already routes to the return branch when `deliver_report` step is ACTIVE. However, since it's a different dialogue file, we need to use `Events.show_dialogue` or load it directly.

**Important:** The DialogueManager can only work with one resource at a time in the planet-dialog. The cleanest approach: instead of loading a separate file, include all the return branch text directly in `default.dialogue` under the `quests_available` section. This avoids the complexity of switching dialogue resources mid-conversation.

**Revised approach:** Merge the return dialogue INTO `default.dialogue` under the `quests_available` title. See Task 6 — the `quests_available` section already contains the quest acceptance flow AND the return flow. The `beginning_astro_rescue.dialogue` file is NOT needed as a separate file — everything lives in `default.dialogue`.

---

### Task 12: Auto-detect planet landing for return step

**Files:**
- Modify: `scenes/planet-surface/planet-surface.gd`

**Step 1: Check quest step on planet landing**

In `_ready()` or `_setup_ui()`, after reading `GameState.landed_planet`, check if the player has returned to the quest planet:

```gdscript
func _check_quest_landing() -> void:
	var data: Dictionary = GameState.landed_planet
	var planet_name: String = data.get("name", "")
	var system_name: String = data.get("system", GameState.current_system)
	if planet_name == "Prime" and system_name == "Haven Mark":
		if QuestManager.get_step_status("find_astro", "return_to_prime") == "ACTIVE":
			QuestManager.complete_step("find_astro", "return_to_prime")
```

Call this from `_ready()` after `_setup_ui()`.

---

### Task 13: Add translation keys

**Files:**
- Modify: `data/translations/ui.csv`

**Step 1: Add quest translation keys**

```
QUEST_FIND_ASTRO_TITLE,FIND ASTRO,НАЙТИ АСТРО,PRONAĐI ASTRA,FINDE ASTRO
QUEST_FIND_ASTRO_DESC,"We detected an unknown signal from the Echo Refuge system. Investigate the source and report back.","Мы обнаружили неизвестный сигнал из системы Echo Refuge. Исследуйте источник и доложите.","Detektovali smo nepoznat signal iz sistema Echo Refuge. Istražite izvor i javite se.","Wir haben ein unbekanntes Signal aus dem Echo Refuge-System empfangen. Untersuchen Sie die Quelle und berichten Sie."
QUEST_FIND_ASTRO_STEP_1,Go to Echo Refuge system,Отправиться в систему Echo Refuge,Idi u sistem Echo Refuge,Zum Echo Refuge-System reisen
QUEST_FIND_ASTRO_STEP_2,Find the signal source,Найти источник сигнала,Pronađi izvor signala,Signalquelle finden
QUEST_FIND_ASTRO_STEP_3,Give Astro 5 Frozen Water Crystals,Отдать Астро 5 замороженных кристаллов воды,Daj Astru 5 zamrznutih kristala vode,Astro 5 gefrorene Wasserkristalle geben
QUEST_FIND_ASTRO_STEP_4,"Gather 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore","Собрать 2 печатные платы, 2 квантовые ячейки, 5 металлической руды","Sakupi 2 štampane ploče, 2 kvantne ćelije, 5 metalne rude","2 Leiterplatten, 2 Quantenzellen, 5 Metallerz sammeln"
QUEST_FIND_ASTRO_STEP_5,Return to Professor Vrzorakh on Prime,Вернуться к профессору Взоражу на Prime,Vrati se profesoru Vrzorahu na Prime,Zu Professor Vrzorakh auf Prime zurückkehren
QUEST_FIND_ASTRO_STEP_6,Deliver the report,Сдать отчёт,Predaj izveštaj,Bericht abliefern
QUEST_FIND_ASTRO_HINT_1,"Echo Refuge is a Federation trade hub. Check the galaxy map for its location.","Echo Refuge — торговый узел Федерации. Проверьте карту галактики.","Echo Refuge je trgovački centar Federacije. Proverite mapu galaksije.","Echo Refuge ist ein Handels-Hub der Föderation. Prüfen Sie die Galaxiekarte."
QUEST_ABANDONED_NOTIF,MISSION ABANDONED,МИССИЯ ОТМЕНЕНА,MISIJA NAPUŠTENA,MISSION ABGEBROCHEN
```

---

### Task 14: Commit all changes

**Step 1: Review all modified files**

```bash
git status
git diff
```

**Step 2: Commit in logical groups**

```bash
# QuestManager core
git add scripts/quest-manager.gd scripts/components/storage-component/storage-component.gd
git commit -m "feat: add QuestManager autoload with quest definitions, state tracking, and cargo helpers"

# Integration
git add project.godot scripts/game-state.gd scenes/ui/quest-panel/quest-panel.gd
git commit -m "feat: integrate QuestManager with save/load, quest panel, and planet quest checks"

# Quest content
git add data/dialogue/ data/translations/ui.csv
git commit -m "feat: add Find Astro quest dialogues and translations"

# Triggers
git add scenes/universe/universe.gd scenes/space/astro-capsule/astro-capsule.gd scenes/planet-surface/planet-surface.gd
git commit -m "feat: wire quest step triggers — capsule spawn, system entry, planet landing"
```

---

### Execution Notes

- **DialogueManager `do` syntax:** Verify that `do QuestManager.accept_quest("find_astro")` works in .dialogue files. The Dialogue Manager addon supports `do expression` for side effects. If not, use `set` or mutation syntax instead.
- **StorageComponent methods:** Verify that the existing `get_slot()`, `clear_slot()`, `set_slot()` method signatures match what's used in `count_item_by_path()` and `remove_item_by_path()`.
- **landed_planet["system"]:** This key doesn't exist yet — Task 4 must be done before Task 6 can work.
- **Portrait tags:** The water dialogue uses `[#portrait=astro_hungry]` etc. — verify these portrait files exist in `assets/images/portraits/astro/`. If not, ask the user to provide them.

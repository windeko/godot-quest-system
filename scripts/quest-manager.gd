extends Node

## QuestManager — autoload singleton that owns quest definitions, runtime state,
## and progression logic.  Dialogue scripts drive it via accept_quest(),
## complete_step(), etc.  The quest-panel UI reads get_active_quests_for_ui().

# ---------------------------------------------------------------------------
#  Signals
# ---------------------------------------------------------------------------

signal quest_accepted(quest_id: String)
signal quest_completed(quest_id: String)
signal quest_abandoned(quest_id: String)
signal step_completed(quest_id: String, step_id: String)
signal dialogue_trigger_requested(dialogue_path: String, title: String)

# ---------------------------------------------------------------------------
#  Quest definitions (static data loaded from JSON)
# ---------------------------------------------------------------------------

var _definitions: Dictionary = {}

# ---------------------------------------------------------------------------
#  Runtime state
# ---------------------------------------------------------------------------
## _active_quests[quest_id] = {
##     "status": "ACTIVE",
##     "steps": { step_id: "COMPLETED"|"ACTIVE"|"LOCKED" },
##     "hidden": { step_id: bool },
##     "flags": { arbitrary_key: Variant },
##     "_dialogue_triggered": { dialogue_path: true }  (transient, not saved)
## }
var _active_quests: Dictionary = {}
var _completed_quests: Dictionary = {}   # quest_id -> { "reward_key": String }
var _abandoned_quests: Dictionary = {}   # quest_id -> true

const QUESTS_DIR := "res://data/quests/"
const QUESTS_INDEX := "res://data/quests/_index.json"
const REQUIRED_FIELDS: Array[String] = ["id", "type", "steps", "rewards"]


func _ready() -> void:
	_register_all_definitions()


# ---------------------------------------------------------------------------
#  Definition registry — loads quests listed in res://data/quests/_index.json
# ---------------------------------------------------------------------------

func _register_all_definitions() -> void:
	var index_file := FileAccess.open(QUESTS_INDEX, FileAccess.READ)
	if index_file == null:
		push_error("QuestManager: Cannot open quest index: %s" % QUESTS_INDEX)
		return
	var json := JSON.new()
	if json.parse(index_file.get_as_text()) != OK:
		push_error("QuestManager: Failed to parse quest index: %s" % json.get_error_message())
		return
	var quest_ids: Variant = json.data
	if quest_ids is not Array:
		push_error("QuestManager: Quest index must be an Array.")
		return
	for quest_id: Variant in quest_ids:
		_load_quest_file(QUESTS_DIR + str(quest_id) + ".json")


func _load_quest_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("QuestManager: Cannot open quest file: %s" % path)
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_error("QuestManager: Failed to parse %s: %s" % [path, json.get_error_message()])
		return
	var data: Variant = json.data
	if data is not Dictionary:
		push_error("QuestManager: Root must be a Dictionary in %s" % path)
		return
	# Validate required fields
	for field: String in REQUIRED_FIELDS:
		if not data.has(field):
			push_error("QuestManager: Missing required field '%s' in %s" % [field, path])
			return
	# Validate steps have IDs
	var steps: Variant = data.get("steps", [])
	if steps is not Array or steps.is_empty():
		push_error("QuestManager: 'steps' must be a non-empty Array in %s" % path)
		return
	for i: int in range(steps.size()):
		var step: Variant = steps[i]
		if step is not Dictionary or not step.has("id"):
			push_error("QuestManager: Step %d missing 'id' in %s" % [i, path])
			return
	_definitions[data["id"]] = data


# =====================================================================
#  Query API  (called from .dialogue files and game logic)
# =====================================================================

func has_quests_for_planet(planet: String, system: String) -> bool:
	for quest_id: String in _definitions:
		var def: Dictionary = _definitions[quest_id]
		if def.get("planet", "") == planet and def.get("system", "") == system:
			if is_quest_available(quest_id):
				return true
	for quest_id: String in _active_quests:
		var def: Dictionary = _definitions.get(quest_id, {})
		if def.is_empty():
			continue
		if def.get("planet", "") == planet and def.get("system", "") == system:
			if is_quest_active(quest_id):
				return true
	return false


func is_quest_available(quest_id: String) -> bool:
	if not _definitions.has(quest_id):
		return false
	if _active_quests.has(quest_id):
		return false
	if _completed_quests.has(quest_id):
		return false
	if _abandoned_quests.has(quest_id):
		return false
	# Check prerequisites
	var requires: Array = _definitions[quest_id].get("requires", [])
	for req_id: Variant in requires:
		if not _completed_quests.has(str(req_id)):
			return false
	return true


func is_quest_active(quest_id: String) -> bool:
	return _active_quests.has(quest_id) and _active_quests[quest_id].get("status", "") == "ACTIVE"


func is_quest_completed(quest_id: String) -> bool:
	return _completed_quests.has(quest_id)


func get_step_status(quest_id: String, step_id: String) -> String:
	if not _active_quests.has(quest_id):
		if _completed_quests.has(quest_id):
			return "COMPLETED"
		return ""
	var runtime: Dictionary = _active_quests[quest_id]
	var steps: Dictionary = runtime.get("steps", {})
	return steps.get(step_id, "")


# =====================================================================
#  Trigger API — called by universe.gd / planet-surface.gd
# =====================================================================

## Called when the player enters a new star system.
func on_system_entered(system_name: String) -> void:
	for quest_id: String in _active_quests.keys():
		var def: Dictionary = _definitions.get(quest_id, {})
		var triggers: Array = def.get("triggers", {}).get("on_system_enter", [])
		for trigger: Dictionary in triggers:
			if trigger.get("system", "") != system_name:
				continue
			var step_id: String = trigger.get("completes_step", "")
			if step_id != "" and get_step_status(quest_id, step_id) == "ACTIVE":
				complete_step(quest_id, step_id)


## Called when the player lands on a planet.
func on_planet_landed(planet: String, system: String) -> void:
	for quest_id: String in _active_quests.keys():
		var def: Dictionary = _definitions.get(quest_id, {})
		var triggers: Array = def.get("triggers", {}).get("on_planet_land", [])
		for trigger: Dictionary in triggers:
			if trigger.get("planet", "") != planet or trigger.get("system", "") != system:
				continue
			var step_id: String = trigger.get("completes_step", "")
			if step_id != "" and get_step_status(quest_id, step_id) == "ACTIVE":
				complete_step(quest_id, step_id)


## Called periodically (timer) to check cargo-based step completions.
func check_cargo_triggers() -> void:
	for quest_id: String in _active_quests.keys():
		var def: Dictionary = _definitions.get(quest_id, {})
		# Cargo checks — auto-complete steps when items collected
		var cargo_checks: Array = def.get("triggers", {}).get("cargo_checks", [])
		for check: Dictionary in cargo_checks:
			var step_id: String = check.get("completes_step", "")
			if get_step_status(quest_id, step_id) != "ACTIVE":
				continue
			var items: Array = check.get("items", [])
			if _has_all_items(items):
				complete_step(quest_id, step_id)

		# Dialogue triggers — auto-trigger dialogue when conditions met
		var dialogue_triggers: Array = def.get("triggers", {}).get("dialogue_triggers", [])
		for dtrig: Dictionary in dialogue_triggers:
			var step_id: String = dtrig.get("step", "")
			if get_step_status(quest_id, step_id) != "ACTIVE":
				continue
			var dialogue_path: String = dtrig.get("dialogue", "")
			if dialogue_path.is_empty():
				continue
			# Don't re-trigger the same dialogue
			var triggered: Dictionary = _active_quests[quest_id].get("_dialogue_triggered", {})
			if triggered.has(dialogue_path):
				continue
			# Check crew requirement
			var requires_crew: String = dtrig.get("requires_crew", "")
			if requires_crew != "" and not GameState.has_crew_member(requires_crew):
				continue
			# Check item requirements
			var req_items: Array = dtrig.get("requires_items", [])
			if not _has_all_items(req_items):
				continue
			# All conditions met — trigger dialogue
			if not _active_quests[quest_id].has("_dialogue_triggered"):
				_active_quests[quest_id]["_dialogue_triggered"] = {}
			_active_quests[quest_id]["_dialogue_triggered"][dialogue_path] = true
			dialogue_trigger_requested.emit(dialogue_path, "start")


func _has_all_items(items: Array) -> bool:
	for item: Dictionary in items:
		var path: String = item.get("path", "")
		var count: int = int(item.get("count", 1))
		if not has_item_in_cargo(path, count):
			return false
	return true


# =====================================================================
#  Progression API
# =====================================================================

func accept_quest(quest_id: String) -> void:
	if not _definitions.has(quest_id):
		push_error("QuestManager: Unknown quest '%s'" % quest_id)
		return
	if _active_quests.has(quest_id):
		push_warning("QuestManager: Quest '%s' is already active." % quest_id)
		return

	var def: Dictionary = _definitions[quest_id]
	var step_defs: Array = def.get("steps", [])

	var steps: Dictionary = {}
	var hidden: Dictionary = {}
	for i: int in range(step_defs.size()):
		var s: Dictionary = step_defs[i]
		var sid: String = s["id"]
		steps[sid] = "ACTIVE" if i == 0 else "LOCKED"
		hidden[sid] = s.get("hidden", false)

	_active_quests[quest_id] = {
		"status": "ACTIVE",
		"steps": steps,
		"hidden": hidden,
		"flags": {},
	}

	quest_accepted.emit(quest_id)

	var title: String = tr(def.get("title_key", quest_id))
	NotificationManager.show_notification(
		&"info",
		tr("QUEST_NOTIFICATION_ACCEPTED"),
		title,
	)


func complete_step(quest_id: String, step_id: String) -> void:
	if not _active_quests.has(quest_id):
		push_error("QuestManager: Quest '%s' is not active." % quest_id)
		return

	var runtime: Dictionary = _active_quests[quest_id]
	var steps: Dictionary = runtime["steps"]
	if not steps.has(step_id):
		push_error("QuestManager: Unknown step '%s' in quest '%s'." % [step_id, quest_id])
		return
	if steps[step_id] == "COMPLETED":
		return

	steps[step_id] = "COMPLETED"

	step_completed.emit(quest_id, step_id)

	var def: Dictionary = _definitions.get(quest_id, {})
	var step_name: String = _get_step_name_translated(def, step_id)
	NotificationManager.show_notification(
		&"step_completed",
		tr("QUEST_NOTIFICATION_STEP_DONE"),
		step_name,
	)

	# Auto-advance: find the next LOCKED step in definition order and set it ACTIVE
	var step_defs: Array = def.get("steps", [])
	for s: Dictionary in step_defs:
		var sid: String = s["id"]
		if steps.get(sid, "") == "LOCKED":
			var is_hidden: bool = runtime["hidden"].get(sid, false)
			if not is_hidden:
				steps[sid] = "ACTIVE"
			break


func reveal_step(quest_id: String, step_id: String) -> void:
	if not _active_quests.has(quest_id):
		push_error("QuestManager: Quest '%s' is not active." % quest_id)
		return
	_active_quests[quest_id]["hidden"][step_id] = false


func activate_step(quest_id: String, step_id: String) -> void:
	if not _active_quests.has(quest_id):
		push_error("QuestManager: Quest '%s' is not active." % quest_id)
		return
	var steps: Dictionary = _active_quests[quest_id]["steps"]
	if steps.has(step_id):
		steps[step_id] = "ACTIVE"


func set_flag(quest_id: String, flag: String, value: Variant) -> void:
	if not _active_quests.has(quest_id):
		push_error("QuestManager: Quest '%s' is not active." % quest_id)
		return
	_active_quests[quest_id]["flags"][flag] = value


func get_flag(quest_id: String, flag: String) -> Variant:
	if not _active_quests.has(quest_id):
		return null
	return _active_quests[quest_id]["flags"].get(flag, null)


func complete_quest(quest_id: String, reward_key: String = "") -> void:
	if not _active_quests.has(quest_id):
		push_error("QuestManager: Quest '%s' is not active." % quest_id)
		return

	var def: Dictionary = _definitions.get(quest_id, {})
	var rewards_map: Variant = def.get("rewards", {})

	var rewards: Array = []
	if rewards_map is Dictionary:
		rewards = rewards_map.get(reward_key, [])
	elif rewards_map is Array:
		rewards = rewards_map

	for reward: Dictionary in rewards:
		_apply_reward(reward)

	_completed_quests[quest_id] = { "reward_key": reward_key }
	_active_quests.erase(quest_id)

	quest_completed.emit(quest_id)

	var title: String = tr(def.get("title_key", quest_id))
	NotificationManager.show_notification(
		&"success",
		tr("QUEST_NOTIFICATION_COMPLETED"),
		title,
	)


func abandon_quest(quest_id: String) -> void:
	if not _active_quests.has(quest_id):
		push_warning("QuestManager: Quest '%s' is not active — cannot abandon." % quest_id)
		return

	var def: Dictionary = _definitions.get(quest_id, {})

	var penalties: Array = def.get("abandon_penalty", [])
	if not penalties.is_empty():
		push_warning("QuestManager: Abandoning '%s' should apply penalty: %s (TODO: reputation system)" % [quest_id, str(penalties)])

	_abandoned_quests[quest_id] = true
	_active_quests.erase(quest_id)

	quest_abandoned.emit(quest_id)

	var title: String = tr(def.get("title_key", quest_id))
	NotificationManager.show_notification(
		&"warning",
		tr("QUEST_NOTIFICATION_ABANDONED"),
		title,
	)


# =====================================================================
#  Cargo helpers
# =====================================================================

func has_item_in_cargo(item_path: String, count: int) -> bool:
	var storage: StorageComponent = _get_player_storage()
	if storage == null:
		return false
	return storage.count_item_by_path(item_path) >= count


func remove_from_cargo(item_path: String, count: int) -> void:
	var storage: StorageComponent = _get_player_storage()
	if storage == null:
		push_error("QuestManager: No player storage available to remove items.")
		return
	storage.remove_item_by_path(item_path, count)


# =====================================================================
#  Player helpers (shared lookup logic)
# =====================================================================

func _get_player() -> Node:
	# On planet surface
	if GameState.landing_player_ref != null and is_instance_valid(GameState.landing_player_ref):
		return GameState.landing_player_ref
	# In space
	var players: Array[Node] = get_tree().get_nodes_in_group("Player")
	if players.size() > 0 and is_instance_valid(players[0]):
		return players[0]
	return null


func _get_player_storage() -> StorageComponent:
	# On planet surface — landing storage is separate from player node
	if GameState.landing_storage != null and is_instance_valid(GameState.landing_storage):
		return GameState.landing_storage
	# In space — storage is a child of Player
	var player: Node = _get_player()
	if player:
		return player.get_node_or_null("StorageComponent") as StorageComponent
	return null


func _add_money(amount: int) -> void:
	var player: Node = _get_player()
	if player and "money" in player:
		player.money += amount
		return
	# Fallback: store in player snapshot so it survives scene transitions
	if not GameState.player_snapshot.is_empty():
		var current_money: int = int(GameState.player_snapshot.get("money", 0))
		GameState.player_snapshot["money"] = current_money + amount
		return
	push_error("QuestManager: Could not find player to add %d money." % amount)


# =====================================================================
#  Reward application
# =====================================================================

func _apply_reward(reward: Dictionary) -> void:
	var rtype: String = reward.get("type", "")
	var amount: int = int(reward.get("amount", 0))
	var target: String = reward.get("target", "")

	match rtype:
		"MONEY":
			_add_money(amount)
			NotificationManager.show_notification(
				&"reward",
				tr("QUEST_REWARD_MONEY"),
				"+%d c" % amount,
			)
		"XP":
			push_warning("QuestManager: Would grant %d XP (not implemented)." % amount)
		"FACTION_REP":
			push_warning("QuestManager: Would grant %d rep with '%s' (not implemented)." % [amount, target])
		"CREW_TRUST":
			if GameState.crew.has(target):
				var member: Dictionary = GameState.crew[target]
				member["loyalty"] = int(member.get("loyalty", 0)) + amount
			else:
				push_warning("QuestManager: Crew member '%s' not found for trust reward." % target)
		"ITEM":
			var item_res: Resource = load(target)
			if item_res != null and item_res is ItemData:
				var storage: StorageComponent = _get_player_storage()
				if storage != null:
					storage.add_item(item_res as ItemData, amount)
			else:
				push_error("QuestManager: Invalid item path '%s' for reward." % target)
		"UNLOCK":
			push_warning("QuestManager: Would unlock '%s' (not implemented)." % target)
		_:
			push_warning("QuestManager: Unknown reward type '%s'." % rtype)


# =====================================================================
#  UI API
# =====================================================================

func get_active_quests_for_ui() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest_id: String in _active_quests:
		var def: Dictionary = _definitions.get(quest_id, {})
		if def.is_empty():
			continue
		var runtime: Dictionary = _active_quests[quest_id]
		result.append(_build_quest_ui_dict(def, runtime))
	return result


func _build_quest_ui_dict(def: Dictionary, runtime: Dictionary) -> Dictionary:
	var quest_id: String = def["id"]
	var step_defs: Array = def.get("steps", [])
	var runtime_steps: Dictionary = runtime.get("steps", {})
	var runtime_hidden: Dictionary = runtime.get("hidden", {})

	var steps_ui: Array[Dictionary] = []
	for s: Dictionary in step_defs:
		var sid: String = s["id"]
		var step_status: String = runtime_steps.get(sid, "LOCKED")
		var is_hidden: bool = runtime_hidden.get(sid, s.get("hidden", false))

		var hint_key: String = s.get("hint_key", "")
		var hint_text: String = ""
		if hint_key != "":
			var translated_hint: String = tr(hint_key)
			hint_text = translated_hint if translated_hint != hint_key else ""

		steps_ui.append({
			"id": sid,
			"name": tr(s.get("name_key", sid)),
			"status": step_status,
			"hidden": is_hidden,
			"hint": hint_text,
		})

	var rewards_ui: Array[Dictionary] = _build_rewards_for_ui(def.get("rewards", {}))

	return {
		"id": quest_id,
		"title": tr(def.get("title_key", quest_id)),
		"type": def.get("type", "SIDE"),
		"status": runtime.get("status", "ACTIVE"),
		"description": tr(def.get("description_key", "")),
		"steps": steps_ui,
		"rewards": rewards_ui,
	}


func _build_rewards_for_ui(rewards_data: Variant) -> Array[Dictionary]:
	if rewards_data is Array:
		return _typed_reward_array(rewards_data)

	if rewards_data is Dictionary:
		var seen: Dictionary = {}
		var order: Array[String] = []
		for key: String in rewards_data:
			for reward: Dictionary in rewards_data[key]:
				var dedup_key: String = "%s|%s" % [reward.get("type", ""), reward.get("target", "")]
				if not seen.has(dedup_key):
					seen[dedup_key] = { "reward": reward.duplicate(), "amounts": [] }
					order.append(dedup_key)
				var amount: int = int(reward.get("amount", 0))
				if amount not in seen[dedup_key]["amounts"]:
					seen[dedup_key]["amounts"].append(amount)

		var merged: Array[Dictionary] = []
		for dedup_key: String in order:
			var entry: Dictionary = seen[dedup_key]
			var reward: Dictionary = entry["reward"]
			var amounts: Array = entry["amounts"]
			if amounts.size() > 1:
				amounts.sort()
				reward["amount"] = amounts[0]
				reward["amount_max"] = amounts[-1]
			merged.append(reward)
		return merged

	return []


func _typed_reward_array(source: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in source:
		out.append(entry)
	return out


# =====================================================================
#  Internal helpers
# =====================================================================

func _get_step_name_translated(def: Dictionary, step_id: String) -> String:
	for s: Dictionary in def.get("steps", []):
		if s["id"] == step_id:
			var key: String = s.get("name_key", step_id)
			var translated: String = tr(key)
			return translated if translated != key else step_id
	return step_id


# =====================================================================
#  Serialization  (save / load)
# =====================================================================

func serialize() -> Dictionary:
	# Strip transient keys (_dialogue_triggered) before saving
	var clean_active: Dictionary = {}
	for quest_id: String in _active_quests:
		var runtime: Dictionary = _active_quests[quest_id].duplicate(true)
		runtime.erase("_dialogue_triggered")
		clean_active[quest_id] = runtime
	return {
		"active_quests": clean_active,
		"completed_quests": _completed_quests.duplicate(true),
		"abandoned_quests": _abandoned_quests.duplicate(true),
	}


func deserialize(data: Dictionary) -> void:
	_active_quests = data.get("active_quests", {}).duplicate(true)
	_completed_quests = data.get("completed_quests", {}).duplicate(true)
	_abandoned_quests = data.get("abandoned_quests", {}).duplicate(true)


func reset() -> void:
	_active_quests.clear()
	_completed_quests.clear()
	_abandoned_quests.clear()

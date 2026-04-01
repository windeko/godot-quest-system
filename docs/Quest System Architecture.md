# Wrong Universe — Quest System Architecture

## Overview

A resource-based, event-driven quest system for Godot 4 that supports main and side quests, branching step graphs with hidden paths, quest chaining, dialogue integration, ATLAS hints, crew trust mechanics, and full save/load persistence.

The system is **organic** — there is no visible quest log. The player discovers objectives through dialogue, crew interactions, environmental cues, and ATLAS hints. Internally, the system tracks everything.

---

## Core Design Principles

1. **Resource-driven** — Quests and steps are Godot `Resource` files (`.tres`), editable in the inspector
2. **Event-driven** — State changes propagate via signals, no polling
3. **Loosely coupled** — QuestManager communicates with DialogueManager, FactionManager, CrewManager, etc. through signals only
4. **Branching** — Steps form a directed graph, not a linear list. Hidden branches enable alternative endings
5. **Chainable** — Quests can trigger other quests on completion/failure, creating quest lines

---

## Resource Definitions

### QuestResource

```gdscript
class_name QuestResource
extends Resource

enum QuestType { MAIN, SIDE }
enum QuestStatus { INACTIVE, ACTIVE, COMPLETED, FAILED, CANCELLED }

@export var id: StringName
@export var title: String
@export var description: String
@export var quest_type: QuestType = QuestType.SIDE

# Step graph — first element is the entry point
@export var steps: Array[QuestStepResource] = []

# Rewards granted when the quest completes (on top of per-step rewards)
@export var completion_rewards: Array[RewardResource] = []

# Conditions that cause the entire quest to fail immediately
@export var fail_conditions: Array[ConditionResource] = []

# Quest chaining — start these quests when this one completes
@export var next_quests: Array[QuestChainEntry] = []

# Quest chaining — start these quests when this one fails
@export var next_quests_on_fail: Array[QuestChainEntry] = []
```

### QuestStepResource

Steps form a **directed graph**. Each step can lead to multiple next steps. The path the player takes determines the quest outcome.

```gdscript
class_name QuestStepResource
extends Resource

enum StepStatus { LOCKED, ACTIVE, COMPLETED, FAILED, SKIPPED }

@export var id: StringName
@export var description: String

# Which steps come after this one (by id). If multiple, first whose
# conditions are met wins — or multiple can activate simultaneously
@export var next_step_ids: Array[StringName] = []

# Conditions required to COMPLETE this step
@export var completion_conditions: Array[ConditionResource] = []

# Conditions that FAIL this step specifically
@export var fail_conditions: Array[ConditionResource] = []

# Rewards granted when this step completes
@export var rewards: Array[RewardResource] = []

# ATLAS hint — shown when player presses "?" and this step is active
# Nullable: if empty, ATLAS has nothing to say about this step
@export var hint: String = ""

# Hidden steps are invisible to any UI/hint system until they activate.
# Used for alternative endings and secret branches.
@export var is_hidden: bool = false

# If set, triggers show_dialogue when this step becomes ACTIVE
@export var dialogue_on_activate: String = ""  # dialogue_path

# If set, triggers show_dialogue when this step COMPLETES
@export var dialogue_on_complete: String = ""  # dialogue_path
```

### Step Graph Structure

A quest's steps form a directed acyclic graph (DAG):

```
Example: "Negotiate Peace with Solari Enclave"

[investigate_signal]          ← entry step (steps[0])
       |
       ├──→ [contact_solari]           (visible)
       |         |
       |         ├──→ [diplomatic_route]    (visible)  → quest completes (peaceful)
       |         |
       |         └──→ [betray_to_aegis]     (HIDDEN)   → quest completes (betrayal)
       |
       └──→ [crew_secret]             (HIDDEN, requires Zin'tara trust ≥ 8)
                  |
                  └──→ [ancient_truth]      (HIDDEN)   → quest completes (revelation)
```

When a step completes, QuestManager evaluates `next_step_ids`:
- For each next step, check if its activation conditions are met
- Visible steps activate if reachable
- Hidden steps activate ONLY when their conditions are met organically
- If no next steps remain and the current step completed → quest completes
- Multiple branches can be active simultaneously

### ConditionResource

```gdscript
class_name ConditionResource
extends Resource

enum ConditionType {
    ITEM_HELD,            # Player has item in inventory
    DIALOGUE_COMPLETED,   # A specific dialogue has been finished
    AREA_VISITED,         # Player has entered a specific area/location
    QUEST_COMPLETED,      # Another quest is done
    QUEST_STEP_COMPLETED, # A specific step of a specific quest is done
    FACTION_REP,          # Faction reputation threshold
    CREW_TRUST,           # Crew member trust threshold
    FLAG_SET,             # Global game flag (for misc state)
    QUEST_ACTIVE,         # A specific quest is currently active
    CUSTOM,               # For unique conditions — calls a custom method
}

enum Operator { EQ, GT, LT, GTE, LTE, NEQ }

@export var type: ConditionType
@export var target: String          # item_id, dialogue_id, area_id, faction_id, crew_member_id, flag_name
@export var value: String = ""      # compared value (parsed as needed)
@export var operator: Operator = Operator.GTE

# For CUSTOM type: method name on a registered condition evaluator
@export var custom_method: String = ""
```

### RewardResource

```gdscript
class_name RewardResource
extends Resource

enum RewardType {
    XP,
    MONEY,
    FACTION_REP,
    ITEM,
    CREW_TRUST,
    UNLOCK,         # Ship upgrades, areas, abilities
}

@export var type: RewardType
@export var target: String = ""     # faction_id, item_id, crew_member_id, unlock_id
@export var amount: int = 0         # Quantity/points. Negative values work (lose rep, etc.)
```

### QuestChainEntry

```gdscript
class_name QuestChainEntry
extends Resource

@export var quest_id: StringName

# If set: only chain if this condition is met at completion time.
# This enables branching quest lines — complete quest with hidden step
# → chains to quest A; complete normally → chains to quest B
@export var condition: ConditionResource = null
```

---

## QuestManager (Autoload Singleton)

```gdscript
class_name QuestManager
extends Node

# ──── Signals ────

signal quest_started(quest_id: StringName)
signal quest_completed(quest_id: StringName)
signal quest_failed(quest_id: StringName)
signal quest_cancelled(quest_id: StringName)
signal quest_step_activated(quest_id: StringName, step_id: StringName)
signal quest_step_completed(quest_id: StringName, step_id: StringName)
signal quest_step_failed(quest_id: StringName, step_id: StringName)
signal rewards_granted(rewards: Array[RewardResource])
signal hint_available(quest_id: StringName, step_id: StringName, hint_text: String)

# ──── State ────

# All quest resources, keyed by id (loaded at startup)
var quest_registry: Dictionary = {}  # {StringName: QuestResource}

# Runtime state for active quests
var active_quests: Dictionary = {}   # {StringName: QuestRuntimeData}

# Completed/failed quest ids (for condition checks and save data)
var completed_quests: Array[StringName] = []
var failed_quests: Array[StringName] = []

# ──── Core API ────

func start_quest(quest_id: StringName) -> void
    # Creates QuestRuntimeData, activates first step, emits quest_started
    # If step has dialogue_on_activate, emits show_dialogue

func cancel_quest(quest_id: StringName) -> void
    # Only works if quest_type == SIDE. Emits quest_cancelled.
    # Main quests: prints warning, does nothing.

func get_current_hints() -> Array[Dictionary]
    # Returns [{quest_id, step_id, hint_text}] for all active steps
    # with non-empty hints. Sorted: MAIN quests first, then SIDE.
    # Skips hidden steps (ATLAS shouldn't reveal secrets).

func get_quest_status(quest_id: StringName) -> QuestResource.QuestStatus

func get_active_step_ids(quest_id: StringName) -> Array[StringName]

# ──── Event Interface (called by other systems) ────

func notify_event(event_type: StringName, event_data: Dictionary) -> void
    # Universal event handler. Other systems call this when state changes:
    #   QuestManager.notify_event("dialogue_completed", {"id": "solari_negotiation"})
    #   QuestManager.notify_event("area_visited", {"id": "deep_nebula"})
    #   QuestManager.notify_event("item_acquired", {"id": "ancient_relic"})
    #   QuestManager.notify_event("flag_set", {"flag": "betrayed_solari"})
    #
    # On each event:
    #   1. Check all active steps' completion_conditions
    #   2. Check all active steps' fail_conditions
    #   3. Check all quests' global fail_conditions
    #   4. If a step completes → grant rewards, activate next steps, check quest completion
    #   5. If quest completes → grant completion rewards, process chain entries

# ──── Save / Load ────

func save_data() -> Dictionary
    # Returns serialized state: active quests, step statuses, completed/failed lists

func load_data(data: Dictionary) -> void
    # Restores full quest state from save data
```

### QuestRuntimeData (inner class, not a Resource)

```gdscript
class QuestRuntimeData:
    var quest_resource: QuestResource
    var step_statuses: Dictionary = {}   # {step_id: StepStatus}
    var started_at: float                # game time
    var completed_hidden_steps: Array[StringName] = []  # track which hidden paths were taken
```

---

## Signal Flow

### Starting a quest from dialogue

```
DialogueManager                    QuestManager                     World
     |                                  |                              |
     |  (player makes a choice)         |                              |
     |──  start_quest("investigate")  ──→                              |
     |                                  |── activates step[0]          |
     |                                  |── quest_started ────────────→|
     |                                  |── quest_step_activated ─────→|
     |                                  |                              |
     |     ←── show_dialogue() ─────────| (if step has dialogue_on_activate)
     |                                  |                              |
```

### Completing a step via event

```
AreaManager                     QuestManager                    RewardManager
     |                               |                               |
     | notify_event("area_visited",  |                               |
     |   {id: "deep_nebula"})        |                               |
     |──────────────────────────────→|                               |
     |                               |── checks active steps         |
     |                               |── step "visit_nebula" done    |
     |                               |── rewards_granted ───────────→|
     |                               |── activate next steps         |
     |                               |── quest_step_completed ──→ (any listener)
     |                               |                               |
```

### Quest chaining

```
QuestManager (quest A completes)
     |
     |── evaluate next_quests chain entries
     |── for each QuestChainEntry:
     |      if condition is null OR condition is met:
     |          start_quest(chain_entry.quest_id)
     |
     |── Example:
     |   Quest "Investigate Signal" completes
     |     → chain entry 1: quest_id="contact_solari", condition=null           ← always starts
     |     → chain entry 2: quest_id="zintara_past", condition=crew_trust≥5     ← only if trusted
```

### Dialogue integration (bidirectional)

```
DialogueManager → QuestManager:
    - start_quest(quest_id)           # dialogue choice triggers a quest
    - notify_event("dialogue_completed", {id: "..."})  # quest step listens for this

QuestManager → DialogueManager (via EventBus):
    - show_dialogue(path, title)      # step activation/completion triggers dialogue
```

---

## ATLAS Hint System

```
Player presses "?"
       |
       ↓
UI calls QuestManager.get_current_hints()
       |
       ↓
QuestManager iterates active quests & their active steps:
  - Skip hidden steps (is_hidden == true) ← ATLAS doesn't spoil secrets
  - Skip steps with empty hint
  - Collect {quest_id, step_id, hint_text}
  - Sort: MAIN quests first, then SIDE
       |
       ↓
UI shows ATLAS dialogue bubble with the top hint
  (or cycles through them if multiple)
```

---

## Hidden Steps & Branching Logic

Hidden steps are the key to alternative endings. They work like this:

1. **Definition**: A step with `is_hidden = true` exists in the step graph but is invisible
2. **Activation**: When a parent step completes and next steps are evaluated, hidden steps activate ONLY if their completion conditions can potentially be met (or if they have no special activation gate)
3. **Invisibility**: ATLAS hints skip hidden steps. Any UI that might show quest progress skips them.
4. **Impact**: Hidden steps can have different `next_step_ids`, leading to entirely different quest outcomes
5. **Tracking**: `QuestRuntimeData.completed_hidden_steps` records which hidden paths were taken — this feeds into quest chain conditions

### Example: Quest with visible and hidden branches

```
Quest: "The Solari Question"
Type: MAIN

Steps:
  ┌─ "investigate" (visible, entry)
  │    hint: "ATLAS: Sensor data suggests an anomaly near the Solari border."
  │    conditions: [area_visited: solari_border]
  │    next: [negotiate, spy_route]
  │
  ├─ "negotiate" (visible)
  │    hint: "ATLAS: The Solari ambassador awaits at Station Vega."
  │    conditions: [dialogue_completed: solari_ambassador_1]
  │    next: [peace_deal, expose_corruption]
  │
  ├─ "spy_route" (HIDDEN, requires: flag_set: "discovered_solari_spy_network")
  │    hint: "" (no hint — it's hidden)
  │    conditions: [dialogue_completed: spy_master_deal]
  │    next: [double_agent_ending]
  │
  ├─ "peace_deal" (visible)
  │    conditions: [faction_rep: solari ≥ 5]
  │    rewards: [faction_rep: solari +3, crew_trust: zintara +2]
  │    next: [] ← quest completes (peaceful ending)
  │
  ├─ "expose_corruption" (HIDDEN, requires: crew_trust: terra ≥ 7)
  │    conditions: [item_held: solari_evidence]
  │    rewards: [faction_rep: solari -5, faction_rep: aegis +3, crew_trust: terra +4]
  │    next: [] ← quest completes (corruption ending)
  │
  └─ "double_agent_ending" (HIDDEN)
       conditions: [dialogue_completed: double_agent_final]
       rewards: [money: 5000, crew_trust: sh77 -3]
       next: [] ← quest completes (spy ending)

Chain entries on completion:
  - {quest_id: "solari_aftermath", condition: null}  ← always
  - {quest_id: "terras_crusade", condition: step_completed("expose_corruption")}  ← only corruption path
  - {quest_id: "spy_network_rises", condition: step_completed("double_agent_ending")}  ← only spy path
```

---

## Save / Load Format

```gdscript
func save_data() -> Dictionary:
    return {
        "active_quests": {
            "quest_id": {
                "step_statuses": {"step_id": "ACTIVE", ...},
                "started_at": 1234.5,
                "completed_hidden_steps": ["step_id", ...]
            }, ...
        },
        "completed_quests": ["quest_id", ...],
        "failed_quests": ["quest_id", ...],
    }
```

---

## File Structure (Godot project)

```
res://
├── systems/
│   └── quests/
│       ├── quest_manager.gd          # Autoload singleton
│       ├── quest_runtime_data.gd     # Runtime tracking class
│       └── resources/
│           ├── quest_resource.gd
│           ├── quest_step_resource.gd
│           ├── condition_resource.gd
│           ├── reward_resource.gd
│           └── quest_chain_entry.gd
│
├── data/
│   └── quests/
│       ├── main/
│       │   ├── solari_question.tres
│       │   ├── aegis_conflict.tres
│       │   └── ...
│       └── side/
│           ├── reys_memory.tres
│           ├── sh77_upgrade.tres
│           └── ...
```

---

## Integration Checklist

| System | How it connects to QuestManager |
|---|---|
| **DialogueManager** | Calls `start_quest()` and `notify_event("dialogue_completed")`. Receives `show_dialogue` from quest steps. |
| **FactionManager** | Listens to `rewards_granted` to update faction rep. Provides rep values for condition checks. |
| **CrewManager** | Listens to `rewards_granted` to update crew trust. Provides trust values for condition checks. |
| **InventoryManager** | Calls `notify_event("item_acquired/removed")`. Provides item checks for conditions. |
| **AreaManager** | Calls `notify_event("area_visited")`. |
| **SaveManager** | Calls `save_data()` / `load_data()` as part of game save. |
| **ATLAS UI** | Calls `get_current_hints()` when player presses "?". |
| **EventBus** | Optional global signal bus that QuestManager can use to emit `show_dialogue` without direct coupling. |

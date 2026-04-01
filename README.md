# Data-Driven Quest System for Godot 4.6

A complete, production-tested quest system for Godot 4.6 (GDScript). Quests are defined entirely in JSON -- no hardcoded quest logic in game code. Supports linear and branching quests, automatic step progression, multiple trigger types, save/load, localization, and a full quest panel UI.

Extracted from [Wrong Universe](https://store.steampowered.com/app/3635800/Wrong_Universe/), a 2D space exploration game.

## Features

- **JSON-driven quests** -- define quests as data, not code
- **Step progression** -- linear steps with auto-advance, hidden steps, manual reveal
- **5 trigger types** -- system enter, planet land, cargo check, dialogue trigger, manual (from dialogue scripts)
- **Branching rewards** -- different reward sets based on player choices
- **Prerequisites** -- quest chains via `requires` field
- **Quest flags** -- arbitrary key-value store per quest for dialogue branching
- **Save/load** -- full serialization of quest state
- **Localization** -- all player-visible strings use translation keys
- **Quest Panel UI** -- list view, detail view, step progress, reward tags, abandon button
- **Notifications** -- quest accepted/step completed/quest completed toasts

## File Structure

```
scripts/
  quest-manager.gd          # Core autoload -- definitions, state, triggers, rewards

scenes/quest-panel/
  quest-panel.gd + .tscn    # Full quest panel UI (CanvasLayer)
  quest-list-item.gd + .tscn  # Quest entry in the list
  quest-step-item.gd + .tscn  # Step row in the detail view

data/quests/
  _index.json               # Array of quest IDs to load
  _quest_template.json      # Empty template -- copy to create new quests
  find_astro.json            # Complete example quest (6 steps, branching ending)

data/dialogue/
  default.dialogue           # Example dialogue integration (Dialogue Manager format)
  default.csv                # Localization for dialogue

assets/icons/               # Quest UI icons (24px + 48px variants)
docs/                       # Design documents and detailed explanations
```

## How It Works

### Architecture

```
JSON definitions (read-only)
        |
        v
  QuestManager (autoload singleton)
   |         |           |
   v         v           v
Triggers   State      UI API
(auto)   (runtime)  (read-only)
   |         |           |
   v         v           v
universe.gd  save/load   Quest Panel
planet.gd
dialogue
```

**Definitions** are loaded once from JSON at startup. **Runtime state** tracks which quests are active, which steps are completed, and quest flags. **Triggers** automatically advance steps when conditions are met. **UI** reads merged definition+state data.

### Quest Lifecycle

1. Player talks to NPC on a planet
2. Dialogue script checks `QuestManager.has_quests_for_planet(planet, system)`
3. If available, NPC offers the quest
4. Player accepts -> `QuestManager.accept_quest("quest_id")`
5. First step becomes `ACTIVE`, rest are `LOCKED`
6. Triggers fire as the player explores (enter system, land on planet, collect items)
7. Each completed step auto-activates the next
8. Final step leads to dialogue with moral choice / reward selection
9. `QuestManager.complete_quest("quest_id", "reward_key")` applies rewards

### Runtime State

```gdscript
_active_quests["find_astro"] = {
    "status": "ACTIVE",
    "steps": {
        "go_to_echo":    "COMPLETED",
        "find_capsule":  "ACTIVE",    # <-- current objective
        "give_water":    "LOCKED",
        "return_to_prime": "LOCKED",
    },
    "hidden": { "gather_fake_evidence": true },
    "flags": { "water_given": true },
}
```

---

## Step-by-Step Implementation Guide

### Step 1: Create the QuestManager autoload

Create `scripts/quest-manager.gd` (see the included file). Register it as an autoload in Project Settings > Autoload.

The manager has three dictionaries:
- `_definitions` -- quest JSON data, loaded once, never mutated
- `_active_quests` -- runtime state for in-progress quests
- `_completed_quests` / `_abandoned_quests` -- finished quests

Key design decision: definitions and state are separate. Definitions are the "recipe book", state is what's "currently cooking".

### Step 2: Define the JSON quest format

Create `data/quests/` directory and `_index.json`:

```json
["find_astro"]
```

Why an index file? Godot's exported PCK archives don't support directory scanning (`DirAccess` fails). The index lists which quest files to load.

Create your first quest JSON (copy `_quest_template.json`):

```json
{
    "id": "find_astro",
    "title_key": "QUEST_FIND_ASTRO_TITLE",
    "type": "SIDE",
    "description_key": "QUEST_FIND_ASTRO_DESC",
    "planet": "Prime",
    "system": "Haven Mark",
    "requires": [],
    "steps": [
        { "id": "go_to_echo", "name_key": "QUEST_STEP_GO", "hidden": false, "hint_key": "" },
        { "id": "find_capsule", "name_key": "QUEST_STEP_FIND", "hidden": false, "hint_key": "" }
    ],
    "triggers": { ... },
    "rewards": { ... },
    "abandon_penalty": []
}
```

Fields explained:
- `id` -- must match filename (without `.json`)
- `title_key`, `description_key`, `name_key` -- translation keys (use `tr()` in GDScript)
- `type` -- `"MAIN"` or `"SIDE"` (affects UI badge color and whether abandon is available)
- `planet` + `system` -- where the quest is offered (used by `has_quests_for_planet()`)
- `requires` -- array of quest IDs that must be completed first
- `steps` -- ordered array; first step starts `ACTIVE`, rest start `LOCKED`
- `hidden` -- if `true`, step is invisible in UI until `reveal_step()` is called

### Step 3: Implement quest loading and validation

In `_ready()`, QuestManager:

1. Opens `_index.json`, parses the array
2. For each ID, loads `data/quests/{id}.json`
3. Validates required fields: `id`, `type`, `steps`, `rewards`
4. Validates that each step has an `id`
5. Stores in `_definitions[id]`

Invalid quests are rejected with `push_error()` -- they don't crash the game.

### Step 4: Add the Query API

These methods are called from dialogue scripts and game logic:

```gdscript
# Does this planet have available (not yet accepted/completed) quests?
func has_quests_for_planet(planet: String, system: String) -> bool

# Can this quest be accepted? (not active, not completed, prerequisites met)
func is_quest_available(quest_id: String) -> bool

# Is this quest currently in progress?
func is_quest_active(quest_id: String) -> bool

# What's the status of a specific step? Returns "ACTIVE"/"LOCKED"/"COMPLETED"/""
func get_step_status(quest_id: String, step_id: String) -> String
```

### Step 5: Implement the Progression API

```gdscript
# Start a quest -- first step becomes ACTIVE
func accept_quest(quest_id: String) -> void

# Mark a step as COMPLETED, auto-advance to next non-hidden LOCKED step
func complete_step(quest_id: String, step_id: String) -> void

# Make a hidden step visible in the UI
func reveal_step(quest_id: String, step_id: String) -> void

# Force a step to ACTIVE (for non-linear progression)
func activate_step(quest_id: String, step_id: String) -> void

# Set/get arbitrary flags (for dialogue branching)
func set_flag(quest_id: String, flag: String, value: Variant) -> void
func get_flag(quest_id: String, flag: String) -> Variant

# Finish the quest, apply rewards by key
func complete_quest(quest_id: String, reward_key: String = "") -> void

# Player gives up
func abandon_quest(quest_id: String) -> void
```

The auto-advance in `complete_step()` is the key mechanism:
1. Mark current step `COMPLETED`
2. Walk steps in definition order
3. Find first `LOCKED` step that is not `hidden`
4. Set it to `ACTIVE`

Hidden steps are skipped -- they must be explicitly revealed and activated from dialogue scripts.

### Step 6: Add data-driven triggers

Define triggers in JSON:

```json
"triggers": {
    "on_system_enter": [
        { "system": "Echo Refuge", "completes_step": "go_to_echo" }
    ],
    "on_planet_land": [
        { "planet": "Prime", "system": "Haven Mark", "completes_step": "return_to_prime" }
    ],
    "cargo_checks": [
        {
            "completes_step": "gather_evidence",
            "items": [
                { "path": "res://data/items/circuit_boards.tres", "count": 2 }
            ]
        }
    ],
    "dialogue_triggers": [
        {
            "step": "give_water",
            "requires_crew": "astro",
            "requires_items": [
                { "path": "res://data/items/frozen_water_crystals.tres", "count": 5 }
            ],
            "dialogue": "res://data/dialogue/astro_rescue_water.dialogue"
        }
    ]
}
```

Wire the trigger checks into your game:

```gdscript
# In your universe/world scene -- call when player enters a new system:
QuestManager.on_system_entered(system_name)

# In your planet scene -- call when player lands:
QuestManager.on_planet_landed(planet_name, system_name)

# On a timer (every ~1 second) -- checks cargo and dialogue conditions:
QuestManager.check_cargo_triggers()
```

The game scenes don't need to know quest IDs -- they just call these three methods and QuestManager handles the rest.

### Step 7: Implement branching rewards

```json
"rewards": {
    "give_astro": [
        { "type": "MONEY", "amount": 10000 },
        { "type": "FACTION_REP", "target": "Lizards", "amount": 5 }
    ],
    "trick": [
        { "type": "MONEY", "amount": 3000 },
        { "type": "FACTION_REP", "target": "Lizards", "amount": 5 }
    ]
}
```

The dialogue script decides which reward key to use:

```
# Player chose to be honest
do QuestManager.complete_quest("find_astro", "give_astro")

# Player chose to deceive
do QuestManager.complete_quest("find_astro", "trick")
```

The UI automatically deduplicates rewards across branches and shows ranges (e.g., "3,000-10,000 c").

Supported reward types: `MONEY`, `XP`, `FACTION_REP`, `CREW_TRUST`, `ITEM`, `UNLOCK`.

### Step 8: Add save/load support

QuestManager exposes two methods:

```gdscript
func serialize() -> Dictionary:
    return {
        "active_quests": _active_quests,
        "completed_quests": _completed_quests,
        "abandoned_quests": _abandoned_quests,
    }

func deserialize(data: Dictionary) -> void:
    _active_quests = data.get("active_quests", {})
    _completed_quests = data.get("completed_quests", {})
    _abandoned_quests = data.get("abandoned_quests", {})
```

Call these from your game's save/load system:

```gdscript
# Saving
save_data["quests"] = QuestManager.serialize()

# Loading
QuestManager.deserialize(save_data.get("quests", {}))

# New game
QuestManager.reset()
```

Only runtime state is saved -- definitions are reloaded from JSON every time.

### Step 9: Build the Quest Panel UI

The quest panel is a `CanvasLayer` with two columns:
- **Left:** scrollable list of active quests (title, type badge, progress bar)
- **Right:** detail view for selected quest (description, steps, rewards, abandon button)

Key UI patterns:
- `QuestManager.get_active_quests_for_ui()` returns merged definition+state data ready for display
- Steps with `hidden: true` are filtered out
- Locked steps show "..." instead of the real name
- Active steps show a glowing dot, completed steps show a checkmark
- MAIN quests get gold badges, SIDE quests get cyan
- Abandon button only shown for SIDE quests

### Step 10: Wire dialogue integration

This system works well with [Dialogue Manager](https://github.com/nathanhoad/godot_dialogue_manager) but the pattern applies to any dialogue system.

In dialogue scripts, call QuestManager methods directly:

```
# Check if quests are available
if GameState.has_planet_quests()

# Accept a quest
do QuestManager.accept_quest("find_astro")

# Check step status for branching
if QuestManager.get_step_status("find_astro", "deliver_report") == "ACTIVE"

# Complete with chosen reward
do QuestManager.complete_quest("find_astro", "give_astro")

# Set flags for later dialogue branching
do QuestManager.set_flag("find_astro", "water_given", true)

# Read flags
if QuestManager.get_flag("find_astro", "water_given")
```

---

## Adapting to Your Project

This quest system has a few external dependencies you'll need to replace:

| Dependency | Where used | What to replace with |
|---|---|---|
| `NotificationManager` | Toast notifications | Your notification system, or remove the calls |
| `GameState` | Crew checks, save/load, player storage | Your game state singleton |
| `StorageComponent` | Cargo/inventory checks | Your inventory system |
| `Economy` | (not in quest-manager.gd) | N/A |

The core quest logic (`accept_quest`, `complete_step`, `complete_quest`, triggers, serialization) has no external dependencies beyond Godot's built-in APIs.

## License

MIT -- use it however you want.

# Quest Manager + Quest "Find Astro" — Design

> **Date:** 2026-03-27
> **Scope:** Full quest backend (QuestManager autoload) + first quest "Find Astro" with moral choice

## Part 1: QuestManager Autoload

**File:** `scripts/quest-manager.gd` — singleton, stores quest definitions and runtime state.

### Quest Definition Format

Compatible with existing quest panel UI (SAMPLE_QUESTS structure):

```gdscript
{
  "id": "find_astro",
  "title": "QUEST_FIND_ASTRO_TITLE",
  "type": "SIDE",
  "planet": "Prime",
  "system": "Haven Mark",
  "description": "QUEST_FIND_ASTRO_DESC",
  "steps": [
    { "id": "go_to_echo", "name": "QUEST_FIND_ASTRO_STEP_1", "hidden": false, "hint": "..." },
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
  "abandon_penalty": {
    "type": "FACTION_REP", "target": "Lizards", "amount": -10,
  },
}
```

### Runtime State

Dictionary `active_quests: Dictionary` (quest_id -> state):

```gdscript
{
  "find_astro": {
    "status": "ACTIVE",  # ACTIVE | COMPLETED | ABANDONED
    "current_step": "go_to_echo",
    "step_statuses": {
      "go_to_echo": "ACTIVE",
      "find_capsule": "LOCKED",
      "give_water": "LOCKED",
      "gather_fake_evidence": "LOCKED",
      "return_to_prime": "LOCKED",
      "deliver_report": "LOCKED",
    },
    "flags": {
      "water_given": false,
      "chose_trick": false,
    },
  }
}
```

Also: `completed_quests: Array[String]` — IDs of finished quests.

### API (callable from .dialogue files)

```gdscript
# Query
func has_quests_for_planet(planet: String, system: String) -> bool
func is_quest_active(quest_id: String) -> bool
func is_quest_completed(quest_id: String) -> bool
func get_step_status(quest_id: String, step_id: String) -> String

# Progression
func accept_quest(quest_id: String) -> void
func complete_step(quest_id: String, step_id: String) -> void
func reveal_step(quest_id: String, step_id: String) -> void  # unhide hidden steps
func complete_quest(quest_id: String, reward_key: String) -> void
func abandon_quest(quest_id: String) -> void  # TODO: apply abandon_penalty via reputation system

# Cargo checks (delegates to player's StorageComponent)
func has_item_in_cargo(item_path: String, count: int) -> bool
func remove_from_cargo(item_path: String, count: int) -> void

# For UI
func get_active_quests_for_ui() -> Array[Dictionary]  # replaces SAMPLE_QUESTS
```

### Save/Load

`active_quests`, `completed_quests` serialized via GameState save system.

### Abandon Penalty

When player abandons "Find Astro": -10 reputation with Lizards faction.
**TODO:** Connect to reputation system once implemented. For now, store penalty in quest definition and log a warning.

### Quest Panel Integration

`quest-panel.gd` switches from `SAMPLE_QUESTS` to `QuestManager.get_active_quests_for_ui()`.

---

## Part 2: Quest "Find Astro" — Step Flow

### Steps

| # | id | Name | Trigger | Notes |
|---|---|------|---------|-------|
| 1 | `go_to_echo` | Go to Echo Refuge system | Player enters Echo Refuge | Auto-detected in universe.gd |
| 2 | `find_capsule` | Find the signal source | Player collects Astro capsule | Capsule spawns ONLY if this step is ACTIVE |
| 3 | `give_water` | Give Astro 5 Frozen Water Crystals | Dialogue (available when 5 water in cargo) | astro_rescue_water.dialogue |
| 4 | `gather_fake_evidence` | Gather 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore | **Hidden until water given** — Astro asks to trick questgiver | Revealed after step 3 completes |
| 5 | `return_to_prime` | Return to Professor Vrzorakh | Player lands on Prime, Haven Mark | Auto-detected |
| 6 | `deliver_report` | Deliver report to the Professor | Dialogue — moral choice | beginning_astro_rescue.dialogue return branch |

### Moral Choice (step 6)

**Option A — Give Astro to Professor:**
- Reward: 10000 credits, +5 Lizards reputation
- Astro removed from crew (`GameState.crew.erase("astro")`)

**Option B — Trick with fake evidence:**
- Requires: 2 Circuit Boards + 2 Quantum Cells + 5 Metal Ore in cargo
- Items removed from cargo on choice
- Reward: 3000 credits, +5 Lizards reputation
- Astro stays in crew

Step 4 (gather_fake_evidence) is optional guidance — player can ignore it and give Astro away. It appears in quest log after giving water so the player knows what materials are needed.

### Capsule Spawn Logic

Current: capsule auto-spawns in Echo Refuge at stage 1.
New: capsule spawns ONLY when `QuestManager.get_step_status("find_astro", "find_capsule") == "ACTIVE"`.

The existing `_try_spawn_astro_capsule()` in `universe.gd` is modified to check quest state instead of `has_crew_member`.

---

## Part 3: Dialogue Files

### 1. `default.dialogue` (unchanged dialogue_key for all planets)

Keeps the "Do you have any quests for me?" option. When `GameState.has_planet_quests()` returns true, branches based on quest state:
- If quest not yet accepted → triggers quest-giving dialogue
- If quest active and return step → triggers return dialogue
- Otherwise → "Not at the moment"

`GameState.has_planet_quests()` delegates to `QuestManager.has_quests_for_planet()` using `landed_planet.name` and `landed_planet.system` (from `GameState.landed_planet`).

Flow:
```
default.dialogue -> check_quests
  if has_planet_quests() -> quests_available
    quests_available triggers Events.show_dialogue("beginning_astro_rescue.dialogue", ...)
  else -> no_quests
```

### 2. `beginning_astro_rescue.dialogue`

**Entry: `~ start`** — Professor Vrzorakh gives quest:
- "We detected an unknown signal from Echo Refuge..."
- Player accepts → QuestManager.accept_quest("find_astro")

**Entry: `~ return`** — Player returns with Astro:
- Professor asks for the specimen
- Choice A: "Here, take the specimen" (if has_crew_member("astro"))
  → 10000 credits, remove astro, +5 rep
- Choice B: "The artifact was destroyed. Here's what's left" (if has fake evidence items)
  → 3000 credits, keep astro, +5 rep, remove items
- If player doesn't have items for trick → only option A available

### 3. `astro_rescue.dialogue` (existing, unchanged)

First contact with Astro — Coldplay jokes, crew reactions. Already works.

### 4. `astro_rescue_water.dialogue` (new)

Triggered when player has 5 Frozen Water Crystals in cargo and `give_water` step is ACTIVE.
- Astro asks for water
- Player gives 5 water → step completes
- Astro proposes the trick → `gather_fake_evidence` step revealed and set to ACTIVE
- Lists needed items: 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore

**Trigger mechanism:** Checked when player opens cargo or periodically — when conditions met, dialogue auto-triggers or a notification prompts the player.

---

## File Changes Summary

**New files:**
- `scripts/quest-manager.gd` (autoload)
- `data/dialogue/planets/beginning_astro_rescue.dialogue` + `.csv`
- `data/dialogue/astro_rescue_water.dialogue` + `.csv`

**Modified files:**
- `project.godot` — add QuestManager autoload
- `scripts/game-state.gd` — has_planet_quests() delegates to QuestManager; save/load includes quest data
- `scenes/ui/quest-panel/quest-panel.gd` — use QuestManager instead of SAMPLE_QUESTS
- `scenes/universe/universe.gd` — capsule spawn checks quest state; system-enter triggers step completion
- `scenes/space/astro-capsule/astro-capsule.gd` — quest step completion on collect
- `data/dialogue/planets/default.dialogue` + `.csv` — route to quest dialogues
- `data/translations/ui.csv` — quest text translation keys

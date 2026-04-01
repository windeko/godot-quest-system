# Quest System UI Design

> **Scope:** UI-only (3 pieces) with stub/hardcoded data. Quest backend (QuestManager, resources, conditions) deferred to a follow-up session.

## Decisions

- **Approach:** 3 independent CanvasLayers (TopLineBar, NotificationManager, QuestPanel)
- **Top bar:** Separate CanvasLayer (layer 1), 40px strip across full width
- **Notifications:** Autoload CanvasLayer (layer 2), bottom-left, reusable by any system
- **Quest panel:** CanvasLayer (layer 3), centered 780x520 overlay
- **QUESTS button:** Universe = standalone bottom-right; Planet = integrated into planet-menu row
- **Keybind:** `J` for quest log (`ui_quest_log`), added to key-bindings.gd
- **Notification types:** Generic system (info/success/warning/error) + quest-specific types
- **Notification label:** Overridable per call, defaults to type config

## TODO (future)
- Migrate pirate chat messages (`ChatPanel`) to notification system as a `"comms"` type

---

## Part 1: Top-Line Bar

**Scene:** `scenes/ui/top-line-bar/top-line-bar.tscn` (CanvasLayer, layer 1)

**Layout:** 40px tall strip, full width, top-anchored.

```
[● SOLARI SPACE]  [FACTIONS: NEUTRAL]  ───────  [WEIGHT ██░░ 42/200 KG]  [FUEL: 50/50]  [◉ 0]
```

**Node tree:**
```
TopLineBar (CanvasLayer, layer 1)
└── PanelContainer (full width, 40px tall, top-anchored)
    └── HBoxContainer
        ├── TextureRect "StarDot" (glowing_circle.png, 12px, cyan modulate)
        ├── Label "StarName" (system name, cyan, 11px, uppercase)
        ├── Label "Factions" (muted text, 11px, uppercase)
        ├── Control (HSpacer, expand)
        ├── HBoxContainer "WeightInfo"
        │   ├── Label "WEIGHT" (10px, bold, muted)
        │   ├── ProgressBar (80px wide, 8px tall, cyan gradient)
        │   └── Label "42/200 KG" (11px, primary)
        ├── Label "FuelInfo" ("FUEL: 50 / 50", cyan, 11px)
        └── HBoxContainer "CreditsInfo"
            ├── TextureRect (gold coin, 12px circle)
            └── Label "0" (12px, bold, primary)
```

**Style:**
- Background: `rgba(0, 0, 0, 0.5)` via StyleBoxFlat
- Bottom border: `1px rgba(0, 200, 255, 0.25)`
- Cyan dot: `assets/textures/glowing_circle.png` with cyan modulate
- All text: 11px, uppercase, letter-spacing 1px

**Data:** Hardcoded stub values. Later wires to StorageComponent, fuel system, Economy, JsonDb.

**Visibility:** Instanced in both universe and planet-surface scenes.

---

## Part 2: Notification System

**Scene:** `scenes/ui/notifications/notification-manager.tscn` (CanvasLayer, layer 2, **autoload**)

**Behavior:**
- Toasts slide in from left at bottom-left
- Stack upward, max 4 visible
- Auto-dismiss after 5s, click to dismiss
- Tween animation: fade + slide from x=-40 over 0.3s

**Toast scene:** `scenes/ui/notifications/notification-toast.tscn` (320px wide)
```
NotificationToast (PanelContainer)
└── MarginContainer (12px v, 16px h)
    └── VBoxContainer
        ├── HBoxContainer "Header"
        │   ├── TextureRect "Icon" (20x20, tinted)
        │   ├── Label "TypeLabel" (10px, bold, uppercase, type color)
        │   └── Label "TimeLabel" (10px, muted, right-aligned)
        ├── Label "TitleLabel" (13px, bold, primary)
        └── Label "MessageLabel" (12px, secondary)
```

**Toast style:**
- Background: `rgba(8, 16, 32, 0.92)`
- Left border: 3px in type color
- Other borders: 1px in `{color}40`
- Border radius: 2px
- Padding: 12px top/bottom, 16px left/right

**Notification types:**

| Type | Color | Default Label | Icon |
|------|-------|---------------|------|
| `info` | `#00c8ff` | INFO | icon_notif_mission |
| `success` | `#4caf50` | SUCCESS | icon_notif_complete |
| `warning` | `#ff9800` | WARNING | icon_notif_mission |
| `error` | `#f44336` | ERROR | icon_notif_mission |
| `step_completed` | `#4caf50` | OBJECTIVE COMPLETE | icon_notif_complete |
| `reward` | `#ffc107` | REWARD | icon_notif_reward |
| `crew_trust` | `#4caf50` | CREW | icon_notif_crew |
| `atlas_hint` | `#00c8ff` | ATLAS | icon_notif_atlas |

**API:**
```gdscript
func show_notification(type: StringName, title: String, message: String, label: String = "", icon: Texture2D = null, duration: float = 5.0) -> void
```
If `label` is empty, uses default from type config.

**Signal-based:**
```gdscript
signal notification_requested(type: StringName, data: Dictionary)
# data keys: title, message, label (optional), icon (optional), duration (optional)
```

---

## Part 3: Quest Panel (Ship Computer)

**Scene:** `scenes/ui/quest-panel/quest-panel.tscn` (CanvasLayer, layer 3)

**Opening:** QUESTS button (64x64, bottom-right) OR `J` keybind (`ui_quest_log`).
**Closing:** ESC, CLOSE button, or click outside.
**Animation:** Fade-in 0.2s.

**QUESTS button placement:**
- Universe: Part of QuestPanel CanvasLayer, bottom-right
- Planet surface: Added to planet-menu button row (Shop/Ship/Quests/Takeoff)

**Layout:** Centered 780x520 panel.
```
┌──────────────────────────────────────────────────────────┐
│  ATLAS MISSION LOG    SHIP COMPUTER // DECK 2    [CLOSE] │
├──────────────┬───────────────────────────────────────────┤
│ Quest List   │  Quest Detail (scrollable)               │
│ (280px,      │                                          │
│  scrollable) │  [MAIN] ACTIVE                           │
│              │  THE SOLARI QUESTION                      │
│ ┌──────────┐ │  Description text...                     │
│ │[MAIN] 1/3│ │  ──── glow line ────                     │
│ │SOLARI... │ │  ATLAS NOTES                              │
│ │██░░░░░░░ │ │  ✓ Investigate signal (strikethrough)    │
│ └──────────┘ │  ● Contact Solari reps          [?]      │
│ ┌──────────┐ │  · Negotiate at Station Vega             │
│ │[SIDE] 1/3│ │  ──── glow line ────                     │
│ │FRAGMENTS │ │  PROJECTED OUTCOME                        │
│ │██░░░░░░░ │ │  [+500 XP] [+5 Solari Enclave]          │
│ └──────────┘ │                                          │
│              │  [ABANDON MISSION] (SIDE only)            │
└──────────────┴───────────────────────────────────────────┘
```

**Sub-scenes:**

`quest-list-item.tscn`:
- TypeBadge: MAIN=gold bg/border/text, SIDE=cyan bg/border/text (10px, bold, 1.5px tracking)
- Progress: "1/3" muted text
- Title: 13px, bold when selected
- Progress bar: 2px tall, gold gradient (MAIN) or cyan gradient (SIDE)

`quest-step-item.tscn`:
- Status circle (22px): COMPLETED=green bg + ✓, ACTIVE=cyan border + ●, LOCKED=gray border + empty
- Name: COMPLETED=strikethrough+muted, ACTIVE=bold+primary, LOCKED="..."
- [?] hint button: 20px circle, appears if step has hint, fires atlas_hint notification

**Reward tags** (inline badges):

| Type | Color | Icon | Format |
|------|-------|------|--------|
| XP | `#b388ff` | ✦ | +500 XP |
| MONEY | `#ffc107` | ● | +200 c |
| FACTION_REP | `#00e5ff` | ▲ | +5 Solari Enclave |
| CREW_TRUST | `#4caf50` | ♥ | +4 Rey |
| ITEM | `#ff9800` | ■ | item name |
| UNLOCK | `#00c8ff` | ⛿ | unlock name |

**Stub data:** 3 hardcoded quests from QuestUI.jsx (Solari Question, Fragments of Rey, Core Protocol).

---

## Color Palette (from QuestUI.jsx)

```
bg:             #080c18
bgPanel:        rgba(8, 16, 32, 0.92)
bgPanelLight:   rgba(12, 24, 48, 0.85)
border:         rgba(0, 200, 255, 0.25)
borderBright:   rgba(0, 200, 255, 0.5)
accent:         #00c8ff
accentDim:      rgba(0, 200, 255, 0.15)
accentGlow:     rgba(0, 200, 255, 0.3)
button:         #00bfa5
buttonHover:    #00e0c0
textPrimary:    #e8edf5
textSecondary:  #8a9bb5
textMuted:      #4a5a75
gold:           #ffc107
green:          #4caf50
red:            #f44336
orange:         #ff9800
purple:         #b388ff
cyan:           #00e5ff
```

---

## Icons

Copy from `ideas/quest-system/assets/icons/` to `assets/icons/`:
- icon_hint_24/48
- icon_notif_atlas_24/48, icon_notif_complete_24/48, icon_notif_crew_24/48, icon_notif_mission_24/48, icon_notif_reward_24/48
- icon_quest_button_24/48, icon_quest_main_24/48, icon_quest_side_24/48
- icon_reward_faction_24/48, icon_reward_item_24/48, icon_reward_money_24/48, icon_reward_unlock_24/48, icon_reward_xp_24/48
- icon_step_active_24/48, icon_step_completed_24/48, icon_step_locked_24/48

---

## File Structure

```
scenes/ui/
├── top-line-bar/
│   ├── top-line-bar.tscn
│   └── top-line-bar.gd
├── notifications/
│   ├── notification-manager.tscn    (autoload)
│   ├── notification-manager.gd
│   ├── notification-toast.tscn
│   └── notification-toast.gd
└── quest-panel/
    ├── quest-panel.tscn
    ├── quest-panel.gd
    ├── quest-list-item.tscn
    ├── quest-list-item.gd
    ├── quest-step-item.tscn
    ├── quest-step-item.gd
    └── quest-button.tscn             (64x64 QUESTS button)
```

## Input Action

| Action | Default Key | Purpose |
|--------|-------------|---------|
| `ui_quest_log` | J | Toggle quest panel |

Added to `actionNames` in `key-bindings.gd` for remapping.

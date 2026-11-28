# X5 AI Medic

**X5 AI Medic V6.2.1** is a standalone, single-file medical and rescue framework for **Vanilla Arma 3**.

It is designed for squad-based gameplay and supports AI rescuing wounded friendly units, player/AI revive, stabilization, medical item requirements, tactical smoke cover, wounded-unit healing, dragging, downed voice feedback, and revive feedback audio.

## Features

- AI squad / nearby-friendly rescue system
- AI can revive downed players
- Players can revive downed AI
- AI can rescue downed squad members
- Stabilization before revive
- Bleedout timer
- Configurable revive and stabilization times
- Configurable medical item requirements
- First Aid Kit consumption support
- Reusable Medikit support
- Medic-only or non-medic fallback behavior
- AI tactical smoke cover before rescue
- AI healing for wounded players and AI
- Dragging downed AI and players
- Player self-stabilization
- Player suicide option while downed
- Call Medic system with radius and cooldown
- Downed combat cries / urgent voice lines
- Revive feedback audio
- AI recovery fallback to prevent revived units remaining stuck in the downed/unconscious animation
- Debug logging
- Vanilla Arma 3 compatible
- Single SQF file

## Requirements

- Arma 3
- No additional mods required

## Installation

Place the SQF file in your mission folder.

Example:

```
missionFolder/
└── X5_AI_Medic.sqf
```

Then compile it from your mission's `init.sqf`:

```sqf
call compileFinal preprocessFileLineNumbers "X5_AI_Medic.sqf";
```

If you keep the script inside a subfolder, adjust the path accordingly:

```sqf
call compileFinal preprocessFileLineNumbers "X5_AI_Medic\X5_AI_Medic.sqf";
```

## Configuration

The main configuration is at the top of `X5_AI_Medic.sqf`.

### Core

```sqf
X5_ENABLED = true;
X5_DEBUG = true;

X5_SCAN_INTERVAL = 0.5;
X5_AI_RESCUE_TIMEOUT = 60;
X5_AI_REVIVE_DISTANCE = 4;
X5_REVIVE_DISTANCE = 4;

X5_AI_REVIVE_TIME = 10;
X5_PLAYER_REVIVE_TIME = 4;
X5_STABILIZE_TIME = 3;
X5_BLEEDOUT_TIME = 240;
```

### Downed state

```sqf
X5_DOWN_DAMAGE = 0.85;
X5_FATAL_DAMAGE_LIMIT = 0.9;
X5_EJECT_ON_DOWNED = true;
```

### Medical items

```sqf
X5_REQUIRE_MEDICAL_ITEM_FOR_AI = false;
X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER = true;
X5_CONSUME_FIRST_AID_KIT = true;
X5_MEDIKIT_REUSABLE = true;
```

### Revive permissions

```sqf
X5_ALLOW_NONMEDIC_FALLBACK = true;
X5_ALLOW_AI_REVIVE_PLAYERS = true;
X5_ALLOW_PLAYER_REVIVE_AI = true;
X5_ALLOW_SELF_STABILIZE = true;
X5_ALLOW_PLAYER_SUICIDE = true;
```

### Call Medic

```sqf
X5_ALLOW_CALL_MEDIC = true;
X5_CALL_MEDIC_RADIUS = 150;
X5_CALL_MEDIC_COOLDOWN = 15;
```

### Downed voice feedback

```sqf
X5_ENABLE_DOWNED_CRIES = true;
X5_DOWNED_CRY_MIN_DELAY = 3;
X5_DOWNED_CRY_MAX_DELAY = 6;
X5_DOWNED_CRY_DISTANCE = 100;
X5_ENABLE_REVIVE_FEEDBACK_AUDIO = true;
```

The framework uses Arma 3's built-in human voice / pain audio assets. No external sound files are required.

### AI smoke cover

```sqf
X5_AI_SMOKE_COVER = true;
X5_AI_SMOKE_MIN_DIST = 15;
X5_AI_SMOKE_COOLDOWN = 25;
```

AI can deploy an available smoke grenade when approaching a casualty from sufficient distance.

### Wounded AI healing

```sqf
X5_AI_HEAL_WOUNDED = true;
X5_AI_HEAL_PLAYER = true;
X5_AI_HEAL_AI = true;
X5_AI_HEAL_THRESHOLD = 0.70;
X5_AI_HEAL_DISTANCE = 4;
X5_AI_HEAL_TIME = 4;
X5_AI_HEAL_ONLY_MEDICS = false;
```

### Dragging

```sqf
X5_ENABLE_DRAG = true;
X5_ENABLE_PLAYER_REVIVE = true;
X5_ALLOW_DRAG_AI = true;
X5_ALLOW_DRAG_PLAYERS = true;
X5_DRAG_DISTANCE = 3.5;
```

## Medical Flow

The basic flow is:

```
Unit takes critical damage
        ↓
Unit enters DOWNED state
        ↓
Stabilization / rescue
        ↓
AI or player performs revive
        ↓
Revive recovery
        ↓
Unit returns to normal AI control
```

The framework also supports dragging a downed unit to a safer location before treatment.

## AI Revive Recovery

X5 AI Medic includes an additional recovery layer for an Arma 3 edge case where an AI unit can technically be revived but remain stuck in a downed/unconscious animation state.

After revive, the framework:

- Clears the downed state
- Clears revive / drag variables
- Re-enables AI movement and animation systems
- Restores normal unit position behavior
- Forces a standing animation
- Performs a delayed recovery check
- Forces the standing state again when necessary
- Returns the AI to squad formation

This recovery logic is part of the V6.2.1 release.

## Debugging

Debug logging can be enabled with:

```sqf
X5_DEBUG = true;
```

Disable it for normal gameplay:

```sqf
X5_DEBUG = false;
```

Debug messages are written to the Arma 3 log with the `[X5_AI_MEDIC]` prefix.

## File Structure

The framework is intentionally kept as a single SQF file:

```
X5-AI-Medic/
└── X5_AI_Medic.sqf
```

This keeps installation simple and makes the framework easy to move between missions.

## Version

**Current version: V6.2.1**

### V6.2.1

- Improved AI revive recovery
- Added fallback recovery for AI that remain stuck in a downed/unconscious animation after revive
- Preserved the existing downed and revive audio system

## Credits

**X5 AI Medic**  
Created and maintained by **X5 / X5 Factory Gaming**.

Built for Vanilla Arma 3 using SQF.

---

If you encounter an issue, provide the relevant RPT/debug log and describe the exact revive/rescue situation in which it occurred.

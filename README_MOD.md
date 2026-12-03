# X5 AI Medic Mod

Standalone vanilla Arma 3 AI rescue / revive / medical framework.

## Current port

This branch ports the existing Mission SQF into an addon structure while preserving the current X5 AI Medic behavior.

### Features

- AI rescue and revive
- AI stabilization
- AI healing
- Tactical rescue behavior
- Tactical smoke cover
- 3D downed marker
- Player revive support
- Player drag support
- AI casualty dragging disabled
- Vanilla Arma 3 / no external dependency

## Source

The original single-file framework is stored at:

addons/X5_AI_Medic/X5_AI_Medic.sqf

The addon initializes it through CfgFunctions preInit.

## Installation

Build the addon into:

@X5_AI_Medic/
  addons/
    X5_AI_Medic.pbo
  mod.cpp
  meta.cpp

Then launch Arma 3 with @X5_AI_Medic.

## Mission migration

Remove the old:

call compileFinal preprocessFileLineNumbers "X5_AI_Medic.sqf";

from init.sqf.

The mod initializes X5 AI Medic automatically.

## Current configuration

X5_ALLOW_DRAG_AI = false;
X5_ALLOW_DRAG_PLAYERS = true;
X5_AI_DRAG_TO_COVER = false;

AI can rescue, stabilize, revive and heal, but AI casualty dragging is disabled.

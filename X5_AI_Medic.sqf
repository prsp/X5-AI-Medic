/*
    X5 AI MEDIC V6.2.18
    Standalone / Vanilla Arma 3
    Single-file squad & nearby friendly rescue framework.

    Install in init.sqf:
        call compileFinal preprocessFileLineNumbers "X5_AI_Medic.sqf";
*/

// ============================================================
// GLOBAL DOUBLE-INIT GUARD
// ============================================================
if (!isNil "X5_AI_MEDIC_RUNNING") exitWith {
    diag_log "[X5_AI_MEDIC] Duplicate initialization blocked.";
};
X5_AI_MEDIC_RUNNING = true;

// ============================================================
// CONFIG
// ============================================================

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

X5_DOWN_DAMAGE = 0.85;
X5_FATAL_DAMAGE_LIMIT = 0.9;
X5_EJECT_ON_DOWNED = true;

X5_REQUIRE_MEDICAL_ITEM_FOR_AI = false;
X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER = true;
X5_CONSUME_FIRST_AID_KIT = true;
X5_MEDIKIT_REUSABLE = true;

X5_ALLOW_NONMEDIC_FALLBACK = true;
X5_ALLOW_AI_REVIVE_PLAYERS = true;
X5_ALLOW_PLAYER_REVIVE_AI = true;
X5_ALLOW_SELF_STABILIZE = true;
X5_ALLOW_PLAYER_SUICIDE = true;

X5_ALLOW_CALL_MEDIC = true;
X5_ENABLE_DOWNED_SCROLL_MENU = true;
X5_CALL_MEDIC_RADIUS = 150;
X5_CALL_MEDIC_COOLDOWN = 15;
X5_CALL_MEDIC_DIK = 36;        // [J]
X5_CALL_MEDIC_KEY_LABEL = "J";

X5_ENABLE_DOWNED_CRIES = true;
X5_DOWNED_CRY_MIN_DELAY = 3;
X5_DOWNED_CRY_MAX_DELAY = 6;
X5_DOWNED_CRY_DISTANCE = 100;
X5_ENABLE_REVIVE_FEEDBACK_AUDIO = true;

X5_AI_SMOKE_COVER = true;
X5_AI_SMOKE_MIN_DIST = 15;
X5_AI_SMOKE_COOLDOWN = 25;

X5_AI_HEAL_WOUNDED = true;
X5_AI_HEAL_PLAYER = true;
X5_AI_HEAL_AI = true;
X5_AI_HEAL_THRESHOLD = 0.70;
X5_AI_HEAL_DISTANCE = 4;
X5_AI_HEAL_TIME = 4;
X5_AI_HEAL_ONLY_MEDICS = false;

X5_ENABLE_DRAG = true;
X5_ENABLE_PLAYER_REVIVE = true;
X5_ALLOW_DRAG_AI = false;
X5_ALLOW_DRAG_PLAYERS = true;
X5_DRAG_DISTANCE = 3.5;

// V6.2.4 TEST - Tactical Big Cover Layer
X5_AI_DRAG_TO_COVER = true;
X5_AI_COVER_SEARCH_RADIUS = 22;
X5_AI_COVER_MAX_DIST = 26;

// ============================================================
// V6.2.18 - TACTICAL AI RESCUE
// ============================================================

X5_TACTICAL_RESCUE_ENABLE = true;
X5_TACTICAL_THREAT_RADIUS = 35;
X5_TACTICAL_CLOSE_THREAT_RADIUS = 18;
X5_TACTICAL_ABORT_DAMAGE = 0.35;
X5_TACTICAL_CRITICAL_DAMAGE = 0.55;
X5_TACTICAL_RESCUE_COOLDOWN = 5;

// ============================================================
// V6.2.18 - 3D DOWNED MARKER
// ============================================================

X5_ENABLE_3D_DOWNED_ICON = true;
X5_3D_ICON_MAX_DIST = 150;
X5_3D_LABEL_MAX_DIST = 50;

// ============================================================
// DEBUG / COMMON
// ============================================================

X5_fnc_debug = {
    params ["_msg"];
    if (X5_DEBUG) then {
        diag_log format ["[X5_AI_MEDIC] %1", _msg];
    };
};

X5_fnc_playerGroups = {
    private _groups = [];

    {
        private _g = group _x;

        if (!isNull _g && {!(_g in _groups)}) then {
            _groups pushBack _g;
        };
    } forEach allPlayers;

    _groups
};

X5_fnc_isDown = {
    params ["_unit"];

    !isNull _unit &&
    {alive _unit} &&
    {_unit getVariable ["X5_downed", false]}
};

// ============================================================
// V6.2.18 - Tactical Rescue Threat Check
// Uses findNearestEnemy so detection remains based on the unit's
// current knowledge (knowsAbout), rather than omniscient scanning.
// ============================================================

X5_fnc_hasImmediateThreat = {
    params ["_unit"];

    if (
        isNull _unit ||
        {!alive _unit}
    ) exitWith {false};

    private _enemy =
        _unit findNearestEnemy _unit;

    if (isNull _enemy) exitWith {false};

    (_unit distance _enemy) <=
        X5_TACTICAL_THREAT_RADIUS
};

X5_fnc_getNearestThreatDistance = {
    params ["_unit"];

    if (
        isNull _unit ||
        {!alive _unit}
    ) exitWith {1e10};

    private _enemy =
        _unit findNearestEnemy _unit;

    if (isNull _enemy) exitWith {1e10};

    _unit distance _enemy
};

X5_fnc_hasMedical = {
    params ["_unit"];

    if (isNull _unit) exitWith {false};

    ("FirstAidKit" in (items _unit)) ||
    {"Medikit" in (items _unit)}
};

X5_fnc_consumeMedical = {
    params ["_unit"];

    if (isNull _unit) exitWith {false};

    if ("Medikit" in (items _unit)) exitWith {true};

    if ("FirstAidKit" in (items _unit)) then {
        if (X5_CONSUME_FIRST_AID_KIT) then {
            _unit removeItem "FirstAidKit";
        };

        true
    } else {
        false
    };
};

X5_fnc_isMedic = {
    params ["_unit"];

    if (isNull _unit) exitWith {false};

    (_unit getUnitTrait "medic") ||
    {
        (getNumber (
            configFile >>
            "CfgVehicles" >>
            typeOf _unit >>
            "attendant"
        )) > 0
    }
};

X5_fnc_resetVars = {
    params ["_unit"];

    if (isNull _unit) exitWith {};

    if (local _unit) then {
        [_unit] call X5_fnc_removeDownedActions;
    };

    _unit setVariable ["X5_downed", false, true];
    _unit setVariable ["X5_stabilized", false, true];
    _unit setVariable ["X5_beingRevived", false, true];
    _unit setVariable ["X5_reviver", objNull, true];

    _unit setVariable ["X5_busyReviving", false, true];

    _unit setVariable ["X5_beingHealed", false, true];
    _unit setVariable ["X5_healer", objNull, true];
    _unit setVariable ["X5_busyHealing", false, true];

    _unit setVariable ["X5_beingDragged", false, true];
    _unit setVariable ["X5_dragger", objNull, true];
    _unit setVariable ["X5_isDragging", false, true];
    _unit setVariable ["X5_dragTarget", objNull, true];

    _unit setVariable ["X5_bleedoutEnd", -1, true];
    _unit setVariable ["X5_lastCallMedic", -999, true];
    _unit setVariable ["X5_nextCryTime", -1, true];
    _unit setVariable ["X5_lastSmokeTime", -999, false];
    _unit setVariable ["X5_rescueCooldownUntil", -1, true];
};

// ============================================================
// DOWNED SCROLL MENU
// ============================================================

X5_fnc_removeDownedActions = {
    params ["_unit"];

    if (isNull _unit || {!local _unit}) exitWith {};

    private _ids = _unit getVariable ["X5_downedActionIds", []];
    {
        if (_x >= 0) then { _unit removeAction _x; };
    } forEach _ids;

    _unit setVariable ["X5_downedActionIds", [], false];
};

X5_fnc_setupDownedActions = {
    params ["_unit"];

    if (!hasInterface || {!X5_ENABLE_DOWNED_SCROLL_MENU}) exitWith {};
    if (isNull _unit || {_unit != player} || {!local _unit}) exitWith {};

    [_unit] call X5_fnc_removeDownedActions;
    private _ids = [];

    if (X5_ALLOW_CALL_MEDIC) then {
        private _idCall = _unit addAction [
            format ["<t color='#4FC3F7'>[+] Call Medic [%1]</t>", X5_CALL_MEDIC_KEY_LABEL],
            {
                params ["_target"];
                if (_target getVariable ["X5_downed", false]) then {
                    [_target] remoteExecCall ["X5_fnc_requestCallMedic", 2];
                };
            },
            nil, 99, true, true, "",
            "_this == _target && {_target getVariable ['X5_downed', false]}",
            -1, true
        ];
        _ids pushBack _idCall;
    };

    if (X5_ALLOW_SELF_STABILIZE) then {
        private _idStab = _unit addAction [
            "<t color='#81C784'>[+] Self-Stabilize (Stop Bleeding)</t>",
            {
                params ["_target"];
                if (_target getVariable ["X5_downed", false] && {!(_target getVariable ["X5_stabilized", false])}) then {
                    [_target] call X5_fnc_clientStartStabilize;
                };
            },
            nil, 98, true, true, "",
            "_this == _target && {_target getVariable ['X5_downed', false]} && {!(_target getVariable ['X5_stabilized', false])}",
            -1, true
        ];
        _ids pushBack _idStab;
    };

    if (X5_ALLOW_PLAYER_SUICIDE) then {
        private _idGiveUp = _unit addAction [
            "<t color='#E57373'>[x] Give Up / Bleed Out</t>",
            {
                params ["_target"];
                if (_target getVariable ["X5_downed", false]) then {
                    [_target] remoteExecCall ["X5_fnc_requestPlayerSuicide", 2];
                };
            },
            nil, 90, false, true, "",
            "_this == _target && {_target getVariable ['X5_downed', false]}",
            -1, true
        ];
        _ids pushBack _idGiveUp;
    };

    _unit setVariable ["X5_downedActionIds", _ids, false];
};

X5_fnc_returnToFormation = {
    params ["_unit"];

    if (isNull _unit || {!alive _unit}) exitWith {};
    if (!local _unit) exitWith {};

    _unit enableAI "MOVE";
    _unit enableAI "PATH";
    _unit enableAI "ANIM";
    _unit enableAI "TARGET";
    _unit enableAI "AUTOTARGET";
    _unit enableAI "RADIOPROTOCOL";

    _unit setUnitPos "AUTO";

    _unit doFollow (leader group _unit);
};

X5_fnc_findNearestDowned = {
    params ["_caller", ["_maxDist", X5_REVIVE_DISTANCE]];

    if (isNull _caller || {!alive _caller}) exitWith {objNull};

    private _candidates = (units group _caller) select {
        alive _x &&
        {_x != _caller} &&
        {_x getVariable ["X5_downed", false]} &&
        {!(_x getVariable ["X5_beingDragged", false])} &&
        {(_caller distance _x) <= _maxDist}
    };

    if ((count _candidates) == 0) exitWith {objNull};

    private _sorted = [
        _candidates,
        [],
        {_caller distance _x},
        "ASCEND"
    ] call BIS_fnc_sortBy;

    _sorted select 0
};

// ============================================================
// DOWNED & REVIVE AUDIO FEEDBACK (.WSS)
// ============================================================

X5_fnc_playDownedCry = {
    params ["_unit"];

    if (isNull _unit || {!alive _unit}) exitWith {};

    private _isBeingRevived =
        _unit getVariable ["X5_beingRevived", false];

    private _snd = "";

    if (_isBeingRevived && {X5_ENABLE_REVIVE_FEEDBACK_AUDIO}) then {

        private _grunts = [
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_01.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_02.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_03.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_01.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_02.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_01.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_02.wss"
        ];

        _snd = selectRandom _grunts;

        playSound3D [
            _snd,
            _unit,
            false,
            getPosASL _unit,
            3.0,
            1,
            X5_DOWNED_CRY_DISTANCE
        ];

    } else {

        private _hitShouts = [
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_13_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_14_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_15_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_16_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_17_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_18_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_19_words.wss",
            "a3\sounds_f\characters\human-sfx\person0\p0_moan_20_words.wss",

            "a3\sounds_f\characters\human-sfx\person1\p1_moan_13_words.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_14_words.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_15_words.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_16_words.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_17_words.wss",
            "a3\sounds_f\characters\human-sfx\person1\p1_moan_18_words.wss",

            "a3\sounds_f\characters\human-sfx\person2\p2_moan_13_words.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_14_words.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_15_words.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_16_words.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_17_words.wss",
            "a3\sounds_f\characters\human-sfx\person2\p2_moan_18_words.wss",

            "a3\sounds_f\characters\human-sfx\person3\p3_moan_13_words.wss",
            "a3\sounds_f\characters\human-sfx\person3\p3_moan_14_words.wss",
            "a3\sounds_f\characters\human-sfx\person3\p3_moan_15_words.wss",
            "a3\sounds_f\characters\human-sfx\person3\p3_moan_16_words.wss"
        ];

        private _lastSnd =
            _unit getVariable ["X5_lastCrySnd", ""];

        private _pool = _hitShouts - [_lastSnd];

        _snd = selectRandom _pool;

        _unit setVariable ["X5_lastCrySnd", _snd, false];

        playSound3D [
            _snd,
            _unit,
            false,
            getPosASL _unit,
            5.0,
            1,
            X5_DOWNED_CRY_DISTANCE
        ];
    };

    [
        format ["CRY PLAYED (%1): %2", name _unit, _snd]
    ] call X5_fnc_debug;
};

X5_fnc_playRevivedFeedback = {
    params ["_unit"];

    if (!X5_ENABLE_REVIVE_FEEDBACK_AUDIO) exitWith {};
    if (isNull _unit || {!alive _unit}) exitWith {};

    private _reliefSounds = [
        "a3\sounds_f\characters\human-sfx\person0\p0_moan_06.wss",
        "a3\sounds_f\characters\human-sfx\person0\p0_moan_07.wss",
        "a3\sounds_f\characters\human-sfx\person1\p1_moan_06.wss",
        "a3\sounds_f\characters\human-sfx\person1\p1_moan_07.wss",
        "a3\sounds_f\characters\human-sfx\person2\p2_moan_06.wss",
        "a3\sounds_f\characters\human-sfx\person2\p2_moan_07.wss"
    ];

    private _snd = selectRandom _reliefSounds;

    playSound3D [
        _snd,
        _unit,
        false,
        getPosASL _unit,
        3.5,
        1,
        45
    ];
};

// ============================================================
// AI TACTICAL SMOKE COVER
// ============================================================

X5_fnc_tryDeploySmokeCover = {
    params ["_medic", "_patient"];

    if (!X5_AI_SMOKE_COVER) exitWith {};
    if (isNull _medic || {isNull _patient}) exitWith {};
    if (!alive _medic || {!alive _patient}) exitWith {};

    if ((_medic distance _patient) < X5_AI_SMOKE_MIN_DIST) exitWith {};

    private _lastSmoke =
        _medic getVariable ["X5_lastSmokeTime", -999];

    if ((time - _lastSmoke) < X5_AI_SMOKE_COOLDOWN) exitWith {};

    private _smokeTypes = [
        "SmokeShell",
        "SmokeShellGreen",
        "SmokeShellRed",
        "SmokeShellBlue",
        "SmokeShellOrange",
        "SmokeShellYellow",
        "SmokeShellPurple"
    ];

    private _mags = magazines _medic;
    private _foundSmoke = "";

    {
        if (_x in _mags) exitWith {
            _foundSmoke = _x;
        };
    } forEach _smokeTypes;

    if (_foundSmoke == "") exitWith {};

    _medic setVariable [
        "X5_lastSmokeTime",
        time,
        false
    ];

    _medic removeMagazine _foundSmoke;

    private _smokePos = getPosATL _patient;

    private _smokeObj =
        _foundSmoke createVehicle _smokePos;

    _smokeObj setPosATL _smokePos;

    [
        format [
            "SMOKE DEPLOYED (%1 -> %2): %3",
            name _medic,
            name _patient,
            _foundSmoke
        ]
    ] call X5_fnc_debug;

    sleep 1.8;
};

// ============================================================
// DOWNED / STABILIZE / REVIVE STATE
// ============================================================

X5_fnc_setDowned = {
    params ["_unit"];

    if (isNull _unit || {!alive _unit}) exitWith {};
    if (_unit getVariable ["X5_downed", false]) exitWith {};

    if (!local _unit) exitWith {
        [_unit] remoteExecCall [
            "X5_fnc_setDowned",
            _unit
        ];
    };

    if (
        X5_EJECT_ON_DOWNED &&
        {(vehicle _unit) != _unit}
    ) then {
        moveOut _unit;
    };

    _unit setVariable ["X5_downed", true, true];
    _unit setVariable ["X5_stabilized", false, true];
    _unit setVariable ["X5_beingRevived", false, true];
    _unit setVariable ["X5_reviver", objNull, true];
    _unit setVariable ["X5_beingDragged", false, true];
    _unit setVariable ["X5_dragger", objNull, true];

    _unit setVariable [
        "X5_bleedoutEnd",
        time + X5_BLEEDOUT_TIME,
        true
    ];

    _unit setVariable [
        "X5_nextCryTime",
        time + 3.5,
        true
    ];

    _unit setCaptive true;
    _unit allowDamage false;
    _unit setDamage X5_DOWN_DAMAGE;
    _unit setUnconscious true;

    if (hasInterface && {_unit isEqualTo player}) then {
        [_unit] call X5_fnc_setupDownedActions;
        [_unit] spawn X5_fnc_downedHUDLoop;
    };

    if (!isPlayer _unit) then {

        if (X5_ENABLE_DOWNED_CRIES) then {

            [_unit] spawn {
                params ["_u"];

                sleep 0.1;

                if (
                    alive _u &&
                    {_u getVariable ["X5_downed", false]}
                ) then {
                    [_u] call X5_fnc_playDownedCry;
                };
            };
        };

        [_unit] spawn {
            params ["_u"];

            sleep 0.25;

            if (
                alive _u &&
                {_u getVariable ["X5_downed", false]} &&
                {!(_u getVariable ["X5_beingDragged", false])}
            ) then {

                doStop _u;

                _u disableAI "ANIM";
                _u disableAI "MOVE";
                _u disableAI "PATH";
                _u disableAI "TARGET";
                _u disableAI "AUTOTARGET";
                _u disableAI "RADIOPROTOCOL";
            };
        };
    };

    [format ["DOWNED: %1", _unit]] call X5_fnc_debug;
};

// ============================================================
// CLEAR DOWNED / REVIVE RECOVERY
// ============================================================

X5_fnc_clearDowned = {
    params ["_unit"];
    if (isNull _unit || {!alive _unit}) exitWith {};
    if (!local _unit) exitWith { [_unit] remoteExecCall ["X5_fnc_clearDowned", _unit]; };

    _unit setVariable ["X5_downed", false, true];
    _unit setVariable ["X5_stabilized", false, true];
    _unit setVariable ["X5_beingRevived", false, true];
    _unit setVariable ["X5_reviver", objNull, true];
    _unit setVariable ["X5_beingDragged", false, true];
    _unit setVariable ["X5_dragger", objNull, true];
    _unit setVariable ["X5_bleedoutEnd", -1, true];
    _unit setVariable ["X5_nextCryTime", -1, true];
    if (hasInterface && {_unit isEqualTo player}) then {
        [_unit] call X5_fnc_removeDownedActions;
    };
    detach _unit;

    _unit setUnitPos "DOWN";
    _unit switchMove "AmovPpneMstpSrasWrflDnon";
    _unit setUnconscious false;

    _unit allowDamage true;
    _unit setCaptive false;
    _unit setDamage 0;
    _unit enableAI "ANIM";
    _unit enableAI "MOVE";
    _unit enableAI "PATH";
    _unit enableAI "TARGET";
    _unit enableAI "AUTOTARGET";
    _unit enableAI "RADIOPROTOCOL";

    if (hasInterface && {_unit isEqualTo player}) then {
        hintSilent "";
    };

    if (!isPlayer _unit) then {
        [_unit] call X5_fnc_playRevivedFeedback;
    };

    [_unit] spawn {
        params ["_u"];
        sleep 1.0;
        if (isNull _u || {!alive _u} || {_u getVariable ["X5_downed", false]}) exitWith {};
        _u setUnitPos "MIDDLE";
        _u playMove "AmovPknlMstpSrasWrflDnon";

        sleep 1.2;
        if (isNull _u || {!alive _u} || {_u getVariable ["X5_downed", false]}) exitWith {};
        _u setUnitPos "AUTO";
        if (!isPlayer _u) then {
            _u doFollow (leader group _u);
        };
    };

    [format ["REVIVED: %1", _unit]] call X5_fnc_debug;
};

X5_fnc_killDowned = {
    params ["_unit"];

    if (isNull _unit || {!alive _unit}) exitWith {};

    if (!local _unit) exitWith {
        [_unit] remoteExecCall [
            "X5_fnc_killDowned",
            _unit
        ];
    };

    private _rev =
        _unit getVariable ["X5_reviver", objNull];

    if (!isNull _rev) then {
        _rev setVariable [
            "X5_busyReviving",
            false,
            true
        ];

        [_rev] call X5_fnc_returnToFormation;
    };

    _unit setVariable ["X5_downed", false, true];
    _unit setVariable ["X5_stabilized", false, true];
    _unit setVariable ["X5_beingRevived", false, true];
    _unit setVariable ["X5_reviver", objNull, true];

    _unit setVariable ["X5_bleedoutEnd", -1, true];
    _unit setVariable ["X5_nextCryTime", -1, true];

    _unit setCaptive false;
    _unit setUnconscious false;
    _unit allowDamage true;
    _unit setDamage 1;

    if (hasInterface && {_unit isEqualTo player}) then {
        hintSilent "";
    };

    [
        format ["BLEEDOUT / SUICIDE: %1", _unit]
    ] call X5_fnc_debug;
};

X5_fnc_requestPlayerSuicide = {
    params ["_unit"];

    if (!isServer || {isNull _unit}) exitWith {};
    if (!X5_ALLOW_PLAYER_SUICIDE) exitWith {};

    if (
        !alive _unit ||
        {!(_unit getVariable ["X5_downed", false])}
    ) exitWith {};

    [_unit] call X5_fnc_killDowned;
};

// ============================================================
// SELF STABILIZE (STOP BLEEDOUT)
// ============================================================

X5_fnc_requestSelfStabilize = {
    params ["_unit"];

    if (!isServer || {isNull _unit}) exitWith {};
    if (!X5_ALLOW_SELF_STABILIZE) exitWith {};

    if (
        !alive _unit ||
        {!(_unit getVariable ["X5_downed", false])}
    ) exitWith {};

    if (_unit getVariable ["X5_stabilized", false]) exitWith {};
    if (_unit getVariable ["X5_beingDragged", false]) exitWith {};

    if (
        X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER &&
        {!([_unit] call X5_fnc_hasMedical)}
    ) exitWith {};

    if (X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER) then {
        [_unit] call X5_fnc_consumeMedical;
    };

    _unit setVariable ["X5_stabilized", true, true];
    _unit setVariable ["X5_bleedoutEnd", -1, true];

    [
        "[MEDICAL] Bleeding stopped! Hold tight for a medic."
    ] remoteExecCall ["systemChat", _unit];

    [format ["STABILIZED: %1", _unit]] call X5_fnc_debug;
};

X5_fnc_clientStartStabilize = {
    params ["_unit"];

    if (!hasInterface || {player != _unit}) exitWith {};
    if (isNull _unit || {!alive _unit}) exitWith {};

    if (!(_unit getVariable ["X5_downed", false])) exitWith {};
    if (_unit getVariable ["X5_stabilized", false]) exitWith {};
    if (_unit getVariable ["X5_busyStabilizing", false]) exitWith {};

    if (
        X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER &&
        {!([_unit] call X5_fnc_hasMedical)}
    ) exitWith {
        systemChat "[MEDICAL] Need First Aid Kit or Medikit to stop bleeding.";
    };

    [_unit] spawn {
        params ["_u"];

        _u setVariable [
            "X5_busyStabilizing",
            true,
            false
        ];

        private _endTime =
            time + X5_STABILIZE_TIME;

        while {
            alive _u &&
            {_u getVariable ["X5_downed", false]} &&
            {!(_u getVariable ["X5_stabilized", false])} &&
            {!(_u getVariable ["X5_beingDragged", false])} &&
            {time < _endTime}
        } do {

            systemChat format [
                "Applying pressure to stop bleeding... (%1s)",
                ceil (_endTime - time)
            ];

            sleep 1;
        };

        _u setVariable [
            "X5_busyStabilizing",
            false,
            false
        ];

        if (
            alive _u &&
            {_u getVariable ["X5_downed", false]} &&
            {!(_u getVariable ["X5_stabilized", false])} &&
            {!(_u getVariable ["X5_beingDragged", false])}
        ) then {

            [_u] remoteExecCall [
                "X5_fnc_requestSelfStabilize",
                2
            ];
        };
    };
};

// ============================================================
// CALL MEDIC (150M FRIENDLY SEARCH & DISPATCH)
// ============================================================

X5_fnc_findNearestMedic150m = {
    params ["_patient"];

    if (isNull _patient || {!alive _patient}) exitWith {
        objNull
    };

    private _pSide = side group _patient;

    private _nearUnits =
        (_patient nearEntities [
            "CAManBase",
            X5_CALL_MEDIC_RADIUS
        ]) select {

            alive _x &&
            {!isPlayer _x} &&
            {local _x} &&
            {_x != _patient} &&
            {(side group _x) isEqualTo _pSide} &&
            {!(_x getVariable ["X5_downed", false])} &&
            {!(_x getVariable ["X5_busyReviving", false])} &&
            {!(_x getVariable ["X5_busyHealing", false])} &&
            {!(_x getVariable ["X5_isDragging", false])} &&
            {!(_x getVariable ["X5_beingDragged", false])}
        };

    if (X5_REQUIRE_MEDICAL_ITEM_FOR_AI) then {
        _nearUnits =
            _nearUnits select {
                [_x] call X5_fnc_hasMedical
            };
    };

    private _medics =
        _nearUnits select {
            [_x] call X5_fnc_isMedic
        };

    private _pool = if ((count _medics) > 0) then {
        _medics
    } else {
        if (X5_ALLOW_NONMEDIC_FALLBACK) then {
            _nearUnits
        } else {
            []
        }
    };

    if ((count _pool) == 0) exitWith {
        objNull
    };

    private _sorted = [
        _pool,
        [],
        {_x distance _patient},
        "ASCEND"
    ] call BIS_fnc_sortBy;

    _sorted select 0
};

X5_fnc_requestCallMedic = {
    params ["_patient"];

    if (!isServer || {isNull _patient}) exitWith {};
    if (!X5_ALLOW_CALL_MEDIC) exitWith {};

    if (
        !alive _patient ||
        {!(_patient getVariable ["X5_downed", false])}
    ) exitWith {};

    private _lastCall =
        _patient getVariable [
            "X5_lastCallMedic",
            -999
        ];

    if (
        (time - _lastCall) <
        X5_CALL_MEDIC_COOLDOWN
    ) exitWith {

        private _wait =
            ceil (
                X5_CALL_MEDIC_COOLDOWN -
                (time - _lastCall)
            );

        [
            format [
                "Wait %1s before calling medic again.",
                _wait
            ]
        ] remoteExecCall [
            "systemChat",
            _patient
        ];
    };

    _patient setVariable [
        "X5_lastCallMedic",
        time,
        true
    ];

    private _curRev =
        _patient getVariable [
            "X5_reviver",
            objNull
        ];

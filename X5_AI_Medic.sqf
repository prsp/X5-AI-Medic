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
X5_AI_DRAG_TO_COVER = false;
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

    if (
        !isNull _curRev &&
        {alive _curRev} &&
        {!(_curRev getVariable ["X5_downed", false])}
    ) exitWith {

        private _d =
            round (_patient distance _curRev);

        [
            format [
                "[MEDIC] %1 is already responding (%2m away).",
                name _curRev,
                _d
            ]
        ] remoteExecCall [
            "systemChat",
            _patient
        ];
    };

    private _rescuer =
        [_patient] call X5_fnc_findNearestMedic150m;

    if (!isNull _rescuer) then {

        _rescuer setVariable [
            "X5_busyReviving",
            true,
            true
        ];

        _patient setVariable [
            "X5_beingRevived",
            true,
            true
        ];

        _patient setVariable [
            "X5_reviver",
            _rescuer,
            true
        ];

        [_rescuer, _patient] spawn X5_fnc_aiReviveTask;

        private _d =
            round (_patient distance _rescuer);

        private _role =
            if ([_rescuer] call X5_fnc_isMedic) then {
                "Medic"
            } else {
                "Squadmate"
            };

        [
            format [
                "[MEDIC] %1 (%2) responding from %3m!",
                name _rescuer,
                _role,
                _d
            ]
        ] remoteExecCall [
            "systemChat",
            _patient
        ];

    } else {

        private _pSide =
            side group _patient;

        private _nearPlayers =
            allPlayers select {

                alive _x &&
                {_x != _patient} &&
                {(side group _x) isEqualTo _pSide} &&
                {(_x distance _patient) <= X5_CALL_MEDIC_RADIUS}
            };

        if ((count _nearPlayers) > 0) then {

            {
                private _d =
                    round (_x distance _patient);

                [
                    format [
                        "[MEDIC CALL] %1 is down and needs a medic! (%2m, Grid %3)",
                        name _patient,
                        _d,
                        mapGridPosition _patient
                    ]
                ] remoteExecCall [
                    "systemChat",
                    _x
                ];
            } forEach _nearPlayers;

            [
                "[MEDIC] Radioed nearby players within 150m for help!"
            ] remoteExecCall [
                "systemChat",
                _patient
            ];

        } else {

            [
                format [
                    "[MEDIC] No friendly medic or unit available within %1m.",
                    X5_CALL_MEDIC_RADIUS
                ]
            ] remoteExecCall [
                "systemChat",
                _patient
            ];
        };
    };
};

// ============================================================
// CLIENT BLEEDOUT HUD LOOP & KEYBINDS
// ============================================================

X5_fnc_downedHUDLoop = {
    params ["_unit"];

    if (!hasInterface || {isNull _unit}) exitWith {};
    if (_unit getVariable ["X5_hudRunning", false]) exitWith {};

    _unit setVariable [
        "X5_hudRunning",
        true,
        false
    ];

    while {
        X5_ENABLED &&
        {!isNull _unit} &&
        {alive _unit} &&
        {_unit isEqualTo player} &&
        {_unit getVariable ["X5_downed", false]}
    } do {

        private _isStabilized =
            _unit getVariable [
                "X5_stabilized",
                false
            ];

        private _bleedLine =
            if (_isStabilized) then {

                "<t size='1.1' color='#4CFF4C' font='PuristaBold'>STABILIZED (BLEEDING STOPPED)</t>"

            } else {

                private _end =
                    _unit getVariable [
                        "X5_bleedoutEnd",
                        time + X5_BLEEDOUT_TIME
                    ];

                private _rem =
                    0 max (ceil (_end - time));

                private _mins =
                    floor (_rem / 60);

                private _secs =
                    _rem mod 60;

                private _secStr =
                    if (_secs < 10) then {
                        format ["0%1", _secs]
                    } else {
                        str _secs
                    };

                format [
                    "<t size='1.1' color='#FFFFFF'>BLEEDOUT IN: <t color='#FFD24C'>%1:%2 (%3s)</t></t>",
                    _mins,
                    _secStr,
                    _rem
                ];
            };

        private _rev =
            _unit getVariable [
                "X5_reviver",
                objNull
            ];

        private _statusStr =
            if (
                !isNull _rev &&
                {alive _rev} &&
                {!(_rev getVariable ["X5_downed", false])}
            ) then {

                private _dist =
                    round (_unit distance _rev);

                if (_dist <= 3) then {

                    format [
                        "<t color='#4CFF4C'>%1 IS REVIVING YOU...</t>",
                        toUpper (name _rev)
                    ]

                } else {

                    format [
                        "<t color='#FFD24C'>RESCUER INBOUND: %1 (%2m)</t>",
                        toUpper (name _rev),
                        _dist
                    ];
                };

            } else {

                "<t color='#FF8888'>NO RESCUER ASSIGNED YET</t>"
            };

        private _hintLines = [
            "<t size='1.25' color='#FF4C4C' font='PuristaBold'>INCAPACITATED</t>",
            _bleedLine,
            _statusStr,
            "<t size='0.8' color='#444444'>--------------------------------</t>"
        ];

        if (X5_ALLOW_CALL_MEDIC) then {

            _hintLines pushBack format [
                "<t size='1.0' color='#5BC0DE'>Press <t color='#FFFFFF' font='PuristaBold'>[ %1 ]</t> : Call Medic (%2m)</t>",
                X5_CALL_MEDIC_KEY_LABEL,
                X5_CALL_MEDIC_RADIUS
            ];
        };

        if (
            X5_ALLOW_SELF_STABILIZE &&
            {!_isStabilized} &&
            {
                ([ _unit ] call X5_fnc_hasMedical) ||
                {!X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER}
            }
        ) then {

            _hintLines pushBack
                "<t size='1.0' color='#88FF88'>Press <t color='#FFFFFF' font='PuristaBold'>[ R ]</t> : Stop Bleeding (Stabilize)</t>";
        };

        if (X5_ALLOW_PLAYER_SUICIDE) then {

            _hintLines pushBack
                "<t size='1.0' color='#FF6B6B'>Press <t color='#FFFFFF' font='PuristaBold'>[ Backspace ]</t> : Give Up (Suicide)</t>";
        };

        hintSilent parseText (
            _hintLines joinString "<br/>"
        );

        sleep 0.5;
    };

    _unit setVariable [
        "X5_hudRunning",
        false,
        false
    ];

    hintSilent "";
};

X5_fnc_initDownedKeybinds = {
    if (!hasInterface) exitWith {};
    if (!isNil "X5_downedKeyEH") exitWith {};

    [] spawn {

        waitUntil {
            !isNull (findDisplay 46)
        };

        X5_downedKeyEH =
            (findDisplay 46) displayAddEventHandler [
                "KeyDown",
                {
                    params ["", "_dikCode"];

                    if (
                        !X5_ENABLED ||
                        {isNull player} ||
                        {!alive player}
                    ) exitWith {false};

                    if (
                        !(player getVariable [
                            "X5_downed",
                            false
                        ])
                    ) exitWith {false};

                    if (
                        player getVariable [
                            "X5_beingDragged",
                            false
                        ]
                    ) exitWith {false};

                    private _handled = false;

                    switch (_dikCode) do {

                        case X5_CALL_MEDIC_DIK: {

                            if (X5_ALLOW_CALL_MEDIC) then {

                                [player] remoteExecCall [
                                    "X5_fnc_requestCallMedic",
                                    2
                                ];

                                _handled = true;
                            };
                        };

                        case 19: {

                            if (
                                X5_ALLOW_SELF_STABILIZE &&
                                {
                                    !(player getVariable [
                                        "X5_stabilized",
                                        false
                                    ])
                                }
                            ) then {

                                [player] call
                                    X5_fnc_clientStartStabilize;

                                _handled = true;
                            };
                        };

                        case 14: {

                            if (X5_ALLOW_PLAYER_SUICIDE) then {

                                [player] remoteExecCall [
                                    "X5_fnc_requestPlayerSuicide",
                                    2
                                ];

                                _handled = true;
                            };
                        };
                    };

                    _handled
                }
            ];
    };
};

// ============================================================
// HANDLE DAMAGE - LOCALITY SAFE
// ============================================================

X5_fnc_registerLocalUnit = {
    params ["_unit"];

    if (isNull _unit || {!local _unit}) exitWith {};
    if (_unit getVariable ["X5_handlerAdded", false]) exitWith {};

    _unit setVariable [
        "X5_handlerAdded",
        true,
        false
    ];

    _unit addEventHandler [
        "HandleDamage",
        {
            params [
                "_unit",
                "_selection",
                "_damage"
            ];

            if (
                _unit getVariable [
                    "X5_downed",
                    false
                ]
            ) exitWith {0};

            if (!alive _unit) exitWith {
                _damage
            };

            if (
                (_selection in ["", "head", "body"]) &&
                {_damage >= X5_FATAL_DAMAGE_LIMIT}
            ) then {

                [_unit] call X5_fnc_setDowned;
                0

            } else {

                if (_damage >= 0.95) then {

                    [_unit] call X5_fnc_setDowned;
                    0

                } else {

                    _damage
                };
            };
        }
    ];
};

// ============================================================
// AI REVIVER SELECTION
// ============================================================

X5_fnc_findAIReviver = {
    params ["_patient"];

    if (isNull _patient) exitWith {
        objNull
    };

    private _units = units group _patient;

    private _available = _units select {

        alive _x &&
        {!isPlayer _x} &&
        {local _x} &&
        {_x != _patient} &&
        {!(_x getVariable ["X5_downed", false])} &&
        {!(_x getVariable ["X5_busyReviving", false])} &&
        {!(_x getVariable ["X5_busyHealing", false])} &&
        {!(_x getVariable ["X5_isDragging", false])} &&
        {!(_x getVariable ["X5_beingDragged", false])}
    };

    if (X5_REQUIRE_MEDICAL_ITEM_FOR_AI) then {

        _available =
            _available select {
                [_x] call X5_fnc_hasMedical
            };
    };

    private _medics =
        _available select {
            [_x] call X5_fnc_isMedic
        };

    private _pool =
        if ((count _medics) > 0) then {

            _medics

        } else {

            if (X5_ALLOW_NONMEDIC_FALLBACK) then {
                _available
            } else {
                []
            };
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

// ============================================================
// AI REVIVE TASK
// ============================================================

X5_fnc_findBigCoverPos = {
    params ["_patient", "_reviver"];
    if (isNull _patient || {isNull _reviver}) exitWith {[]};

    private _enemy = _reviver findNearestEnemy _patient;
    if (isNull _enemy) then { _enemy = _patient findNearestEnemy _patient; };
    if (isNull _enemy || {(_enemy distance _patient) > 260}) exitWith {[]};

    private _enemyASL = (getPosASL _enemy) vectorAdd [0, 0, 1.5];
    private _enemyFlat = [(_enemyASL select 0), (_enemyASL select 1), 0];
    private _patientPos = getPosATL _patient;

    private _candidates = nearestTerrainObjects [
        _patientPos,
        ["ROCK", "ROCKS", "WALL", "BUILDING", "HOUSE"],
        X5_AI_COVER_SEARCH_RADIUS,
        true
    ];

    private _bestStandPos = [];
    private _bestObj = objNull;
    private _bestScore = 999999;

    {
        private _obj = _x;
        private _bbr = boundingBoxReal _obj;
        private _minB = _bbr select 0;
        private _maxB = _bbr select 1;

        private _w = (_maxB select 0) - (_minB select 0);
        private _l = (_maxB select 1) - (_minB select 1);
        private _h = (_maxB select 2) - (_minB select 2);

        if ((_h >= 1.15) && {((_w max _l) >= 1.4)}) then {
            private _objASL = getPosASL _obj;
            private _objFlat = [(_objASL select 0), (_objASL select 1), 0];
            private _fromEnemy = _objFlat vectorDiff _enemyFlat;
            private _len = vectorMagnitude _fromEnemy;

            if (_len > 0.5) then {
                private _dir = vectorNormalized _fromEnemy;

                private _localOrigin = _obj worldToModel _objASL;
                private _localDir = (_obj worldToModel (_objASL vectorAdd _dir)) vectorDiff _localOrigin;

                private _halfThickXY =
                    ((abs (_localDir select 0)) * (_w * 0.5)) +
                    ((abs (_localDir select 1)) * (_l * 0.5));

                private _offset = _halfThickXY + 1.35;

                private _standFlat = _objFlat vectorAdd (_dir vectorMultiply _offset);
                private _standZ = getTerrainHeightASL [(_standFlat select 0), (_standFlat select 1)];
                private _standASL = [(_standFlat select 0), (_standFlat select 1), _standZ];
                private _standATL = ASLToATL _standASL;

                if (!surfaceIsWater _standATL && {(_reviver distance _standATL) <= X5_AI_COVER_MAX_DIST}) then {
                    private _hits = lineIntersectsSurfaces [
                        _enemyASL,
                        _standASL vectorAdd [0, 0, 1.0],
                        _enemy,
                        objNull,
                        true,
                        4,
                        "GEOM",
                        "VIEW"
                    ];

                    private _hitTargetCover = (_hits findIf {
                        private _hObj = _x select 2;
                        private _pObj = _x select 3;
                        (_hObj isEqualTo _obj) || {(_pObj isEqualTo _obj)}
                    }) >= 0;

                    if (_hitTargetCover) then {
                        private _score = (_patient distance _standATL) + ((_reviver distance _standATL) * 0.4);
                        if (_score < _bestScore) then {
                            _bestScore = _score;
                            _bestStandPos = _standATL;
                            _bestObj = _obj;
                        };
                    };
                };
            };
        };
    } forEach _candidates;

    if ((count _bestStandPos) == 0) exitWith {[]};
    [_bestStandPos, _bestObj]
};

X5_fnc_dragPatientToPos = {
    params ["_reviver", "_patient", "_targetPos"];
    if (isNull _reviver || {isNull _patient} || {(count _targetPos) < 2}) exitWith {false};
    if (!alive _reviver || {!alive _patient}) exitWith {false};

    _patient disableCollisionWith _reviver;
    _reviver disableCollisionWith _patient;

    _patient setVariable ["X5_beingDragged", true, true];
    _patient setVariable ["X5_dragger", _reviver, true];
    _reviver setVariable ["X5_isDragging", true, true];
    _reviver setVariable ["X5_dragTarget", _patient, true];

    _patient attachTo [_reviver, [0, 1.1, 0.08]];
    _patient setDir 180;
    _reviver playMoveNow "AcinPknlMstpSrasWrflDnon";

    private _timeout = time + 20;
    private _arrived = false;

    while {
        alive _reviver &&
        {alive _patient} &&
        {_patient getVariable ["X5_downed", false]} &&
        {!(_reviver getVariable ["X5_downed", false])} &&
        {time < _timeout}
    } do {
        if ((_reviver distance _targetPos) <= 2.2) exitWith { _arrived = true; };
        _reviver doMove _targetPos;
        sleep 0.4;
    };

    detach _patient;
    _patient setUnconscious true;
    _patient setVariable ["X5_beingDragged", false, true];
    _patient setVariable ["X5_dragger", objNull, true];
    _reviver setVariable ["X5_isDragging", false, true];
    _reviver setVariable ["X5_dragTarget", objNull, true];

    _patient enableCollisionWith _reviver;
    _reviver enableCollisionWith _patient;

    _arrived
};

X5_fnc_aiReviveTask = {
    params ["_reviver", "_patient"];

    if (!isServer) exitWith {};
    if (isNull _reviver || {isNull _patient}) exitWith {};
    if (!local _reviver) exitWith {};

    if (
        !alive _reviver ||
        {!alive _patient}
    ) exitWith {};

    if (
        !(_patient getVariable [
            "X5_downed",
            false
        ])
    ) exitWith {};

    _reviver setVariable [
        "X5_busyReviving",
        true,
        true
    ];

    _patient setVariable [
        "X5_beingRevived",
        true,
        true
    ];

    _patient setVariable [
        "X5_reviver",
        _reviver,
        true
    ];

    _reviver disableAI "RADIOPROTOCOL";

    doStop _reviver;

    private _oldBehaviour =
        behaviour _reviver;

    private _oldUnitPos =
        unitPos _reviver;

    private _oldCombatMode =
        combatMode _reviver;

    _reviver enableAI "ANIM";
    _reviver enableAI "MOVE";
    _reviver enableAI "PATH";

    _reviver setUnitPos "AUTO";
    _reviver setBehaviour "AWARE";
    _reviver forceSpeed -1;

    [_reviver, _patient]
        call X5_fnc_tryDeploySmokeCover;

    private _plannedCoverPos = [];

    if (X5_AI_DRAG_TO_COVER) then {
        private _coverInfo =
            [_patient, _reviver]
            call X5_fnc_findBigCoverPos;

        if ((count _coverInfo) > 0) then {
            _plannedCoverPos = _coverInfo select 0;
            private _coverObj = _coverInfo select 1;

            [
                format [
                    "COVER FOUND (%1 -> %2): POS=%3 OBJ=%4",
                    name _reviver,
                    name _patient,
                    _plannedCoverPos,
                    _coverObj
                ]
            ] call X5_fnc_debug;
        } else {
            [
                format [
                    "NO BIG COVER (%1 -> %2)",
                    name _reviver,
                    name _patient
                ]
            ] call X5_fnc_debug;
        };
    };

    [
        format [
            "AI RESCUE START: %1 -> %2",
            _reviver,
            _patient
        ]
    ] call X5_fnc_debug;

    private _startTime = time;
    private _reached = false;
    private _aborted = false;
    private _closeDist = 2.3;

    while {
        alive _reviver &&
        {alive _patient} &&
        {_patient getVariable ["X5_downed", false]} &&
        {!(_patient getVariable ["X5_beingDragged", false])} &&
        {!(_reviver getVariable ["X5_downed", false])} &&
        {
            (_patient getVariable [
                "X5_reviver",
                objNull
            ]) isEqualTo _reviver
        } &&
        {
            time <
            (_startTime + X5_AI_RESCUE_TIMEOUT)
        } &&
        {!_aborted}
    } do {

        if (X5_TACTICAL_RESCUE_ENABLE) then {

            private _reviverThreat =
                [_reviver] call X5_fnc_hasImmediateThreat;

            private _patientThreat =
                [_patient] call X5_fnc_hasImmediateThreat;

            private _reviverThreatDist =
                [_reviver] call X5_fnc_getNearestThreatDistance;

            private _patientThreatDist =
                [_patient] call X5_fnc_getNearestThreatDistance;

            private _reviverDamage =
                damage _reviver;

            private _closeThreat =
                (_reviverThreatDist < X5_TACTICAL_CLOSE_THREAT_RADIUS) ||
                (_patientThreatDist < X5_TACTICAL_CLOSE_THREAT_RADIUS);

            private _abortRescue =
                (_reviverDamage >= X5_TACTICAL_CRITICAL_DAMAGE) ||
                {
                    (_reviverThreat || _patientThreat) &&
                    (
                        _closeThreat ||
                        {_reviverDamage >= X5_TACTICAL_ABORT_DAMAGE}
                    )
                };

            if (_abortRescue) then {
                _aborted = true;

                [
                    format [
                        "TACTICAL RESCUE ABORT: %1 -> %2 | DAMAGE=%3 | THREAT=%4/%5 | DIST=%6/%7",
                        name _reviver,
                        name _patient,
                        _reviverDamage,
                        _reviverThreat,
                        _patientThreat,
                        _reviverThreatDist,
                        _patientThreatDist
                    ]
                ] call X5_fnc_debug;

            };
        };

        if (
            (_reviver distance _patient) <=
            _closeDist
        ) exitWith {
            _reached = true;
        };

        if (
            time >=
            (_reviver getVariable [
                "X5_nextMoveOrderTime",
                -1
            ])
        ) then {

            _reviver setVariable [
                "X5_nextMoveOrderTime",
                time + 1.5,
                false
            ];

            _reviver doMove (
                _patient getRelPos [
                    1.3,
                    90
                ]
            );
        };

        sleep 0.25;
    };

    if (
        _reached &&
        {!_aborted} &&
        {
            (_patient getVariable [
                "X5_reviver",
                objNull
            ]) isEqualTo _reviver
        }
    ) then {

        // AI dragging is intentionally disabled.
        // AI may rescue, stabilize, revive, heal, and use smoke,
        // but must never attach and drag the casualty.
        if (false && X5_AI_DRAG_TO_COVER && {(count _plannedCoverPos) > 0}) then {
            [
                format [
                    "DRAGGING TO COVER: %1 -> %2",
                    name _reviver,
                    name _patient
                ]
            ] call X5_fnc_debug;

            [
                _reviver,
                _patient,
                _plannedCoverPos
            ] call X5_fnc_dragPatientToPos;
        };

        doStop _reviver;

        _reviver setUnitPos "MIDDLE";

        _reviver setDir (
            _reviver getDir _patient
        );

        _reviver doWatch _patient;

        private _reviveAnim =
            "AinvPknlMstpSlayWrflDnon_medicOther";

        _reviver playMoveNow _reviveAnim;

        sleep 0.4;

        _reviver disableAI "MOVE";
        _reviver disableAI "PATH";
        _reviver disableAI "TARGET";
        _reviver disableAI "AUTOTARGET";

        private _endTime =
            time + X5_AI_REVIVE_TIME;

        while {
            alive _reviver &&
            {alive _patient} &&
            {!(_reviver getVariable ["X5_downed", false])} &&
            {_patient getVariable ["X5_downed", false]} &&
            {!(_patient getVariable ["X5_beingDragged", false])} &&
            {
                (_patient getVariable [
                    "X5_reviver",
                    objNull
                ]) isEqualTo _reviver
            } &&
            {time < _endTime} &&
            {!_aborted}
        } do {

            if (X5_TACTICAL_RESCUE_ENABLE) then {

                private _reviverThreat =
                    [_reviver] call X5_fnc_hasImmediateThreat;

                private _patientThreat =
                    [_patient] call X5_fnc_hasImmediateThreat;

                private _reviverThreatDist =
                    [_reviver] call X5_fnc_getNearestThreatDistance;

                private _patientThreatDist =
                    [_patient] call X5_fnc_getNearestThreatDistance;

                private _reviverDamage =
                    damage _reviver;

                private _closeThreat =
                    (_reviverThreatDist < X5_TACTICAL_CLOSE_THREAT_RADIUS) ||
                    (_patientThreatDist < X5_TACTICAL_CLOSE_THREAT_RADIUS);

                private _abortRescue =
                    (_reviverDamage >= X5_TACTICAL_CRITICAL_DAMAGE) ||
                    {
                        (_reviverThreat || _patientThreat) &&
                        (
                            _closeThreat ||
                            {_reviverDamage >= X5_TACTICAL_ABORT_DAMAGE}
                        )
                    };

                if (_abortRescue) then {
                    _aborted = true;

                    [
                        format [
                            "TACTICAL REVIVE ABORT: %1 -> %2 | DAMAGE=%3 | THREAT=%4/%5 | DIST=%6/%7",
                            name _reviver,
                            name _patient,
                            _reviverDamage,
                            _reviverThreat,
                            _patientThreat,
                            _reviverThreatDist,
                            _patientThreatDist
                        ]
                    ] call X5_fnc_debug;

                };
            };

            sleep 0.5;
        };

        if (
            !_aborted &&
            alive _reviver &&
            {alive _patient} &&
            {!(_reviver getVariable ["X5_downed", false])} &&
            {_patient getVariable ["X5_downed", false]} &&
            {!(_patient getVariable ["X5_beingDragged", false])} &&
            {
                (_patient getVariable [
                    "X5_reviver",
                    objNull
                ]) isEqualTo _reviver
            }
        ) then {

            [_patient] call
                X5_fnc_clearDowned;
        };

    } else {

        [
            format [
                if (_aborted) then {
                    "AI RESCUE ABORTED: %1 -> %2"
                } else {
                    "AI RESCUE STOPPED/TIMEOUT: %1 -> %2"
                },
                _reviver,
                _patient
            ]
        ] call X5_fnc_debug;
    };

    if (_aborted && alive _patient) then {
        _patient setVariable [
            "X5_rescueCooldownUntil",
            time + X5_TACTICAL_RESCUE_COOLDOWN,
            false
        ];
    };

    if (
        alive _patient &&
        {_patient getVariable ["X5_downed", false]} &&
        {
            (_patient getVariable [
                "X5_reviver",
                objNull
            ]) isEqualTo _reviver
        }
    ) then {

        _patient setVariable [
            "X5_beingRevived",
            false,
            true
        ];

        _patient setVariable [
            "X5_reviver",
            objNull,
            true
        ];
    };

    if (alive _reviver) then {

        _reviver setVariable [
            "X5_busyReviving",
            false,
            true
        ];

        _reviver enableAI "MOVE";
        _reviver enableAI "PATH";
        _reviver enableAI "ANIM";
        _reviver enableAI "TARGET";
        _reviver enableAI "AUTOTARGET";
        _reviver enableAI "RADIOPROTOCOL";

        _reviver setUnitPos _oldUnitPos;
        _reviver setBehaviour _oldBehaviour;
        _reviver setCombatMode _oldCombatMode;

        [_reviver] call
            X5_fnc_returnToFormation;
    };
};

// ============================================================
// AI WOUNDED HEALING
// ============================================================

X5_fnc_needsHealing = {
    params ["_unit"];

    if (isNull _unit || {!alive _unit}) exitWith {
        false
    };

    if (
        _unit getVariable [
            "X5_downed",
            false
        ]
    ) exitWith {
        false
    };

    if (
        damage _unit >=
        X5_AI_HEAL_THRESHOLD
    ) exitWith {
        true
    };

    private _hp =
        getAllHitPointsDamage _unit;

    if ((count _hp) < 3) exitWith {
        false
    };

    (
        (_hp select 2)
        findIf {
            _x >= X5_AI_HEAL_THRESHOLD
        }
    ) >= 0
};

X5_fnc_fullHeal = {
    params ["_unit"];

    if (isNull _unit || {!alive _unit}) exitWith {};

    if (!local _unit) exitWith {
        [_unit] remoteExecCall [
            "X5_fnc_fullHeal",
            _unit
        ];
    };

    _unit setDamage 0;

    private _hp =
        getAllHitPointsDamage _unit;

    if ((count _hp) >= 1) then {

        {
            _unit setHitPointDamage [
                _x,
                0
            ];
        } forEach (_hp select 0);
    };

    _unit setVariable [
        "X5_beingHealed",
        false,
        true
    ];

    _unit setVariable [
        "X5_healer",
        objNull,
        true
    ];
};

X5_fnc_aiHealTask = {
    params ["_healer", "_patient"];

    if (
        !isServer ||
        {isNull _healer} ||
        {isNull _patient} ||
        {!local _healer}
    ) exitWith {};

    _healer setVariable [
        "X5_busyHealing",
        true,
        true
    ];

    _patient setVariable [
        "X5_beingHealed",
        true,
        true
    ];

    _patient setVariable [
        "X5_healer",
        _healer,
        true
    ];

    _healer disableAI "RADIOPROTOCOL";

    doStop _healer;

    private _oldBehaviour =
        behaviour _healer;

    private _oldUnitPos =
        unitPos _healer;

    _healer enableAI "ANIM";
    _healer enableAI "MOVE";
    _healer enableAI "PATH";

    _healer setBehaviour "AWARE";
    _healer setUnitPos "AUTO";

    private _start = time;
    private _reached = false;

    while {
        alive _healer &&
        {alive _patient} &&
        {[_patient] call X5_fnc_needsHealing} &&
        {!(_healer getVariable ["X5_downed", false])} &&
        {
            time <
            (_start + X5_AI_RESCUE_TIMEOUT)
        }
    } do {

        if (
            _healer distance _patient <=
            X5_AI_HEAL_DISTANCE
        ) exitWith {
            _reached = true;
        };

        if (
            time >=
            (_healer getVariable [
                "X5_nextHealMove",
                -1
            ])
        ) then {

            _healer setVariable [
                "X5_nextHealMove",
                time + 3,
                false
            ];

            _healer doMove (
                getPosATL _patient
            );
        };

        sleep 0.5;
    };

    if (_reached) then {

        doStop _healer;

        _healer disableAI "MOVE";
        _healer disableAI "PATH";

        _healer setUnitPos "MIDDLE";

        _healer setDir (
            _healer getDir _patient
        );

        _healer doWatch _patient;

        _healer playMoveNow
            "AinvPknlMstpSlayWrflDnon_medicOther";

        sleep X5_AI_HEAL_TIME;

        if (
            alive _healer &&
            {alive _patient} &&
            {!(_healer getVariable ["X5_downed", false])} &&
            {[_patient] call X5_fnc_needsHealing}
        ) then {

            [_patient] call X5_fnc_fullHeal;
        };
    };

    if (alive _patient) then {

        _patient setVariable [
            "X5_beingHealed",
            false,
            true
        ];

        _patient setVariable [
            "X5_healer",
            objNull,
            true
        ];
    };

    if (alive _healer) then {

        _healer setVariable [
            "X5_busyHealing",
            false,
            true
        ];

        _healer enableAI "MOVE";
        _healer enableAI "PATH";
        _healer enableAI "ANIM";
        _healer enableAI "RADIOPROTOCOL";

        _healer setUnitPos _oldUnitPos;
        _healer setBehaviour _oldBehaviour;

        [_healer] call
            X5_fnc_returnToFormation;
    };
};

// ============================================================
// PLAYER / AI REVIVE REQUEST
// ============================================================

X5_fnc_requestPlayerRevive = {
    params ["_target", "_caller"];

    if (
        !isServer ||
        {isNull _target} ||
        {isNull _caller}
    ) exitWith {};

    if (
        !alive _target ||
        {!alive _caller}
    ) exitWith {};

    if (
        !(_target getVariable [
            "X5_downed",
            false
        ])
    ) exitWith {};

    if (
        (_target distance _caller) >
        (X5_REVIVE_DISTANCE + 2)
    ) exitWith {};

    if (_target isEqualTo _caller) exitWith {};

    if (
        _caller getVariable [
            "X5_downed",
            false
        ]
    ) exitWith {};

    if (
        !X5_ALLOW_PLAYER_REVIVE_AI &&
        {!isPlayer _target}
    ) exitWith {};

    if (
        _caller getVariable [
            "X5_isDragging",
            false
        ]
    ) exitWith {};

    if (
        _target getVariable [
            "X5_beingDragged",
            false
        ]
    ) exitWith {};

    if (
        (group _target) !=
        (group _caller)
    ) exitWith {};

    if (
        X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER &&
        {!([_caller] call X5_fnc_hasMedical)}
    ) exitWith {};

    private _old =
        _target getVariable [
            "X5_reviver",
            objNull
        ];

    if (
        !isNull _old &&
        {!(_old isEqualTo _caller)}
    ) then {

        _old setVariable [
            "X5_busyReviving",
            false,
            true
        ];

        [_old] call
            X5_fnc_returnToFormation;
    };

    if (
        X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER
    ) then {
        [_caller] call X5_fnc_consumeMedical;
    };

    _target setVariable [
        "X5_beingRevived",
        true,
        true
    ];

    _target setVariable [
        "X5_reviver",
        _caller,
        true
    ];

    [_target, _caller] call
        X5_fnc_finishPlayerRevive;
};

X5_fnc_finishPlayerRevive = {
    params ["_target", "_caller"];

    if (!isServer) exitWith {};

    if (
        isNull _target ||
        {isNull _caller}
    ) exitWith {};

    if (
        !alive _target ||
        {!alive _caller}
    ) exitWith {};

    if (
        !(_target getVariable [
            "X5_downed",
            false
        ])
    ) exitWith {};

    if (
        (_target distance _caller) >
        (X5_REVIVE_DISTANCE + 3)
    ) exitWith {};

    [_target] call X5_fnc_clearDowned;
};

X5_fnc_clientStartRevive = {
    params ["_target", "_caller"];
    if (!hasInterface || {player != _caller}) exitWith {};
    if (isNull _target || {!alive _target}) exitWith {};
    if (_caller isEqualTo _target) exitWith {};
    if (_caller getVariable ["X5_busyReviving", false]) exitWith {};

    if (X5_REQUIRE_MEDICAL_ITEM_FOR_PLAYER && {!([_caller] call X5_fnc_hasMedical)}) exitWith {
        hint "Need First Aid Kit or Medikit to revive.";
    };

    [_target, _caller] spawn {
        params ["_t", "_c"];
        _c setVariable ["X5_busyReviving", true, false];

        private _reviveAnim = "AinvPknlMstpSlayWrflDnon_medicOther";
        _c playMoveNow _reviveAnim;

        private _endTime = time + X5_PLAYER_REVIVE_TIME;
        while {
            alive _c &&
            {!(_c getVariable ["X5_downed", false])} &&
            {alive _t} &&
            {_t getVariable ["X5_downed", false]} &&
            {(_c distance _t) <= (X5_REVIVE_DISTANCE + 1)} &&
            {time < _endTime}
        } do {
            if ((animationState _c) != _reviveAnim) then {
                _c playMove _reviveAnim;
            };
            hintSilent format ["Reviving %1... (%2s)", name _t, ceil (_endTime - time)];
            sleep 0.25;
        };

        private _animTimeout = time + 2.5;
        waitUntil {
            sleep 0.1;
            isNull _c ||
            {!alive _c} ||
            {(_c getVariable ["X5_downed", false])} ||
            {!((animationState _c) isEqualTo _reviveAnim)} ||
            {time >= _animTimeout}
        };

        hintSilent "";
        _c setVariable ["X5_busyReviving", false, false];

        if (alive _c && {!(_c getVariable ["X5_downed", false])} && {alive _t} && {_t getVariable ["X5_downed", false]} && {(_c distance _t) <= (X5_REVIVE_DISTANCE + 1)}) then {
            [_t, _c] remoteExecCall ["X5_fnc_requestPlayerRevive", 2];
        };
    };
};

// ============================================================
// DRAG / RELEASE
// ============================================================

X5_fnc_requestStartDrag = {
    params ["_target", "_caller"];

    if (
        !isServer ||
        {isNull _target} ||
        {isNull _caller}
    ) exitWith {};

    if (!X5_ENABLE_DRAG) exitWith {};

    if (
        !alive _target ||
        {!alive _caller}
    ) exitWith {};

    if (
        !(_target getVariable [
            "X5_downed",
            false
        ])
    ) exitWith {};

    if (
        _target getVariable [
            "X5_beingDragged",
            false
        ]
    ) exitWith {};

    if (_target isEqualTo _caller) exitWith {};

    if (
        _caller getVariable [
            "X5_downed",
            false
        ]
    ) exitWith {};

    if (
        _caller getVariable [
            "X5_isDragging",
            false
        ]
    ) exitWith {};

    if (
        (_target distance _caller) >
        (X5_DRAG_DISTANCE + 1)
    ) exitWith {};

    if (
        (group _target) !=
        (group _caller)
    ) exitWith {};

    if (
        (isPlayer _target) &&
        {!X5_ALLOW_DRAG_PLAYERS}
    ) exitWith {};

    if (
        (!isPlayer _target) &&
        {!X5_ALLOW_DRAG_AI}
    ) exitWith {};

    private _old =
        _target getVariable [
            "X5_reviver",
            objNull
        ];

    if (
        !isNull _old &&
        {!(_old isEqualTo _caller)}
    ) then {

        _old setVariable [
            "X5_busyReviving",
            false,
            true
        ];

        [_old] call
            X5_fnc_returnToFormation;
    };

    _target setVariable [
        "X5_beingRevived",
        false,
        true
    ];

    _target setVariable [
        "X5_reviver",
        objNull,
        true
    ];

    _target setVariable [
        "X5_beingDragged",
        true,
        true
    ];

    _target setVariable [
        "X5_dragger",
        _caller,
        true
    ];

    _caller setVariable [
        "X5_isDragging",
        true,
        true
    ];

    _caller setVariable [
        "X5_dragTarget",
        _target,
        true
    ];

    [_target, _caller] remoteExecCall [
        "X5_fnc_startDragLocal",
        _caller
    ];
};

X5_fnc_startDragLocal = {
    params ["_target", "_caller"];

    if (
        !hasInterface ||
        {player != _caller}
    ) exitWith {};

    if (isNull _target) exitWith {};

    _target attachTo [
        player,
        [0, 1.1, 0.092]
    ];

    _target setDir 180;

    player playMoveNow
        "AcinPknlMstpSrasWrflDnon";
};

X5_fnc_requestStopDrag = {
    params ["_caller", "_target"];

    if (
        !isServer ||
        {isNull _caller}
    ) exitWith {};

    if (
        !(_caller getVariable [
            "X5_isDragging",
            false
        ])
    ) exitWith {};

    _caller setVariable [
        "X5_isDragging",
        false,
        true
    ];

    _caller setVariable [
        "X5_dragTarget",
        objNull,
        true
    ];

    if (!isNull _target) then {

        _target setVariable [
            "X5_beingDragged",
            false,
            true
        ];

        _target setVariable [
            "X5_dragger",
            objNull,
            true
        ];

        [_target] remoteExecCall [
            "X5_fnc_stopDragLocal",
            _target
        ];
    };

    [_caller] remoteExecCall [
        "X5_fnc_stopDraggingLocal",
        _caller
    ];
};

X5_fnc_stopDragLocal = {
    params ["_target"];

    if (!local _target) exitWith {};

    detach _target;

    _target setUnconscious true;
};

X5_fnc_stopDraggingLocal = {
    params ["_caller"];

    if (!local _caller) exitWith {};

    _caller playMoveNow
        "amovpknlmstpsraswrfldnon";
};

// ============================================================
// CLIENT ACTIONS
// PROXIMITY ON PLAYER FOR STANDING RESCUE / DRAG
// ============================================================

X5_fnc_removePlayerActions = {
    params ["_unit"];

    if (isNull _unit) exitWith {};

    private _ids = missionNamespace getVariable ["X5_playerSelfActionIds", []];
    {
        if (_x >= 0) then {
            _unit removeAction _x;
        };
    } forEach _ids;

    missionNamespace setVariable ["X5_playerSelfActionIds", []];
};

X5_fnc_addPlayerActions = {
    params ["_unit"];

    if (
        !hasInterface ||
        {isNull _unit} ||
        {_unit != player}
    ) exitWith {};

    private _existing = missionNamespace getVariable ["X5_playerSelfActionIds", []];
    if ((count _existing) > 0 && {_unit getVariable ["X5_selfActionsAdded", false]}) exitWith {};

    [_unit] call X5_fnc_removePlayerActions;
    _unit setVariable [
        "X5_selfActionsAdded",
        true,
        false
    ];

    private _ids = [];

    // ====================================================
    // 1. REVIVE NEAREST DOWNED SQUADMATE
    // ====================================================

    private _idRev = _unit addAction [
        "<t color='#4CFF4C'>[X5] Revive Downed Squadmate</t>",

        {
            params ["", "_caller"];

            private _nearest =
                [
                    _caller,
                    X5_REVIVE_DISTANCE
                ] call X5_fnc_findNearestDowned;

            if (!isNull _nearest) then {

                [
                    _nearest,
                    _caller
                ] call X5_fnc_clientStartRevive;
            };
        },

        nil,
        9,
        true,
        true,
        "",

        "X5_ENABLE_PLAYER_REVIVE && {alive _this} && {!(_this getVariable [""X5_downed"", false])} && {!(_this getVariable [""X5_isDragging"", false])} && {!(_this getVariable [""X5_busyReviving"", false])} && {!isNull ([_this, X5_REVIVE_DISTANCE] call X5_fnc_findNearestDowned)}"
    ];
    _ids pushBack _idRev;

    // ====================================================
    // 2. DRAG NEAREST DOWNED SQUADMATE
    // ====================================================

    private _idDrag = _unit addAction [
        "<t color='#FFD24C'>[X5] Drag Downed Squadmate</t>",

        {
            params ["", "_caller"];

            private _nearest =
                [
                    _caller,
                    X5_DRAG_DISTANCE
                ] call X5_fnc_findNearestDowned;

            if (!isNull _nearest) then {

                [
                    _nearest,
                    _caller
                ] remoteExecCall [
                    "X5_fnc_requestStartDrag",
                    2
                ];
            };
        },

        nil,
        8,
        true,
        true,
        "",

        "X5_ENABLE_DRAG && {alive _this} && {!(_this getVariable [""X5_downed"", false])} && {!(_this getVariable [""X5_isDragging"", false])} && {!(_this getVariable [""X5_busyReviving"", false])} && {!isNull ([_this, X5_DRAG_DISTANCE] call X5_fnc_findNearestDowned)}"
    ];
    _ids pushBack _idDrag;

    // ====================================================
    // 3. RELEASE DRAGGED UNIT
    // ====================================================

    private _idRel = _unit addAction [
        "<t color='#FF6B6B'>[X5] Release Dragged Unit</t>",

        {
            params ["", "_caller"];

            if (
                !alive _caller ||
                {!(_caller getVariable [
                    "X5_isDragging",
                    false
                ])}
            ) exitWith {};

            private _dragged =
                _caller getVariable [
                    "X5_dragTarget",
                    objNull
                ];

            if (isNull _dragged) exitWith {};

            [
                _caller,
                _dragged
            ] remoteExecCall [
                "X5_fnc_requestStopDrag",
                2
            ];
        },

        nil,
        8,
        true,
        true,
        "",

        "alive _this && {_this getVariable [""X5_isDragging"", false]}"
    ];
    _ids pushBack _idRel;

    missionNamespace setVariable ["X5_playerSelfActionIds", _ids];
};

// ============================================================
// V6.2.18 - 3D DOWNED MARKER
// Draws only downed friendly units in the player's group.
// ============================================================

if (hasInterface) then {

    if (isNil "X5_draw3DEH") then {

        X5_draw3DEH = addMissionEventHandler [
            "Draw3D",
            {
                if (
                    !X5_ENABLED ||
                    {!X5_ENABLE_3D_DOWNED_ICON} ||
                    {isNull player} ||
                    {!alive player}
                ) exitWith {};

                private _downUnits =
                    (units group player) select {

                        alive _x &&
                        {_x != player} &&
                        {_x getVariable ["X5_downed", false]} &&
                        {(player distance _x) <= X5_3D_ICON_MAX_DIST}
                    };

                {
                    private _dist =
                        player distance _x;

                    private _pos =
                        _x modelToWorldVisual [0, 0, 1.35];

                    private _label =
                        if (_dist <= X5_3D_LABEL_MAX_DIST) then {
                            format [
                                "DOWN: %1 (%2m)",
                                name _x,
                                round _dist
                            ]
                        } else {
                            ""
                        };

                    private _isReviving =
                        _x getVariable ["X5_beingRevived", false];

                    private _color =
                        if (_isReviving) then {
                            [0.3, 1.0, 0.3, 0.95]
                        } else {
                            [1.0, 0.25, 0.25, 0.95]
                        };

                    private _pulse =
                        1.0 + (0.15 * sin (diag_tickTime * 8));

                    drawIcon3D [
                        "\a3\ui_f\data\igui\cfg\revive\overlayicons\u100_ca.paa",
                        _color,
                        _pos,
                        _pulse,
                        _pulse,
                        0,
                        _label,
                        1,
                        0.035,
                        "PuristaBold"
                    ];

                } forEach _downUnits;
            }
        ];
    };
};

// ============================================================
// CLIENT STARTUP / PLAYER LOCALITY
// ============================================================

if (hasInterface) then {

    call X5_fnc_initDownedKeybinds;

    [] spawn {

        waitUntil {
            !isNull player
        };

        private _lastPlayer = objNull;

        while {X5_ENABLED} do {

            if (player != _lastPlayer) then {

                if (!isNull _lastPlayer) then {
                    [_lastPlayer] call X5_fnc_removePlayerActions;
                };

                _lastPlayer = player;

                [player] call
                    X5_fnc_resetVars;

                player setVariable [
                    "X5_handlerAdded",
                    false,
                    false
                ];

                player setVariable [
                    "X5_selfActionsAdded",
                    false,
                    false
                ];

                player setVariable [
                    "X5_hudRunning",
                    false,
                    false
                ];

                [player] call
                    X5_fnc_registerLocalUnit;
            };

            if (alive player) then {

                [player] call
                    X5_fnc_registerLocalUnit;

                [player] call
                    X5_fnc_addPlayerActions;
            };

            sleep 0.5;
        };
    };

    player addEventHandler [
        "Respawn",
        {
            params ["_newUnit", "_oldUnit"];

            if (!isNull _oldUnit) then {
                [_oldUnit] call X5_fnc_removePlayerActions;
                [_oldUnit] call X5_fnc_resetVars;
            };

            [_newUnit] call X5_fnc_resetVars;

            _newUnit setVariable [
                "X5_handlerAdded",
                false,
                false
            ];

            _newUnit setVariable [
                "X5_selfActionsAdded",
                false,
                false
            ];

            _newUnit setVariable [
                "X5_hudRunning",
                false,
                false
            ];

            hintSilent "";
        }
    ];
};

// ============================================================
// SERVER DISPATCHER
// ============================================================

if (isServer) then {

    [] spawn {

        while {X5_ENABLED} do {

            private _groups =
                call X5_fnc_playerGroups;

            {
                private _grp = _x;
                private _units = units _grp;

                // ==================================================
                // REGISTER LOCAL AI HANDLERS
                // ==================================================

                {
                    if (
                        !isPlayer _x &&
                        {local _x} &&
                        {alive _x}
                    ) then {

                        [_x] call
                            X5_fnc_registerLocalUnit;

                        _x allowFleeing 0;
                    };

                } forEach _units;

                // ==================================================
                // BLEEDOUT + AI VOCAL CRIES
                // ==================================================

                {
                    if (
                        alive _x &&
                        {_x getVariable [
                            "X5_downed",
                            false
                        ]}
                    ) then {

                        if (
                            !(_x getVariable [
                                "X5_stabilized",
                                false
                            ])
                        ) then {

                            private _end =
                                _x getVariable [
                                    "X5_bleedoutEnd",
                                    -1
                                ];

                            if (
                                _end > 0 &&
                                {time >= _end}
                            ) then {

                                [_x] call
                                    X5_fnc_killDowned;
                            };
                        };

                        if (
                            X5_ENABLE_DOWNED_CRIES &&
                            {!isPlayer _x} &&
                            {alive _x}
                        ) then {

                            private _nextCry =
                                _x getVariable [
                                    "X5_nextCryTime",
                                    -1
                                ];

                            if (
                                _nextCry > 0 &&
                                {time >= _nextCry}
                            ) then {

                                private _delay =
                                    X5_DOWNED_CRY_MIN_DELAY +
                                    random (
                                        X5_DOWNED_CRY_MAX_DELAY -
                                        X5_DOWNED_CRY_MIN_DELAY
                                    );

                                _x setVariable [
                                    "X5_nextCryTime",
                                    time + _delay,
                                    true
                                ];

                                [_x] call
                                    X5_fnc_playDownedCry;
                            };
                        };
                    };

                } forEach _units;

                // ==================================================
                // CLEAN UP STALE REVIVER LOCKS
                // ==================================================

                {
                    if (
                        alive _x &&
                        {_x getVariable [
                            "X5_downed",
                            false
                        ]} &&
                        {_x getVariable [
                            "X5_beingRevived",
                            false
                        ]}
                    ) then {

                        private _rev =
                            _x getVariable [
                                "X5_reviver",
                                objNull
                            ];

                        if (
                            isNull _rev ||
                            {!alive _rev} ||
                            {_rev getVariable [
                                "X5_downed",
                                false
                            ]}
                        ) then {

                            _x setVariable [
                                "X5_beingRevived",
                                false,
                                true
                            ];

                            _x setVariable [
                                "X5_reviver",
                                objNull,
                                true
                            ];
                        };
                    };

                } forEach _units;

                // ==================================================
                // AI RESCUE DISPATCHER
                // Medic first, then nearest squadmate.
                // ==================================================

                private _downed =
                    _units select {

                        alive _x &&
                        {_x getVariable [
                            "X5_downed",
                            false
                        ]} &&
                        {!(_x getVariable [
                            "X5_beingRevived",
                            false
                        ])} &&
                        {!(_x getVariable [
                            "X5_beingDragged",
                            false
                        ])} &&
                        {time >= (_x getVariable [
                            "X5_rescueCooldownUntil",
                            -1
                        ])}
                    };

                {
                    private _patient = _x;

                    if (
                        isPlayer _patient &&
                        {!X5_ALLOW_AI_REVIVE_PLAYERS}
                    ) then {
                        continue;
                    };

                    if (X5_TACTICAL_RESCUE_ENABLE) then {

                        private _patientThreat =
                            [_patient] call X5_fnc_hasImmediateThreat;

                        private _patientThreatDist =
                            [_patient] call X5_fnc_getNearestThreatDistance;

                        if (
                            _patientThreat &&
                            (_patientThreatDist < X5_TACTICAL_CLOSE_THREAT_RADIUS)
                        ) then {

                            _patient setVariable [
                                "X5_rescueCooldownUntil",
                                time + X5_TACTICAL_RESCUE_COOLDOWN,
                                false
                            ];

                            [
                                format [
                                    "TACTICAL DISPATCH BLOCKED: %1 | THREAT=%2 | DIST=%3",
                                    name _patient,
                                    _patientThreat,
                                    _patientThreatDist
                                ]
                            ] call X5_fnc_debug;

                            continue;
                        };
                    };

                    private _reviver =
                        [_patient] call
                            X5_fnc_findAIReviver;

                    if (!isNull _reviver) then {

                        _reviver setVariable [
                            "X5_busyReviving",
                            true,
                            true
                        ];

                        _patient setVariable [
                            "X5_beingRevived",
                            true,
                            true
                        ];

                        _patient setVariable [
                            "X5_reviver",
                            _reviver,
                            true
                        ];

                        [
                            _reviver,
                            _patient
                        ] spawn
                            X5_fnc_aiReviveTask;

                    } else {

                        [
                            format [
                                "NO AI REVIVER: %1",
                                _patient
                            ]
                        ] call X5_fnc_debug;
                    };

                } forEach _downed;

                // ==================================================
                // AI WOUNDED HEALING
                // Only when nobody in squad is down.
                // ==================================================

                private _anyDowned =
                    (
                        _units findIf {
                            alive _x &&
                            {_x getVariable [
                                "X5_downed",
                                false
                            ]}
                        }
                    ) >= 0;

                if (
                    X5_AI_HEAL_WOUNDED &&
                    {!_anyDowned}
                ) then {

                    private _wounded =
                        _units select {

                            alive _x &&
                            {!(_x getVariable [
                                "X5_downed",
                                false
                            ])} &&
                            {!(_x getVariable [
                                "X5_beingHealed",
                                false
                            ])} &&
                            {
                                (
                                    (isPlayer _x) &&
                                    X5_AI_HEAL_PLAYER
                                ) ||
                                {
                                    (!isPlayer _x) &&
                                    X5_AI_HEAL_AI
                                }
                            } &&
                            {
                                [_x] call
                                    X5_fnc_needsHealing
                            }
                        };

                    {
                        private _patient = _x;

                        private _available =
                            _units select {

                                alive _x &&
                                {!isPlayer _x} &&
                                {local _x} &&
                                {_x != _patient} &&
                                {!(_x getVariable [
                                    "X5_downed",
                                    false
                                ])} &&
                                {!(_x getVariable [
                                    "X5_busyReviving",
                                    false
                                ])} &&
                                {!(_x getVariable [
                                    "X5_busyHealing",
                                    false
                                ])}
                            };

                        private _medics =
                            _available select {
                                [_x] call
                                    X5_fnc_isMedic
                            };

                        private _pool =
                            if (X5_AI_HEAL_ONLY_MEDICS) then {
                                _medics

                            } else {

                                if (
                                    (count _medics) > 0
                                ) then {
                                    _medics
                                } else {
                                    _available
                                };
                            };

                        if ((count _pool) > 0) then {

                            private _sorted = [
                                _pool,
                                [],
                                {_x distance _patient},
                                "ASCEND"
                            ] call BIS_fnc_sortBy;

                            private _healer =
                                _sorted select 0;

                            _healer setVariable [
                                "X5_busyHealing",
                                true,
                                true
                            ];

                            _patient setVariable [
                                "X5_beingHealed",
                                true,
                                true
                            ];

                            _patient setVariable [
                                "X5_healer",
                                _healer,
                                true
                            ];

                            [
                                _healer,
                                _patient
                            ] spawn
                                X5_fnc_aiHealTask;
                        };

                    } forEach _wounded;
                };

            } forEach _groups;

            sleep X5_SCAN_INTERVAL;
        };
    };
};

// ============================================================
// INITIALIZED
// ============================================================

[
    "X5 AI Medic V6.2.18 initialized."
] call X5_fnc_debug;
/ *
    X5 AI Medic Mod Loader
    Loads the existing X5 AI Medic framework from the addon.

    The original framework is kept as a single SQF source file for now
    so behavior remains identical to the Mission version.
* /

call compileFinal preprocessFileLineNumbers "\X5_AI_Medic\X5_AI_Medic.sqf";

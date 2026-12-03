class CfgPatches
{
    class X5_AI_Medic
    {
        name = "X5 AI Medic";
        author = "X5 Industries";
        requiredVersion = 2.18;
        requiredAddons[] = {"A3_Characters_F"};
        units[] = {};
        weapons[] = {};
    };
};

class CfgFunctions
{
    class X5
    {
        class AI_Medic
        {
            file = "\X5_AI_Medic\functions";
            class init
            {
                preInit = 1;
                postInit = 0;
            };
        };
    };
};

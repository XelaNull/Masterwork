-- DomesdayBridge compatibility contracts: what each feature needs from the game, and a read-only check of it.
--
-- Why: a game update can rename a class, a field, a function, a data-table row, or renumber an enum. A feature
-- that relies on the old name then either errors every tick or, worse, quietly does the wrong thing (a task
-- number that now means something else). The core (commands.lua) runs check() for every feature once per game
-- run and again for each newly loaded game; a feature with something MISSING from its `need` list is not ticked
-- and is reported as "switched off" with the reason, on the editor's Mod page and in io/compat_log.txt.
-- The player can force a feature on anyway: setting compat.FORCE_ON_<feature> = true (Mod page, Tuning).
--
-- The check only READS: StaticFindObject, a class's or struct's own field list (ForEachProperty), a function's
-- parameter list, an enum's names, DataTable:FindRow and the length of a row's lists, and the asset registry to
-- tell "not loaded yet" from "gone". It keeps no game object after it returns.
--
-- A contract:
--   need = { ... }   anything missing switches the feature off
--   nice = { ... }   anything missing is only a warning (display extras, debug commands, things with a fallback)
-- each of them may hold:
--   classes = { [classPath] = { props = { "field", "Data.bType", "Tasks[].Type" }, fns = { "name", { "name", params = { "a", "b" } } } } }
--             "/Script/..." classes always exist when the game is up; a "/Game/..._C" blueprint class (a screen) is
--             only checked once the game has loaded it; until then it is "pending", unless its package is gone.
--   structs = { [structPath] = { "field", ... } }
--   enums   = { [enumPath] = { [number] = "Name", ... } }        the numbers the feature has written into its code
--   tables  = { [tablePath] = { fields = { ... }, rows = { [rowName] = { lists = { field = minEntries }, first = { field = "value" } } } } }
--             a row may also hold counts = { field = exactEntries }: the list has exactly that many entries.
--             foreign = "upgrades table" on a table: the rows named are the game's OWN, as we read them live. A
--             misfit then says nothing of this mod: it is the sign of another mod's pak that replaced the whole
--             table (the "game_tables" contract below). Whatever is wrong with the table is ONE warning, "Another
--             mod has replaced the game's upgrades table; ...", wherever it is written, and never switches anything
--             off; a table that is not found is only "pending".
--   custom  ={ { what = "plain words", fn = function() return true | false | nil end } }   (nil = cannot tell yet)
--   native  = { "group id", ... }     the plugin's groups at the native service (domesday_native.lua). Always a
--             `nice` matter, wherever it is written: a native part that is not available is a warning with the
--             group's own line, and never switches anything off. Put there by registerNative (below), not by hand.
-- Field paths: "a.b" goes into a struct field, "a[].b" into the structs of a list.

local M = { version = 1 }

local ML = "/Script/ManorLords."
local DATA = "/Game/NotStronghold/Data/"
local TR = "/Game/Translation/HoodedHorse/"
local INV = "/Game/ManorLords/UI/Widgets/Widgets_Inventory/"

local UNIT, BUILDING, REGION, PAWN, ENGINE = ML .. "SMUnit", ML .. "SMBuildingMaster", ML .. "Region", ML .. "PawnCPP", ML .. "RTSMultiEngineCPP"
local CLOCK, SQUADS = ML .. "TemporalComponent", ML .. "SquadComponent"

local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }

-- ETaskType numbers that mean "at work" in workshop_expertise (WALK_TASKS) and their names in 0.8.117
local WORK_TASKS = {
    [3] = "TreeChopping", [4] = "PickupGoods", [5] = "GetPlough", [6] = "ReturnToFarm", [7] = "GetAnimal", [10] = "OxPlowing",
    [11] = "Sowing", [12] = "HarvestingGrain", [18] = "Hunting", [20] = "GetResourceFromOtherUnit", [22] = "MovingItemBetweenBuilding",
    [23] = "Gathering", [25] = "Crafting", [27] = "Mine", [28] = "LoadResourceOntoUnit", [29] = "Assemble", [31] = "GatherHerbs",
    [33] = "Trade", [40] = "BringUnitToBuilding", [42] = "BuyAtTradepoint", [46] = "PloughManual", [47] = "DropResource",
    [48] = "UseFurnace", [56] = "PlantOrTrap", [57] = "PlantTree", [58] = "GrabLootOrDismantle", [60] = "CollectStock",
    [61] = "TradeStock", [62] = "FlattenGround", [63] = "MuleTrade_Interregion", [65] = "DeepMine", [66] = "TendToTree", [67] = "HoneyHunt",
}
local FAMILY_ROLES = { [0] = "Husband", [1] = "Wife", [2] = "Son", [3] = "Daughter" }

-- ---------------------------------------------------------------- the contracts
M.contracts = {}

-- the core's own retinue experience and shared stat applier (Bridge.retinueTick); switching it off stops the
-- experience ledger and every stat change made through Bridge.setStatMod
M.contracts.retinue = {
    about = "retinue experience and the shared stat changes",
    need = {
        classes = {
            [SQUADS] = { fns = { "GetSquad" } },
            [REGION] = { props = { "retinueSquadID.Value" } },
            [UNIT] = { props = { "combatExperience", "DisplayName", "dead", "assignedUnitRole", "currentUnitRole",
                "att", "def", "block", "charge", "rangedAtt", "armorPierce" } },
        },
        structs = { [ML .. "Squad"] = { "unitArr" } },
        enums = { [ML .. "EUnitRole"] = { [4] = "Retainer" } },
    },
    nice = { classes = { [UNIT] = { props = { "meleeTraining", "archeryTraining" } } } },
}

-- the core's "records follow the save" (report only: the core never switches it off, it has its own fallbacks)
M.contracts.records = {
    about = "records that follow the save",
    reportOnly = true,
    need = {
        classes = {
            [PAWN] = { fns = { { "requestSaveFile", params = { "SlotName", "saveName" } } } },
            [ML .. "MLGameInstance"] = { props = { "savefileToLoad" } },
            [CLOCK] = { props = { "daysTotal", "day", "Year" } },
            [UNIT] = { props = { "DisplayName", "workerFamilyID" } },
        },
    },
}

M.contracts.workshop_expertise = {
    about = "workers' expertise",
    need = {
        classes = {
            [BUILDING] = { props = { "ExpertiseComponent", "Data.bType", "Data.constructed", "sleep", "Extensions[].Type", "artisanJob",
                "Region", "assignedFamilyIDs", "occupantFamilyIDs", "ownerPawn", "ProductionTrackerComponent", "unitCache_craftingTasks" },
                fns = { "getJobType", { "addToInventory", params = { "Good" } } } },
            [ML .. "ExpertiseComponent"] = { fns = { "GetExpertise" } },
            [ML .. "ProductionTrackerComponent"] = { props = { "DateCreated" }, fns = { "ageOfBuildingInDays", "getGoodsProducedOver" } },
            [REGION] = { props = { "workerFamilies[].familyMembers", "workerFamilies[].assignedTo", "workerFamilies[].familyHome", "ownerPawn" } },
            [UNIT] = { props = { "dead", "DisplayName", "UniqueID", "Tasks[].Type", "targetRepetitions", "repetitions", "Speed", "assignedUnitRole" } },
            [CLOCK] = { props = { "daysTotal" } },
            [ENGINE] = { fns = { "getGameTimeAdjusted" } },
        },
        structs = { [ML .. "Good"] = { "Type", "amt" } },
        enums = { [ML .. "ETaskType"] = WORK_TASKS, [ML .. "EUnitRole"] = FAMILY_ROLES },
        tables = {
            [DATA .. "buildingStats.buildingStats"] = { fields = { "isWork", "DisplayName" } },
            [DATA .. "DT_Items.DT_Items"] = { fields = { "Resources[].Type", "craftingOutput[].Type", "craftingOutput[].amt" } },
        },
    },
    nice = {
        classes = {
            [BUILDING] = { fns = { "GetTotalProductivityValueInPercents", "GetSummedYieldModifierValue" } },
            [UNIT] = { props = { "Tasks[].resourceType" } },
            [INV .. "Inventory.Inventory_C"] = { props = { "building", "regionName" }, fns = { "InitFromBuilding", "UpdateInventory" } },
            [INV .. "Production/ActiveProductionModifiersTooltip.ActiveProductionModifiersTooltip_C"] = { fns = { "UpdateProductionModifiers" } },
            [INV .. "Production/ActiveYieldModifiersTooltip.ActiveYieldModifiersTooltip_C"] = { fns = { "UpdateYieldModifiers" } },
            [INV .. "W_InventoryTab_People.W_InventoryTab_People_C"] = { props = { "building", "PeopleList_VB", "PeopleListScrollBox", "PeopleSection_VB" }, fns = { "RebuildPeopleList" } },
            ["/Game/UI/Inventory/Lists/FamilyEntry.FamilyEntry_C"] = { props = { "JobText", "workerFamilyID", "FamilyList" }, fns = { "Update" } },
            [INV .. "Production/YieldModifierEntryWidget.YieldModifierEntryWidget_C"] = { props = { "modifierName", "ModifierEffect", "ModifierValue", "ModifierType", "Colon", "Type" },
                fns = { { "InitEntry", params = { "InType", "InModifierIcon", "InModifierName", "InModifierEffect", "inModifierValue", "DisplayAsInt" } } } },
        },
        enums = { [ML .. "EItemType"] = { [133] = "spears", [163] = "gambesons", [164] = "mail_armor", [177] = "weapons_sidearms", [178] = "weapons_polearms",
            [205] = "warbows", [206] = "crossbows", [270] = "shields_small", [271] = "shields_large", [273] = "militia_helmets_resource",
            [274] = "townguard_weapon", [278] = "retinue_sidearms", [285] = "helmets_militia_tier0", [293] = "PlateArmor", [312] = "banner_carrier_sword" } },
    },
}

M.contracts.quirks = {
    about = "retainers' quirks",
    need = {
        classes = { [UNIT] = { props = { "dead", "DisplayName", "quirks" } } },
        tables = { [DATA .. "DT_Quirks.DT_Quirks"] = {} },
    },
    nice = {
        tables = {
            [DATA .. "DT_Quirks.DT_Quirks"] = { rows = (function()
                local t = {}
                for _, q in ipairs({ "falcon", "afraid_horses", "relic", "devout", "musician", "gambler", "bookmaker", "scarred", "in_love", "clean",
                    "vegetarian", "monk", "scholar", "animal_lover", "prankster", "joker", "thinker", "polyglot", "berserker", "twin",
                    "poet", "pagan", "keen_eye", "thief", "charmer", "drunkard", "coward", "prosthetic", "chess", "philosopher",
                    "glutton", "mute", "wanderer", "healer", "storyteller", "prophet", "artist", "sinner", "miracle", "betrayer",
                    "veteran", "bastard", "foreigner", "arrogant", "peasant", "bandit", "mercenary", "chivalrious", "pilgrim", "hunter",
                    "smith", "engineer", "brewer" }) do t[q] = {} end
                return t
            end)() },
            [TR .. "DT_Translation_Quirks.DT_Translation_Quirks"] = { fields = { "en_US" } },
        },
    },
}

M.contracts.training = {
    about = "retinue training",
    need = {
        classes = {
            [UNIT] = { props = { "masterPtr", "dead", "meleeTraining", "archeryTraining", "combatExperience", "DisplayName", "rangedAtt" } },
            [ENGINE] = { fns = { "getDaysTotal" } },
        },
    },
    nice = {
        classes = { [SQUADS] = { fns = { "GetSquad" } }, [REGION] = { props = { "retinueSquadID.Value" } } },
        structs = { [ML .. "Squad"] = { "unitArr" } },
    },
}

M.contracts.retinue_ui = {
    about = "the retinue screen",
    need = {
        classes = {
            ["/Game/UI/Army/retinueEditor.retinueEditor_C"] = {
                props = { "squadID.Value", "selectedRetainer", "txt_expertise", "txt_foesDefeated", "TextBlock_596", "ProgressBar_73",
                    "skillTier", "skillTier_1", "skillTier_2", "skillTier_3",
                    "retinueSkill", "retinueSkill_1", "retinueSkill_2", "retinueSkill_3", "retinueSkill_4", "retinueSkill_5", "retinueSkill_6", "retinueSkill_7",
                    "retinueSkill_8", "retinueSkill_9", "retinueSkill_10", "retinueSkill_11", "retinueSkill_12", "retinueSkill_13", "retinueSkill_14", "retinueSkill_15" },
                fns = { "updateExpertise" } },
            [UNIT] = { props = { "DisplayName", "combatExperience" } },
        },
    },
    nice = {
        classes = {
            ["/Game/UI/Army/retinueEditor.retinueEditor_C"] = { fns = { "Open", "setSelectedRetainer", "resetSelectedRetainer", "populateRetainerGrid", "TranslateText" } },
            [SQUADS] = { fns = { "GetSquad" } },
        },
        structs = { [ML .. "Squad"] = { "killTimes" } },
    },
}

M.contracts.buildings_wip = {
    about = "unfinished buildings",
    need = {
        classes = { ["/Script/AssetRegistry.AssetRegistryHelpers"] = { fns = { "GetAssetRegistry" } } },
        tables = {
            [DATA .. "buildingStats.buildingStats"] = {
                fields = { "BlueprintPath", "constructionGoods", "constructionCost", "workerTypes", "isWork", "job", "buildingFunction",
                    "averageProduction", "averageConsumption", "bWorkInProgress", "bVisibleInUi" },
                rows = { ["102"] = {}, ["103"] = {}, ["473"] = {}, ["28"] = {} } },
            [DATA .. "DT_Items.DT_Items"] = { fields = { "Resources", "craftingTool", "tradeable" } },
            [DATA .. "DT_Upgrades.DT_Upgrades"] = { fields = { "cost" } },
            [TR .. "DT_Translation_BuildingNames.DT_Translation_BuildingNames"] = { fields = { "en_US" } },
            [TR .. "DT_Translation_BuildingDescriptions.DT_Translation_BuildingDescriptions"] = { fields = { "en_US" } },
            [TR .. "DT_Translation_Jobs.DT_Translation_Jobs"] = { fields = { "en_US" } },
        },
        enums = {
            [ML .. "EBuildingType"] = { [28] = "Tannery", [102] = "FirewoodCart", [103] = "FoodCart", [473] = "Dyer" },
            [ML .. "EBuildingFunction"] = { [3] = "Stall" },
        },
    },
    nice = { tables = { [TR .. "DT_Translation_Items.DT_Translation_Items"] = { fields = { "en_US" } } } },
}

-- report only (its tick does nothing); a failure just says its report is out of date
M.contracts.frontier = {
    about = "the frontier report",
    reportOnly = true,
    need = {
        classes = {
            [SQUADS] = { fns = { "IsValidSquad", "GetSquad" } },
            [REGION] = { props = { "retinueSquadID.Value", "policiesSigned" }, fns = { "getAllAvailablePolicies", "getMaxPolicies" } },
            [UNIT] = { props = { "dead", "equipmentOnRally.bodyType" } },
        },
        structs = { [ML .. "Squad"] = { "unitType", "maxSize" } },
        enums = {
            [ML .. "ESkillType"] = { [14] = "Encamp", [15] = "AttackGates", [16] = "BuildSiegeCamp", [19] = "Raiding" },
            [ML .. "EItemType"] = { [293] = "PlateArmor" },
        },
    },
}

M.contracts.stewardship = {
    about = "hunting and fishing",
    need = {
        classes = {
            -- (2026-12-13, version 3 of the plugin) nobody is paused any more: setSleep is out. The plugin keeps the
            -- game's own reserve through the region's four limit calls, all four run in play that day
            [BUILDING] = { props = { "ownerPawn", "Region", "sleep", "numActiveWorkerFamilies", "Data.constructed" },
                fns = { "getJobType" } },
            [REGION] = { props = { "regionName" }, fns = {
                { "getCraftingConsumptionLimit", params = { "producedGoodType", "goodType" } },
                { "isCraftingConsumptionLimited", params = { "producedGoodType", "goodType" } },
                { "setCraftingConsumptionLimit", params = { "producedGoodType", "goodType", "newLimit" } },
                { "setCraftingConsumptionUnlimited", params = { "producedGoodType", "goodType" } } } },
            [ML .. "Resource"] = { props = { "Region", "amt", "capacity" } },
            [SQUADS] = { fns = { "IsValidSquad", "GetSquad", "GetSquadUnitCount" } },
        },
        structs = { [ML .. "Squad"] = { "squadType", "originRegion", "maxSize" } },
        enums = {
            [ML .. "EJobType"] = { [3] = "Hunter", [66] = "Fisherman" },
            [ML .. "ESquadType"] = { [5] = "Wildlife" },
            -- the goods and the two "limit" keys the reserve is kept under
            [ML .. "EItemType"] = { [9] = "Pelts", [30] = "fish", [32] = "Eel", [318] = "hunting_limit", [319] = "fishing_limit", [330] = "SmallGame" },
        },
    },
    nice = {
        classes = { [CLOCK] = { props = { "Year", "day", "daysTotal", "isDrought" } }, [ML .. "ExpertiseComponent"] = { fns = { "GetExpertise" } } },
    },
}

M.contracts.service_record = {
    about = "retainers' service records",
    need = {
        classes = {
            [CLOCK] = { props = { "daysTotal", "Year", "day" } },
            [REGION] = { props = { "retinueSquadID.Value" } },
            [SQUADS] = { fns = { "GetSquad" } },
            [UNIT] = { props = { "dead", "DisplayName", "combatExperience", "fightingStance", "morale", "assignedSquadID.Value", "quirks" } },
            [ENGINE] = { fns = { "getGameTimeAdjusted" } },
        },
        structs = { [ML .. "Squad"] = { "isEngaged", "engagementPercentage", "killTimes", "deathTimes", "unitArr" } },
        tables = { [DATA .. "DT_Quirks.DT_Quirks"] = { fields = { "conflictingQuirks" }, rows = { coward = {}, scarred = {}, veteran = {}, chess = {} } } },
    },
}

M.contracts.retinue_skills = {
    about = "retinue skills",
    need = {
        classes = {
            [REGION] = { props = { "retinueSquadID.Value" } },
            [SQUADS] = { fns = { "GetSquad" } },
            [UNIT] = { props = { "dead", "combatExperience", "assignedSquadID.Value", "att", "def", "block", "charge", "armorPierce" } },
        },
        structs = { [ML .. "Squad"] = { "unitArr" } },
    },
    nice = { structs = { [ML .. "Squad"] = { "isEngaged", "rallied", "rallyingStatus" } } },
}

M.contracts.animal_handling = {
    about = "ox driving",
    need = {
        classes = {
            [BUILDING] = { props = { "Data.bType", "ownerPawn", "Region", "oxen", "assignedFamilyIDs" } },
            [REGION] = { props = { "ownerPawn", "regionName", "workerFamilies[].familyMembers" } },
            [CLOCK] = { props = { "daysTotal", "Year" } },
            [UNIT] = { props = { "dead", "Tasks[].Type", "Tasks[].targetUnit", "currentUnitRole", "assignedUnitRole", "DisplayName", "Speed", "workerFamilyID" } },
        },
        enums = {
            [ML .. "ETaskType"] = { [5] = "GetPlough", [6] = "ReturnToFarm", [7] = "GetAnimal", [10] = "OxPlowing", [40] = "BringUnitToBuilding", [41] = "Follow", [64] = "MakeFollow" },
            [ML .. "EBuildingType"] = { [69] = "Farmhouse" },
            [ML .. "EUnitRole"] = { [0] = "Husband", [1] = "Wife", [2] = "Son", [3] = "Daughter", [12] = "Ox" },
        },
    },
    nice = {
        classes = {
            [CLOCK] = { props = { "masterPtr" } },
            [ENGINE] = { props = { "gameSpeed" } },
            [UNIT] = { props = { "realPos", "realSpeed", "repetitions", "targetRepetitions", "Tasks[].targetBuilding" } },
            [BUILDING] = { props = { "field_numUnplowed", "field_ploughingPerc" } },
        },
    },
}

M.contracts.popups = {
    about = "the royal tax message",
    need = {
        classes = {
            ["/Game/UI/Elements/popupMessageWidget.popupMessageWidget_C"] = { props = { "messageType", "closing", "graphic", "messageTxt" }, fns = { "Construct" } },
            [CLOCK] = { props = { "daysTotal" } },
        },
        tables = { ["/Game/UWG/Events/DT_Popups.DT_Popups"] = { rows = { cold = {}, hunger = {} } } },
    },
    nice = {
        classes = {
            ["/Game/UI/Elements/popupMessageWidget.popupMessageWidget_C"] = { fns = { "BndEvt__popupMessageWidget_Button_Accept_K2Node_ComponentBoundEvent_0_OnButtonReleasedEvent__DelegateSignature" } },
            [PAWN] = { props = { "predictedRoyalTaxes" } },
            -- the "A New Message" scrolls kept readable (one on show, with the count); the royal tax part does not need them
            ["/Game/UI/Elements/questMessageElaborate.questMessageElaborate_C"] = { props = { "numMsgs_txt", "Quest" },
                fns = { "Construct", "BndEvt__scrollButton_K2Node_ComponentBoundEvent_0_OnButtonReleasedEvent__DelegateSignature" } },
            ["/Game/UI/HUD/MainUICPP.MainUICPP_C"] = { props = { "questMsg_Grid" } },
        },
    },
}

M.contracts.farm_fields = {
    about = "farmhouse fields",
    need = {
        classes = {
            [BUILDING] = { props = { "Data.bType", "ownerPawn", "Region", "Data.constructed", "numActiveWorkerFamilies", "sleep",
                "workAreaCenter", "workAreaLimited", "workAreaRange", "workAreaRangeSq", "FieldPoints", "unitCache_farmingTasks" },
                fns = { { "setWorkArea", params = { "Center", "range" } }, "resetWorkArea", "GetFieldSizeInMorgen",
                    "GetCurrentFieldActivityFilteredByCompletion", "getCropType" } },
            [REGION] = { props = { "regionName" } },
            [ENGINE] = { props = { "fieldArr" } },
            [CLOCK] = { props = { "daysTotal" } },
        },
        tables = { [DATA .. "buildingStats.buildingStats"] = { fields = { "job", "isWork" } } },
        enums = {
            [ML .. "EJobType"] = { [42] = "Farmer" },
            [ML .. "EFieldActivity"] = { [0] = "None", [1] = "Plowing", [2] = "Sowing", [3] = "Harvesting", [4] = "Fertilizing", [5] = "Growing", [6] = "Transporting", [7] = "PlowOrSow" },
        },
    },
    nice = {
        classes = {
            [UNIT] = { fns = { "getWorkplace" } },
            [INV .. "W_InventoryTab_WorkArea.W_InventoryTab_WorkArea_C"] = { props = { "building", "WorkAreaText" }, fns = { "updateWorkAreaLabel" } },
            [INV .. "W_InventoryTab_People.W_InventoryTab_People_C"] = { props = { "building", "PeopleSection_VB" }, fns = { "RebuildPeopleList" } },
            [INV .. "Production/YieldModifierEntryWidget.YieldModifierEntryWidget_C"] = { props = { "modifierName", "ModifierEffect", "ModifierValue", "ModifierType", "Colon", "Type" },
                fns = { { "InitEntry", params = { "InType", "InModifierIcon", "InModifierName", "InModifierEffect", "inModifierValue", "DisplayAsInt" } } } },
        },
        enums = { [ML .. "ECropType"] = { [0] = "None", [1] = "Wheat", [2] = "Flax", [3] = "Barley", [7] = "Rye", [15] = "Oats" } },
    },
}

M.contracts.keys = {
    about = "the stand-in key for ALT",
    need = {
        classes = {
            ["/Script/Engine.InputSettings"] = { props = { "ActionMappings", "AxisMappings" }, fns = { "AddActionMapping", "AddAxisMapping", "ForceRebuildKeymaps" } },
            ["/Script/Engine.KismetInputLibrary"] = { fns = { "Key_IsValid", "Key_IsKeyboardKey" } },
            ["/Script/AutoSettingsInput.InputMappingManager"] = { fns = { "InitializePlayerInputOverridesStatic" } },
        },
        structs = {
            ["/Script/Engine.InputActionKeyMapping"] = { "ActionName", "Key.KeyName", "bShift", "bCtrl", "bAlt", "bCmd" },
            ["/Script/Engine.InputAxisKeyMapping"] = { "AxisName", "Key.KeyName", "scale" },
        },
        custom = {
            { what = "the game's key action \"Alt\"", fn = function()
                local s = StaticFindObject("/Script/Engine.Default__InputSettings")
                if not (s and s:IsValid()) then return false end
                local found = false
                s.ActionMappings:ForEach(function(_, e) if not found and e:get().ActionName:ToString() == "Alt" then found = true end end)
                return found
            end },
        },
    },
    nice = {
        classes = {
            ["/Script/Engine.InputSettings"] = { fns = { "RemoveActionMapping", "RemoveAxisMapping" } },
            ["/Script/Engine.KismetInputLibrary"] = { fns = { "Key_IsModifierKey" } },
            ["/Script/AutoSettingsInput.InputMappingManager"] = { fns = { "GetPlayerActionMappings" } },
        },
    },
}

M.contracts.diplomacy = {
    about = "letters from lords",
    need = {
        classes = {
            [PAWN] = { props = { "isAI", "lordsName", "traits", "silver", "influence", "InBox[].sender", "InBox[].paras", "InBox[].Guid", "InBox[].daySent" },
                fns = { "getRelationsWith", "changeRelations", { "changeRelationTags", params = { "pawnB", "addTags", "removeTags" } }, "changeSilver",
                    { "sendLetter", params = { "recipient", "Letter" } } } },
            [ENGINE] = { fns = { { "getRelationTags", params = { "pawnA", "pawnB", "relationTags" } } } },
            [CLOCK] = { props = { "daysTotal" } },
        },
        enums = { [ML .. "EParaPick"] = { [0] = "None" } },
        tables = {
            [DATA .. "DT_Para.DT_Para"] = {
                fields = { "ID", "Text", "useOnlyOnce", "numTextVariations", "requiredSenderQuest", "forbiddenSenderQuest", "requiredRecipientQuest",
                    "forbiddenRecipientQuest", "forceResponse", "forceResponse_autoResponse", "minRelationship", "maxRelationship", "Category",
                    "cost", "relations", "paraPick", "requiredTags", "forbiddenTags", "addTagsWhenSent" },
                rows = {
                    need_silver = { lists = { requiredTags = 1, forbiddenTags = 2, addTagsWhenSent = 1 }, first = { forbiddenTags = "at_war" } },
                    peace_offer_fulfill = {},
                } },
            [TR .. "DT_Translation_Diplomacy.DT_Translation_Diplomacy"] = { fields = LANGS, rows = { peace_offer = {} } },
        },
    },
    nice = {
        classes = {
            -- the letter screen's "Current relations" row (SHOW_RELATIONS); letters are read and answered without it
            ["/Game/UI/Diplomacy/letterCreator.letterCreator_C"] = { props = { "recipientPawn", "relations_txt" }, fns = { "setRecipient", "updateAvailableParagraphs" } },
        },
        tables = {
            [DATA .. "DT_Para.DT_Para"] = { rows = { peace_silver_offer_refuse = {}, threat_silver = {} } },
            ["/Game/Translation/HoodedHorse/CombinedDataTables/CDT_CombinedEvents.CDT_CombinedEvents"] = { rows = { peace_offer = {} } },
        },
    },
}

-- weather: the sky's fields and the levers. `need` is what every calamity uses from day one (reading the weather,
-- pausing a workplace, walking pace, a store's goods); `nice` holds the levers that wait for their test steps, each
-- of which a calamity can do without.
M.contracts.weather = {
    about = "extreme weather",
    need = {
        classes = {
            [CLOCK] = { props = { "daysTotal", "day", "month", "Year", "raining", "targetRaining", "snowing", "targetSnowing", "cloudiness",
                "targetCloudiness", "wind", "windTarget", "rainMeter", "isDrought", "TemperatureCurve" }, fns = { "getTotalDaysAndHours" } },
            [BUILDING] = { props = { "ownerPawn", "Data.bType", "Data.constructed", "sleep", "numActiveWorkerFamilies", "Region", "onFire",
                "field_numSown", "Field_PlantedAvgGrowth", "Inventory[].Type", "Inventory[].amt" },
                fns = { { "setSleep", params = { "newSleep" } }, "canSleep", "getCropType", { "addToInventory", params = { "Good" } } } },
            [REGION] = { props = { "ownerPawn", "workerFamilies[].familyMembers" }, fns = { "getNumTotalPopulation", "getStockOfGood" } },
            [UNIT] = { props = { "dead", "DisplayName", "Speed", "currentUnitRole", "assignedUnitRole", "Tasks[].Type", "workerFamilyID", "Home" } },
        },
        structs = { [ML .. "Good"] = { "Type", "amt" } },
        tables = { [DATA .. "buildingStats.buildingStats"] = { fields = { "flammable" } } },
        enums = {
            [ML .. "EBuildingType"] = { [3] = "BurgagePlot_Lv1", [4] = "LoggingCamp", [5] = "Field", [14] = "HuntingCamp", [21] = "Well_Lv1", [69] = "Farmhouse",
                [72] = "Storehouse_Lv1", [80] = "Granary_Lv1", [89] = "WoodcuttersLodge", [98] = "Manor_Palace_Lv1", [99] = "Storehouse_Lv2", [114] = "Well_Lv2" },
            [ML .. "ETaskType"] = { [3] = "TreeChopping", [12] = "HarvestingGrain", [22] = "MovingItemBetweenBuilding", [30] = "Lazy", [53] = "Garrison" },
            [ML .. "EUnitRole"] = { [0] = "Husband", [1] = "Wife", [4] = "Retainer", [5] = "Soldier" },
            [ML .. "EItemType"] = { [216] = "Firewood" },
        },
    },
    nice = {
        classes = {
            [CLOCK] = { props = { "snowTarget", "droughtLevel" }, fns = { "spawnThunder" } },
            [BUILDING] = { props = { "fireAmt" }, fns = { "StartFire", "collapseBuilding", { "demolish", params = { "refund" } }, { "eraseCrops", params = { "erasePlowing" } }, "GetFieldSizeInMorgen" } },
            [REGION] = { fns = { { "consumeGood", params = { "goodType", "goodAmt", "preferredBulding", "scramble", "respectReservation", "bRedistributeMarketSupply" } } } },
            [UNIT] = { props = { "UniqueID" }, fns = { "just_die", { "setTask", params = { "newTask" } } } },
            [PAWN] = { props = { "log[].Tag", "log[].LogText" }, fns = { { "addLog", params = { "Tag", "Text", "descr", "opensMenu", "Pos", "Actor" } } } },
            [ML .. "MLGameInstance"] = { props = { "gameSetup.currentGameSetup.weatherDamage" } },
        },
        structs = { [ML .. "Task"] = { "Type", "TargetLocation.Pos", "finalLocation", "targetEntityLocation", "targetBuilding", "finalBuilding", "ID" } },
        tables = {
            [DATA .. "DT_Items.DT_Items"] = { fields = { "spoilageRate" } },
            [TR .. "DT_Translation_LogEntries.DT_Translation_LogEntries"] = { fields = { "en_US" }, rows = { fire_started = {} } },
            ["/Game/Translation/HoodedHorse/CombinedDataTables/CDT_AllMenus_Resources_Logs.CDT_AllMenus_Resources_Logs"] = { rows = { fire_started = {} } },
        },
    },
}

M.contracts.events = {
    about = "village events",
    need = {
        classes = {
            [PAWN] = { props = { "isAI", "traits", "silver", "influence", "kingsFavour", "proposedQuests[].Name", "quests[].Name", "quests[].status" },
                fns = { "changeSilver", "changeRelations", { "refuseQuest", params = { "Quest" } } } },
            [REGION] = { props = { "ownerPawn", "regionalWealth" }, fns = { "getNumTotalPopulation" } },
            [CLOCK] = { props = { "daysTotal", "month" } },
            [ENGINE] = { props = { "questDirector" } },
            [ML .. "Director"] = { fns = { { "startQuestFromPreset", params = { "questTag", "questPawn", "extraRewards", "questRegion", "askFirst", "daysLeftOverride" } } } },
            [BUILDING] = { fns = { { "addToInventory", params = { "Good" } } } },
        },
        structs = { [ML .. "Good"] = { "Type", "amt" } },
        enums = {
            [ML .. "EQuestStatus"] = { [2] = "Completed" },
            [ML .. "EStorageType"] = { [2] = "Pantry" },
            [ML .. "EBuildingType"] = { [68] = "Granary_Lv2", [72] = "Storehouse_Lv1", [80] = "Granary_Lv1", [99] = "Storehouse_Lv2" },
            [ML .. "EItemType"] = { [6] = "Irontools", [9] = "Pelts", [12] = "Cloth_Linen", [17] = "planks", [18] = "Herbs", [28] = "Ale",
                [141] = "Honey", [172] = "WheatBread", [177] = "weapons_sidearms", [216] = "Firewood", [330] = "SmallGame", [335] = "Beef" },
        },
        tables = {
            [DATA .. "DT_Quests.DT_Quests"] = {
                fields = { "Name", "descr", "hidden", "choices", "customAcceptTriggers", "customRefuseTriggers", "status" },
                rows = { restoring_the_peace_storyonly = { lists = { choices = 2 } }, weapons_delivery_complete = { lists = { choices = 1 } } } },
            [TR .. "DT_Translation_Events_Common.DT_Translation_Events_Common"] = { fields = LANGS, rows = { spoils_of_war = {} } },
        },
    },
    nice = {
        classes = {
            [PAWN] = { fns = { { "acceptQuest", params = { "Quest" } } } },
            -- (the Deadwood rescue too: its pause, its timber, and the walk to the woods; a missing part loses only that part)
            [BUILDING] = { props = { "ownerPawn", "Data.bType", "Data.constructed", "Region", "sleep", "numActiveWorkerFamilies", "Inventory" },
                fns = { "setSleep", "canSleep" } },   -- (K2_GetActorLocation is the engine's own, on every actor)
            [REGION] = { props = { "regionalFoliage" }, fns = { "getStockOfGood", "getPriceOfGood" } },
            [ML .. "SMUnit"] = { props = { "Tasks", "Home", "realPos", "assignedUnitRole", "dead", "Inventory" }, fns = { "setTask" } },
            ["/Game/UI/Elements/MessageFullscreen.MessageFullscreen_C"] = { props = { "Quest.Name", "Button_Accept", "Button_Decline", "choiceA", "choiceB",
                "MD_NaviAutoButton_Accept", "MD_NaviAutoButton_Decline", "timeLeft_HB" }, fns = { "Construct" } },
        },
        structs = { [ML .. "Task"] = { "Type", "TargetLocation", "finalLocation", "targetEntityLocation", "targetBuilding", "ID" } },
        tables = { [DATA .. "DT_Items.DT_Items"] = { fields = { "storageType" } },
                   [DATA .. "buildingStats.buildingStats"] = { fields = { "constructionGoods" } } },
    },
}

-- Another mod's table pak, noticed (2026-12-13; knowledge\crash-rules\old-table-paks-on-a-newer-game.md). A pak that
-- replaces one of the game's data tables carries the WHOLE table as it was on the day that mod was made: on a newer
-- game the rows added since are gone, or the rows say something else. We cannot repair that; we can say it. Report
-- only: nothing ticks for it, nothing is ever switched off, and a misfit is one line in io\compat_log.txt and one
-- warning in compat_status ("Another mod has replaced the game's upgrades table; parts that depend on it may
-- misbehave."). No popup, no letter, no message.
-- What is compared is the game's own table of 0.8.117 (Steam build 26185246) as we read it in the running game
-- (game\research\audit\table_rows.txt, 2026-12-12), with the reads a contract has always made (FindRow, the length
-- of a row's list):
--   upgrades      every one of the game's 62 rows is there (rows "5" and "26" among them)
--   units         every named row of the game's 29 is there (25; the four divider rows, whose names are only dashes,
--                 are left out)
--   development   every named row of the game's 19 is there (17; the two divider rows left out)
--   companies     the baron's two rows hold 5 and 7 units (game\research\companies.md, read live 2026-11-30; the
--                 fair_fight plugin holds the same two numbers)
-- NOT compared: the number of rows. Counting a table's rows is a read no contract makes, so rows a pak ADDS (unit
-- rows beyond the game's 29) go unnoticed here.
-- After a game update that changes one of these tables this contract speaks wrongly of "another mod": its lists must
-- then be read again from the new game, like every other number in this file.
local function rowsNamed(names, into)
    local t = into or {}
    for _, n in ipairs(names) do t[tostring(n)] = t[tostring(n)] or {} end
    return t
end
local function numbered(from, to, into)
    local t = into or {}
    for n = from, to do t[#t + 1] = n end
    return t
end
M.contracts.game_tables = {
    about = "the game's own data tables (another mod's table pak)",
    reportOnly = true,
    nice = {
        tables = {
            [DATA .. "DT_Upgrades.DT_Upgrades"] = { foreign = "upgrades table",
                rows = rowsNamed(numbered(100, 116, numbered(5, 45, { 0, 2, 4, "ext" }))) },
            [DATA .. "DT_UnitTemplates.DT_UnitTemplates"] = { foreign = "unit table",
                rows = rowsNamed({ "bowMilitia", "militiaFoot", "spearMilitia", "militiaPole", "crossbowMilitia", "retinue_tier1", "retinue_tier3",
                    "Brigands", "brigandArchers", "brigandPolearms", "Mercenary_Archers", "mercenary_heavy_archers", "mercenary_spearmen",
                    "mercenary_infantry", "mercenary_crossbowmen", "militia", "basket", "sherwoodBow", "wrong_unit_type", "militiaFoot_testing",
                    "spearMilitiaTesting", "brigands_old", "retinue_tier1_old", "reginaldsRetinue", "single" }) },
            ["/Game/UI/Development/DT_RegionDevelopmentTech.DT_RegionDevelopmentTech"] = { foreign = "development table",
                rows = rowsNamed({ "BambergSmallholders", "OfTheVogtland", "WoodwrightsOfFranconia", "RegensburgGuildsmen", "SmithsOfPassau", "BornOfTheAlps",
                    "StrasburgMasons", "NurembergProspectors", "WeidenHinterlanders", "BarleyAndBrew", "LeatherAndLoom", "ConsiderateForestHusbandry",
                    "Zeidlerei", "SmokeAndSeason", "PracticedHusbandry", "Fieldcraft", "FertileStead" }) },
            [DATA .. "DT_MercenaryCompanies.DT_MercenaryCompanies"] = { foreign = "companies table",
                rows = { hildebolts_army = { counts = { units = 5 } }, hildebolts_army_large = { counts = { units = 7 } } } },
        },
    },
}

-- ---------------------------------------------------------------- the checker (reads only)
local valid = Bridge and Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function find(path)
    local o
    pcall(function() o = StaticFindObject(path) end)
    if valid(o) then return o end
    return nil
end
local function short(path) return (path:match("([^./]+)$") or path):gsub("_C$", "") end
local function pkgOf(path) return path:match("^([^.]+)%.") or path end

-- true when the package is on disk, false when it is not, nil when that cannot be told
local function packageExists(ctx, pkg)
    if ctx.pkg[pkg] ~= nil then return ctx.pkg[pkg] end
    local res = nil
    pcall(function()
        local h = find("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        if not h then return end
        local reg = h:GetAssetRegistry()
        local out = {}
        reg:GetAssetsByPackageName(FName(pkg), out, false, false)
        res = #out > 0
    end)
    ctx.pkg[pkg] = res
    return res
end

-- name -> property of a class or struct, its parents included (kept for this one check only)
local function propsOf(ctx, st)
    local key = st:GetFullName()
    local m = ctx.props[key]
    if m then return m end
    m = {}
    local s, depth = st, 0
    while valid(s) and depth < 24 do
        s:ForEachProperty(function(p) local n = p:GetFName():ToString(); if m[n] == nil then m[n] = p end end)
        local ok, sup = pcall(function() return s:GetSuperStruct() end)
        s = ok and sup or nil
        depth = depth + 1
    end
    ctx.props[key] = m
    return m
end

-- does the field path exist on this class/struct? -> true | false, the part that is missing
local function hasPath(ctx, st, path)
    local segs = {}
    for seg in path:gmatch("[^.]+") do segs[#segs + 1] = seg end
    local cur = st
    for i, seg in ipairs(segs) do
        local list = seg:sub(-2) == "[]"
        local name = list and seg:sub(1, -3) or seg
        local p = propsOf(ctx, cur)[name]
        if not p then return false, name end
        if i < #segs then
            local inner = list and p:GetInner() or p
            cur = inner:GetStruct()
            if not valid(cur) then error("cannot look inside " .. seg .. " of " .. short(st:GetFullName())) end
        end
    end
    return true
end

local function paramsOf(fn)
    local names = {}
    fn:ForEachProperty(function(p) local n = p:GetFName():ToString(); if n ~= "ReturnValue" then names[#names + 1] = n end end)
    return names
end

local function sortedKeys(t)
    local k = {}
    for key in pairs(t) do k[#k + 1] = key end
    table.sort(k, function(a, b) return tostring(a) < tostring(b) end)
    return k
end

-- one section (need or nice) of a contract; fills out.missing (or out.warnings), out.pending, out.errors
local function checkSection(ctx, sec, out, into)
    local function miss(text) out[into][#out[into] + 1] = text end
    local function pend(text) out.pending[#out.pending + 1] = text end
    local function try(what, fn)
        out.checked = out.checked + 1
        local ok, e = pcall(fn)
        if not ok then out.errors[#out.errors + 1] = what .. ": " .. tostring(e) end
    end

    for _, path in ipairs(sortedKeys(sec.classes or {})) do
        local spec = sec.classes[path]
        local name = short(path)
        try("class " .. name, function()
            local cls = find(path)
            if not cls then
                if path:sub(1, 6) == "/Game/" then
                    local onDisk = packageExists(ctx, pkgOf(path))
                    if onDisk == false then miss("the game's " .. name .. " screen is gone (" .. pkgOf(path) .. ")")
                    else pend(name .. " (checked once the game has shown it)") end
                else
                    miss("the game's " .. name .. " class is gone")
                end
                return
            end
            for _, f in ipairs(spec.props or {}) do
                local ok, part = hasPath(ctx, cls, f)
                if not ok then miss(name .. " has no field " .. f .. (part ~= f and " (" .. part .. ")" or "")) end
            end
            for _, f in ipairs(spec.fns or {}) do
                local fname = type(f) == "table" and f[1] or f
                local fn = find(path .. ":" .. fname)
                if not fn then miss(name .. " has no function " .. fname)
                elseif type(f) == "table" and f.params then
                    -- a native function lists only its parameters; a blueprint one lists them first, then its
                    -- own working variables, so only the first names are compared there
                    local names = paramsOf(fn)
                    if path:sub(1, 6) == "/Game/" then for i = #names, #f.params + 1, -1 do names[i] = nil end end
                    local got = table.concat(names, ", ")
                    local want = table.concat(f.params, ", ")
                    if got ~= want then miss(name .. ":" .. fname .. " now takes (" .. got .. ") instead of (" .. want .. ")") end
                end
            end
        end)
    end

    for _, path in ipairs(sortedKeys(sec.structs or {})) do
        local name = short(path)
        try("struct " .. name, function()
            local st = find(path)
            if not st then miss("the game's " .. name .. " record is gone"); return end
            for _, f in ipairs(sec.structs[path]) do
                local ok, part = hasPath(ctx, st, f)
                if not ok then miss(name .. " has no field " .. f .. (part ~= f and " (" .. part .. ")" or "")) end
            end
        end)
    end

    for _, path in ipairs(sortedKeys(sec.enums or {})) do
        local name = short(path)
        try("enum " .. name, function()
            local e = find(path)
            if not e then miss("the game's list " .. name .. " is gone"); return end
            local want = sec.enums[path]
            for _, v in ipairs(sortedKeys(want)) do
                local got = ""
                pcall(function() got = e:GetNameByValue(v):ToString() end)
                got = got:match("::(.+)$") or got
                if got ~= want[v] then
                    local now
                    if got == "" or got == "None" then now = " no longer exists" else now = " is now " .. got end
                    miss(name .. " " .. v .. now .. " (was " .. want[v] .. ")")
                end
            end
        end)
    end

    for _, path in ipairs(sortedKeys(sec.tables or {})) do
        local spec = sec.tables[path]
        local name = short(path)
        try("table " .. name, function()
            local dt = find(path)
            -- (foreign: see the head of this file. Everything found wrong with such a table is one warning, made after
            -- the last row; a table that is not there says nothing, since a wrong path of ours would look the same.)
            local foreign = type(spec.foreign) == "string" and spec.foreign ~= "" and spec.foreign or nil
            if not dt then
                if foreign then pend(name .. " (checked once the game has loaded it)"); return end
                local onDisk = packageExists(ctx, pkgOf(path))
                if onDisk == false then miss("the data table " .. name .. " is gone")
                else pend(name .. " (checked once the game has loaded it)") end
                return
            end
            local misfits = 0
            local miss = foreign and function() misfits = misfits + 1 end or miss
            if spec.fields and #spec.fields > 0 then
                local rs = dt.RowStruct
                if not valid(rs) then error("no row layout") end
                for _, f in ipairs(spec.fields) do
                    local ok, part = hasPath(ctx, rs, f)
                    if not ok then miss(name .. " rows have no field " .. f .. (part ~= f and " (" .. part .. ")" or "")) end
                end
            end
            for _, rowName in ipairs(sortedKeys(spec.rows or {})) do
                local need = spec.rows[rowName]
                local row = dt:FindRow(rowName)
                if row == nil then miss(name .. " has no row " .. rowName)
                else
                    for _, field in ipairs(sortedKeys(need.lists or {})) do
                        local n = #row[field]
                        if n < need.lists[field] then miss(name .. " row " .. rowName .. ": " .. field .. " has " .. n .. " entries, the feature needs " .. need.lists[field]) end
                    end
                    for _, field in ipairs(sortedKeys(need.counts or {})) do
                        local n = #row[field]
                        if n ~= need.counts[field] then miss(name .. " row " .. rowName .. ": " .. field .. " has " .. n .. " entries, not " .. need.counts[field]) end
                    end
                    for _, field in ipairs(sortedKeys(need.first or {})) do
                        local v = (#row[field] > 0) and row[field][1]:ToString() or ""
                        if v ~= need.first[field] then miss(name .. " row " .. rowName .. ": " .. field .. " starts with \"" .. v .. "\", not \"" .. need.first[field] .. "\"") end
                    end
                end
            end
            if foreign and misfits > 0 then
                out.warnings[#out.warnings + 1] = "Another mod has replaced the game's " .. foreign .. "; parts that depend on it may misbehave."
            end
        end)
    end

    for _, c in ipairs(sec.custom or {}) do
        try(c.what, function()
            local r = c.fn()
            if r == false then miss(c.what .. " is gone") elseif r == nil then pend(c.what) end
        end)
    end
end

-- The native kind (2026-12-13; game\research\native_service_design_2026-12-13.md, 3.4). A plugin's groups at the
-- native service are asked for their line: nothing when the group is on, ready, or off because the player has the
-- native helper switched off; otherwise the line a player reads in Settings ("Roads matter more in snow: not
-- available on this game version (build 27000000). ..."). Whichever section names them, the line is a WARNING: a
-- missing native part never switches a plugin off (the plugin must work without the service). Reads nothing of the
-- game: the service answers from what it already knows.
local function checkNative(contract, out)
    local list = {}
    for _, sec in ipairs({ contract.need or false, contract.nice or false }) do
        if type(sec) == "table" and type(sec.native) == "table" then
            for _, id in ipairs(sec.native) do if type(id) == "string" then list[#list + 1] = id end end
        end
    end
    if #list == 0 then return end
    local service = Bridge and Bridge.Native
    for _, id in ipairs(list) do
        out.checked = out.checked + 1
        if not (service and type(service.groupState) == "function") then
            out.warnings[#out.warnings + 1] = "the native part " .. id .. " is not available (the native service is not loaded)"
        else
            local ok, quiet, line = pcall(service.groupState, contract.nativeOf, id)
            if not ok then out.errors[#out.errors + 1] = "native " .. id .. ": " .. tostring(quiet)
            elseif quiet == false and type(line) == "string" then out.warnings[#out.warnings + 1] = line end
        end
    end
end

-- Check one contract. Returns { ok, missing, warnings, pending, errors, checked, ms }.
-- ok is false only when something the feature needs is definitely gone; a part the game has not loaded yet is
-- "pending" and a check that failed by itself is an "error": neither switches a feature off.
-- pass: optional, from M.newPass(), to share looked-up field lists between the checks of one 3-second pass
-- (it holds game reflection data: drop it when the pass ends, never keep it to the next one)
function M.newPass() return { props = {}, pkg = {} } end
function M.check(contract, pass)
    local t0 = os.clock()
    local out = { missing = {}, warnings = {}, pending = {}, errors = {}, checked = 0 }
    local ctx = type(pass) == "table" and pass.props and pass.pkg and pass or M.newPass()
    if type(contract) == "table" then
        if contract.need then checkSection(ctx, contract.need, out, "missing") end
        if contract.nice then checkSection(ctx, contract.nice, out, "warnings") end
        checkNative(contract, out)
    end
    out.ok = #out.missing == 0
    out.ms = math.floor((os.clock() - t0) * 10000 + 0.5) / 10
    return out
end

-- ---------------------------------------------------------------- the enum numbers a plugin declares (2026-12-13)
-- Enum numbers move between game versions: against a list written for 0.8.061, every EPerkEffect from 38 up is one
-- lower in 0.8.117 (knowledge\game\perk-effect-numbers-moved-between-versions.md). A plugin that holds such a number
-- in its code names it in its plugin.lua:
--     enums = { { "ETaskType", "PlantTree", 57 }, { "EPerkEffect", "IncreasedForesterSuccessRate", 20, warn = true } }
-- Each entry: the enum (one of the game's own by its bare name, "ETaskType"; any other by its whole path,
-- "/Script/Engine.ECollisionChannel"), the value's name, and the number the plugin's code holds for it.
-- warn = true: the plugin only reports with this number and does not act on it; a mismatch is then a warning.
-- The plugin loader (domesday_plugins.lua) calls checkEnums when a plugin starts and refuses the plugin on a mismatch.
-- The desk tool tools\namecheck reads the same declarations and checks them against the header dump.
--
-- enumSections only sorts the list into the two sections a contract has (it reads nothing of the game); checkEnums
-- hands them to check() above, so the read is the one a contract's `enums` have always had: StaticFindObject for the
-- enum, GetNameByValue for the name it gives the number. Nothing else of the game is touched.
-- Returns what check() returns: ok is false when a number the plugin acts on now has another name or none, or its
-- enum is gone. A declaration that cannot be read is an error (reported, refuses nothing).
function M.enumSections(list)
    local need, nice, bad = { enums = {} }, { enums = {} }, {}
    if type(list) ~= "table" then return need, nice, bad end
    for i, e in ipairs(list) do
        local enum, name, value = nil, nil, nil
        if type(e) == "table" then enum, name, value = e[1], e[2], e[3] end
        if type(enum) ~= "string" or enum == "" or type(name) ~= "string" or name == "" or type(value) ~= "number" or value % 1 ~= 0 then
            bad[#bad + 1] = "entry " .. i .. " of enums is not { \"EnumName\", \"ValueName\", number }"
        else
            local path = enum:find("/", 1, true) and enum or (ML .. enum)
            local sec = e.warn == true and nice or need
            local other = (need.enums[path] or {})[value] or (nice.enums[path] or {})[value]
            if other and other ~= name then
                bad[#bad + 1] = "enums names " .. short(path) .. " " .. math.floor(value) .. " twice: " .. other .. " and " .. name
            else
                sec.enums[path] = sec.enums[path] or {}
                sec.enums[path][math.floor(value)] = name
            end
        end
    end
    return need, nice, bad
end
function M.checkEnums(list, pass)
    local need, nice, bad = M.enumSections(list)
    local out = M.check({ need = need, nice = nice }, pass)
    for _, b in ipairs(bad) do out.errors[#out.errors + 1] = b end
    return out
end

-- A plugin's native groups, as a nice.native entry of its feature's contract. reg = { plugin, groups = { id, ... },
-- about } puts them there; reg = nil takes them away. A feature with no contract of its own gets one that only
-- reports (it gates nothing and adds no FORCE_ON setting), so compat_status lists the line with the rest.
-- The plugin loader calls this when a plugin with a `native` declaration starts or stops; what it registered is
-- kept in Bridge.G.nativeNice and put back when this file is read again (the last lines of this file).
function M.registerNative(feature, reg)
    if type(feature) ~= "string" then return end
    local c = M.contracts[feature]
    if type(reg) ~= "table" or type(reg.groups) ~= "table" or #reg.groups == 0 then
        if type(c) == "table" then
            if c.nativeOnly then M.contracts[feature] = nil
            elseif type(c.nice) == "table" then c.nice.native, c.nativeOf = nil, nil end
        end
        return
    end
    if type(c) ~= "table" then
        c = { about = tostring(reg.about or feature), reportOnly = true, nativeOnly = true, nice = {} }
        M.contracts[feature] = c
    end
    c.nice = c.nice or {}
    c.nice.native, c.nativeOf = reg.groups, reg.plugin
end

-- The game's version as far as it can be read: the project version string, Steam's build number, the size of
-- the game's program. Reads one settings object and two files; no game state.
function M.gameVersion(dir)
    local v = {}
    pcall(function()
        local gps = find("/Script/EngineSettings.Default__GeneralProjectSettings")
        if gps then v.project = gps.ProjectVersion:ToString() end
    end)
    pcall(function()
        local steam = tostring(dir or ""):match("^(.*/steamapps/)")
        if not steam then return end
        local f = io.open(steam .. "appmanifest_1363080.acf", "rb")
        if not f then return end
        local text = f:read("*a"); f:close()
        v.build = text:match('"buildid"%s+"(%d+)"')
    end)
    pcall(function()
        local bin = tostring(dir or ""):match("^(.*/Binaries/Win64/)")
        if not bin then return end
        local f = io.open(bin .. "ManorLords-Win64-Shipping.exe", "rb")
        if not f then return end
        v.exeSize = f:seek("end"); f:close()
    end)
    v.text = (v.project or "unknown version") .. (v.build and (", Steam build " .. v.build) or "") .. (v.exeSize and (", program " .. v.exeSize .. " bytes") or "")
    return v
end

-- travelling companies (mod_companies.lua), as proposed by its builder and checked against the live game
M.contracts.companies = (function()
-- proposed compat contract for mod_companies.lua (to be pasted into compat.lua by its owner)
local ML = "/Script/ManorLords."
local DATA = "/Game/NotStronghold/Data/"
local TR = "/Game/Translation/HoodedHorse/"
local UNIT, BUILDING, REGION, PAWN, ENGINE = ML .. "SMUnit", ML .. "SMBuildingMaster", ML .. "Region", ML .. "PawnCPP", ML .. "RTSMultiEngineCPP"
local CLOCK, SQUADS = ML .. "TemporalComponent", ML .. "SquadComponent"
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }

return {
    about = "travelling companies",
    need = {
        classes = {
            [ENGINE] = { props = { "availableMercs[].Name", "availableMercs[].cost", "availableMercs[].units", "availableMercs[].traits",
                "availableMercs[].arrivesIn", "availableMercs[].arrivalRegion", "hiredMercs", "questDirector" } },
            [PAWN] = { props = { "isAI", "traits", "lordsName", "silver", "influence", "kingsFavour", "proposedQuests[].Name", "quests[].Name", "quests[].status" },
                fns = { "changeSilver", "changeRelations", { "acceptQuest", params = { "Quest" } }, { "refuseQuest", params = { "Quest" } } } },
            [REGION] = { props = { "ownerPawn", "regionalWealth", "regionName" },
                fns = { "getNumTotalPopulation", { "getPriceOfGood", params = { "goodType" } },
                    { "getStockOfGood", params = { "Type", "minusReservation", "bIncludePredictedCraftingOutput" } } } },
            [CLOCK] = { props = { "daysTotal", "month", "dayOfTheMonth" } },
            [SQUADS] = { fns = { "GetSquad" } },
            [UNIT] = { props = { "assignedSquadID.Value", "dead" } },
            [ML .. "Director"] = { props = { "DT_Quests" }, fns = { { "startQuestFromPreset", params = { "questTag", "questPawn", "extraRewards", "questRegion", "askFirst", "daysLeftOverride" } } } },
            [BUILDING] = { props = { "ownerPawn", "Data.bType", "Data.constructed", "Region" }, fns = { { "addToInventory", params = { "Good" } } } },
        },
        structs = {
            [ML .. "MercenaryCompany"] = { "Name", "units", "traits", "cost", "arrivesIn", "arrivalRegion" },
            [ML .. "Squad"] = { "unitArr", "companyID", "ownerPawn", "squadType", "isEngaged", "Control", "killTimes", "currentRegion" },
            [ML .. "Good"] = { "Type", "amt" },
        },
        enums = {
            [ML .. "ESquadType"] = { [0] = "None", [4] = "Bandits", [5] = "Wildlife", [6] = "Merchants", [7] = "Raiders" },
            [ML .. "ESquadControl"] = { [3] = "Fleeing" },
            [ML .. "EQuestStatus"] = { [2] = "Completed" },
            [ML .. "EStorageType"] = { [2] = "Pantry" },
            [ML .. "EBuildingType"] = { [68] = "Granary_Lv2", [72] = "Storehouse_Lv1", [80] = "Granary_Lv1", [99] = "Storehouse_Lv2" },
        },
        tables = {
            [DATA .. "DT_Quests.DT_Quests"] = {
                fields = { "Name", "descr", "hidden", "choices" },
                rows = { restoring_the_peace_storyonly = { lists = { choices = 2 } }, weapons_delivery_complete = { lists = { choices = 1 } } } },
            [TR .. "DT_Translation_Events_Common.DT_Translation_Events_Common"] = { fields = LANGS, rows = { spoils_of_war = {} } },
        },
    },
    nice = {
        classes = {
            ["/Game/UI/Elements/MessageFullscreen.MessageFullscreen_C"] = { props = { "Quest", "timeLeft_HB" }, fns = { "Construct" } },
            ["/Game/UI/Mercenary_Hire/mercenaryCompanyCard.mercenaryCompanyCard_C"] = { props = { "traits_txt", "MercenaryCompany" }, fns = { "updateContents" } },
            [ENGINE] = { props = { "DT_MercenaryCompanies", "freeMerchants" },
                fns = { "rerollMercenaries", "refillMercenaries", { "spawnFreeMerchant", params = { "attachedToRegion" } } } },
            [REGION] = { fns = { { "consumeGood", params = { "goodType", "goodAmt", "preferredBulding", "scramble", "respectReservation", "bRedistributeMarketSupply" } } } },
            [PAWN] = { props = { "log[].Tag", "log[].IsDisplayed",
                    -- the camp's click, hover and dialog: the plain game view, the cursor, who is under it, the selection (camp_outline_read)
                    "hoverUnit", "cursorMode", "currentUIMode", "mapViewMode", "cinematicMode", "selectedBld" },
                fns = { { "MarkLogIndexAsDisplayed", params = { "Index" } },
                { "addLog", params = { "Tag", "Text", "descr", "opensMenu", "Pos", "Actor" } } } },
            -- the visible camp (company_camp.lua): plain engine actors with the game's meshes (all proven 2026-12-01)
            ["/Script/Engine.StaticMeshActor"] = { props = { "StaticMeshComponent" } },
            ["/Script/Engine.StaticMeshComponent"] = { props = { "StaticMesh" }, fns = { { "SetStaticMesh", params = { "NewMesh" } } } },
            ["/Script/Engine.SceneComponent"] = { fns = { { "SetMobility", params = { "NewMobility" } } } },   -- (StaticMeshComponent's SetMobility is declared here)
            ["/Script/Engine.Actor"] = { fns = { { "SetActorEnableCollision", params = { "bNewActorEnableCollision" } }, "K2_DestroyActor", "K2_GetActorLocation" } },
            [ML .. "SMBuilding"] = { props = { "BuildingMaster" } },
            [BUILDING] = { props = { "FieldPoints" } },                                       -- the spot finder's outline of plots and fields
            ["/Script/Engine.KismetSystemLibrary"] = { fns = { "LineTraceSingle" } },
            -- the camp's outline (steps camp_light_*, never run): custom depth, as the map's OutlineMat post-process uses
            ["/Script/Engine.PrimitiveComponent"] = { props = { "bRenderCustomDepth", "CustomDepthStencilValue" },
                fns = { { "SetRenderCustomDepth", params = { "bValue" } }, { "SetCustomDepthStencilValue", params = { "Value" } } } },
            -- the camp's click and dialog (proven by mod_villager): the mouse, projection, the game's card and button
            ["/Script/Engine.PlayerController"] = { fns = { "ProjectWorldLocationToScreen" } },
            ["/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C"] = { props = { "HeaderTextBlock", "descr_RichTxt" } },
            ["/Game/UI/Common/menuButton.menuButton_C"] = { props = { "TextBlock" } },
            ["/Script/UMG.WidgetBlueprintLibrary"] = { fns = { "Create" } },
            ["/Script/UMG.UserWidget"] = { fns = { "AddToViewport", "SetPositionInViewport", "SetDesiredSizeInViewport", "SetAnchorsInViewport" } },
            ["/Script/UMG.Widget"] = { fns = { "RemoveFromParent", "SetVisibility", "GetDesiredSize" } },
            ["/Script/UMG.WidgetLayoutLibrary"] = { fns = { "GetViewportSize", "GetViewportScale", "GetMousePositionOnViewport" } },
            -- the game's own hire screen (step camp_open_hire, never run; the dialog's Hire only uses it once CAMP_HIRE_OPENS is set)
            ["/Game/UI/HUD/MainUICPP.MainUICPP_C"] = { props = { "mercenaryScreen", "W_HUD_ArmyPanelV2" } },
            ["/Game/UI/Mercenary_Hire/mercenaryScreen.mercenaryScreen_C"] = { fns = { "Open", "Close" } },
            ["/Game/UI/HUD/W_HUD_ArmyPanelV2.W_HUD_ArmyPanelV2_C"] = { props = { "HireMercenariesButton" },
                fns = { "BndEvt__W_HUD_ArmyPanelV2_HireMercenariesButton_K2Node_ComponentBoundEvent_0_OnClicked__DelegateSignature" } },
        },
        enums = {
            [ML .. "EItemType"] = { [6] = "Irontools", [9] = "Pelts", [12] = "Cloth_Linen", [28] = "Ale", [172] = "WheatBread", [177] = "weapons_sidearms", [216] = "Firewood" },
            [ML .. "ECursorMode"] = { [0] = "Default" },
            [ML .. "EMainUIMode"] = { [0] = "Gameplay" },
        },
        -- the camp's meshes (company_camp.lua Camp.MESH): a mesh not loaded is skipped (no tent loaded = no camp, the
        -- words stay); loaded = fine, on disk but not loaded yet = pending, gone from disk = a warning
        custom = (function()
            local list = {}
            local MESHES = {
                "/Game/NotStronghold/Buildings/Merged/SM_MERGED_C_HuntersTent.SM_MERGED_C_HuntersTent",
                "/Game/NotStronghold/Buildings/Merged/SM_MERGED_C_TatteredTentA.SM_MERGED_C_TatteredTentA",
                "/Game/NotStronghold/Buildings/Merged/SM_MERGED_tentHand_FixedColors.SM_MERGED_tentHand_FixedColors",
                "/Game/NotStronghold/Buildings/Merged/SM_MERGED_c_campfire.SM_MERGED_c_campfire",
                "/Game/NotStronghold/Buildings/Merged/SM_MERGED_sittingLog.SM_MERGED_sittingLog",
                "/Game/NotStronghold/Buildings/Merged/SM_MERGED_C_SkinningRack.SM_MERGED_C_SkinningRack",
                "/Game/NotStronghold/Buildings/Merged/res_firewoodStack_mega.res_firewoodStack_mega",
                "/Game/NotStronghold/Buildings/Generic/RopeBarrel/ropeBarrel_luv.ropeBarrel_luv",
                "/Game/NotStronghold/Buildings/Generic/WoodenTubProper/woodenTubHoops1_water.woodenTubHoops1_water",
                "/Game/NotStronghold/Buildings/Parts/Flag/flagBig.flagBig",
            }
            for _, p in ipairs(MESHES) do
                list[#list + 1] = { what = "the camp mesh " .. short(p), fn = function()
                    if find(p) then return true end
                    if packageExists({ pkg = {}, props = {} }, pkgOf(p)) == false then return false end
                    return nil
                end }
            end
            return list
        end)(),
        tables = {
            [DATA .. "DT_MercenaryCompanies.DT_MercenaryCompanies"] = { fields = { "Name", "units", "traits", "cost", "arrivesIn" },
                rows = { crazy_goose = {}, vultures = {}, greencaps = {}, battle_brothers = {}, wayward_sons = {}, the_huntsmen = {}, brotherhood_of_the_forest = {} } },
            [TR .. "DT_Translation_MercenaryCompanies.DT_Translation_MercenaryCompanies"] = { fields = { "en_US" }, rows = { crazy_goose = {}, crazy_goose_descr = {} } },
            [DATA .. "DT_Items.DT_Items"] = { fields = { "storageType" } },
        },
    },
}
end)()

-- the villager card (mod_villager.lua): click a villager with the magnifying glass, card, follow, stop button
M.contracts.villager = {
    about = "the villager card and follow",
    need = {
        classes = {
            ["/Script/ManorLords.PawnCPP"] = { props = { "hoverUnit", "cursorMode", "followMode", "following" }, fns = { "setFollowMode" } },
            ["/Script/ManorLords.SMUnit"] = { props = { "DisplayName", "workerFamilyID", "Tasks", "Home", "realPos", "dead" } },
            ["/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C"] = { props = { "HeaderTextBlock", "descr_RichTxt" } },
            ["/Game/UI/Common/menuButton.menuButton_C"] = { props = { "TextBlock" } },
            ["/Script/UMG.WidgetBlueprintLibrary"] = { fns = { "Create" } },
            ["/Script/UMG.UserWidget"] = { fns = { "AddToViewport", "SetPositionInViewport", "SetDesiredSizeInViewport", "SetAnchorsInViewport" } },
            ["/Script/UMG.WidgetLayoutLibrary"] = { fns = { "GetViewportSize", "GetViewportScale", "GetMousePositionOnViewport" } },
        },
    },
    nice = {
        classes = {
            ["/Script/ManorLords.PawnCPP"] = { props = { "lastVoiceResponses" }, fns = { "pickVoiceResponse", "playFeedbackText" } },
        },
    },
}
-- the native groups plugins registered before this copy of the file was read (see registerNative)
if Bridge and Bridge.G and type(Bridge.G.nativeNice) == "table" then
    for feature, reg in pairs(Bridge.G.nativeNice) do M.registerNative(feature, reg) end
end
return M

// Domesday field notes: what the surveyed properties mean. Marked (?) where the meaning is inferred from the data rather than confirmed.
window.NOTES = {
  // world & calendar
  saveName:["Save name","Name shown in the game's load menu."], date:["Saved on","Real-world time the file was written; the load menu sorts by it."],
  LevelName:["Map","Internal map name. Changing it does not change the terrain."], day:["Day of year","1 to 365. Day 61 is the default spring start; about day 336 is early winter."],
  Year:["Year","Game year, starting at 1."], daysTotal:["Days elapsed","Days since the game began. Timers such as approval memories and quests count in these days."],
  monthsTotal:["Months elapsed",""], rainMeter:["Rain meter","Weather state counter; negative values seen during dry spells (?)."], snowing:["Snowfall","Current snowfall intensity, 0 to 1."],
  snowingTarget:["Snowfall target",""], snowLevel:["Snow on ground","0 to 1."], wetness:["Ground wetness","0 to 1."], cloudiness:["Cloud cover","0 to 1."], targetCloudiness:["Cloud cover target",""],
  gameTicksAdjusted:["Game ticks","Internal simulation clock."], daysUntilNextRaid:["Days until next raid","Countdown to the next raid."], daysSinceLastRaid:["Days since last raid",""],
  kingsFavour_daysLeft:["King's favour: days left","Grace period before the royal tax applies (?)."], lastBanditCampSpawnedDay:["Last bandit camp spawned on day","-1 means none yet."],
  enableFertilityGrid:["Use fertility grid",""], fertilityGridQuantized:["Fertility now","1024 x 1024 cells of 2.5 m. Bytes per cell: three crop layers and the rich-region mask. Edit it on the Atlas."],
  fertilityGridLimitsQuantized:["Fertility ceiling","The value each cell recovers to when fallow. Same layout as 'Fertility now'."], toppledTrees2D:["Fallen trees","Positions of fallen trees; a rough hint of where woodland is."],
  tutorialsLeftToShow:["Tutorials left","Remove entries to silence tutorial pop-ups."], ForeignMarketSupply:["Foreign market supply","Stock of each good available from traders."],
  waterVeins:["Underground water","Where wells find water."], savedRoads:["Roads","Player-built roads."], productionLogs:["Production logs","Per-region history for the production screen."],
  // setup
  gameSetup:["Game setup","Rules chosen when the game was started."], currentGameSetup:["Rules in force","The rules this game is using. Only values that differ from the preset are stored."],
  gameSetupData:["Difficulty presets","The three stock presets, kept for reference."], goals:["Victory goal",""], adversary_baron:["Rival baron","Whether the AI baron competes for regions."],
  AI_aggressiveness:["Baron aggressiveness","0 calm, 1 normal, 2 aggressive."], maxBanditCamps:["Max bandit camps",""], initialBanditCamps:["Bandit camps at start",""],
  raidingFrequency:["Raid frequency","0 off, higher is more often."], yearsUntilFirstRaid:["Years until first raid",""], generateWaterVeins:["Limited groundwater","When on, wells need a water vein."],
  resourcesRandomization:["Resource randomisation","0 in every save surveyed."], startingSuppliesMultiplier:["Starting supplies multiplier",""], armamentDelivery:["Weapons delivery quest",""],
  loyaltyLossRate:["Loyalty loss rate",""], consumptionRate:["Consumption rate","Multiplier on what families consume."], treeGrowthRate:["Tree growth rate",""],
  requirementDiscontentBias:["Discontent bias","-1 forgiving, 0 normal, 1 demanding."], royalTaxMultiplier:["Royal tax multiplier",""], spoilage:["Spoilage","0 off, 2 full."],
  startingDay:["Starting day","Day of year the game began on."], weatherDamage:["Weather damage","0 off, 1 normal, 2 harsh."], numGenericAILords:["Extra AI lords",""],
  startingLocation:["Starting location","Set when a start region is chosen on the setup screen."], isMainGameMode:["Main game mode",""], mapOverride:["Map chosen",""],
  // regions
  savedRegions:["Regions",""], Center:["Centre","World position in centimetres."], CustomName:["Name",""], isSettled:["Settled",""], daySettled:["Settled on day","-1 if never."],
  settlementType:["Settlement type",""], Approval:["Approval","Percent."], publicOrder:["Public order",""], regionalWealth:["Regional wealth","The settlement's money for trade and upgrades."],
  settlementLv:["Settlement level",""], development:["Development tree","One entry per development; non-zero means unlocked (?)."], devPoints:["Development points","Unspent points. Large junk values appear in unsettled regions."],
  regionTags:["Strengths and flags","strength_* marks the crowned resources; ownedByBaron marks the rival's land."], Tags:["Strengths and flags (copy)","Kept identical to regionTags."],
  policiesSigned:["Policies in force",""], targetInventory:["Trade targets","Desired stock per good, indexed by good number; -1 means unset."], tradeRules:["Trade rules","Per good: no trade, import, export or full."],
  workerFamilies:["Families",""], taxRates:["Tax rates",""], reservedLogs:["Timber reserve",""], retinueSquadID:["Retinue squad",""], nextLivestockOrderIn:["Next livestock order in",""],
  ActivePerks:["Active perks",""], craftingConsumptionLimits:["Crafting limits","Per product: how much of an input the workers leave. Also the hunting and fishing reserve, which the game writes once, when the region is settled (read from the game's code)."],
  limitPerGoodType:["Limit per input","Key: the input good, or 318 for the hunting reserve and 319 for the fishing reserve. Value: the number hunters and fishers stop at."], productionLimits:["Production limits",""], AIData:["AI bookkeeping","Scratch data for AI-run regions."],
  // lords
  savedLords:["Lords","0 is you, then the baron, then the outlaws."], isAI:["AI controlled",""], isBandit:["Bandit faction",""], traits:["Traits",""], portraitName:["Portrait",""],
  treasury:["Treasury","The lord's personal purse."], influence:["Influence","Spent on claims."], favour:["King's favour","Spent on royal requests."], commandedRegionLocations:["Regions held","Centres of the regions this lord owns."],
  playerColor:["Banner colour",""], quests:["Active quests",""], proposedQuests:["Offered quests",""], issuedQuests:["Quests issued",""], InBox:["Letters received",""], outbox:["Letters sent",""], claims:["Claims",""],
  coatData:["Coat of arms",""], mercenaryCompaniesHiredDuringLifetime:["Mercenary companies hired",""], enemyPawnIDs:["Enemies","Lord numbers this lord is hostile to."],
  // quests
  descr:["Description key",""], DaysLeft:["Days left","2147483647 means no deadline."], objectives:["Objectives",""], objectiveType:["Objective type","HavePopulation, HaveBuildings and others."],
  targetTypes:["Target types","Building or good numbers the objective counts."], TargetMinimum:["At least",""], TargetMaximum:["At most","-1 means no upper limit."], markDone:["Completed",""], hidden:["Hidden",""],
  rewards:["Rewards",""], Items:["Goods granted",""], spawnRaiderForce:["Spawns raiders","Size of a raiding force released on completion."], triggerVictory:["Wins the game",""], startQuests:["Starts quests",""],
  Punishment:["Penalties",""], canRefuse:["Can be refused",""], bTimed:["Timed",""], repeats:["Repeats",""], status:["Status",""], issuedOnDay:["Issued on day",""], tier:["Tier",""],
  // nodes
  savedResourceNodes:["Resource nodes",""], nodeType:["Resource",""], bRichNode:["Crowned (rich)",""], Location:["Position",""], resourceCount:["Deposit size","Clay, iron and salt: about 118 normal, about 1,180 crowned."],
  maxResourceCount:["Deposit cap","0 in every save surveyed."], squadID:["Herd squad","For small game: the wildlife squad that is the herd."], savedResources:["Pieces","Individual rocks, bushes or fishing spots."],
  resType:["Piece type",""], capacity:["Regrows to","Seasonal yield per piece."], amt:["Amount",""], grownThisYear:["Growth counter",""], bSeasonal:["Seasonal",""], regionPos:["Belongs to region","Centre of the owning region."],
  // buildings
  savedBuildings:["Buildings",""], bType:["Building type","Number of the building kind. 39 is a fishing pond; 88 a supply tent; 3 a burgage plot (?)."], localHp:["Condition",""], fieldBorderPoints:["Outline corners",""], FieldPoints:["Outline points",""],
  Inventory:["Stock",""], ownerPawnID:["Owner","Lord number, or -1 for none."], wasFullyConstructed:["Built",""], paused:["Paused",""], activeWorkers:["Workers assigned",""], huntingLimit:["Hunting limit","A leftover: 20 in every save, and nothing in the game reads it (read from the game's code). The real hunting reserve is in the region's crafting limits."],
  cropType:["Crop, year 1",""], cropType2:["Crop, year 2",""], cropType3:["Crop, year 3",""], forceHarvest:["Harvest early",""], Priority:["Construction priority",""], houseVariety:["House style",""],
  constructionGoods:["Materials delivered",""], assignedFamilyIDs:["Families working here",""], occupantFamilyIDs:["Families living here",""], workAreaCenter:["Work area centre",""], workAreaRange:["Work area radius",""],
  bProtectResourceArea:["Protect resource area",""], DayConstructionFinished:["Finished on day",""], bAllowFertilization:["Allow fertilising",""],
  // squads & units
  squads:["Squads","Herds, bandit camps, merchants and armies."], squadType:["Kind",""], maxSize:["Size limit","For herds: the size the herd regrows to."], lootValue:["Loot value",""], campLocation:["Camp position",""],
  Control:["Stance",""], savedUnits:["People and animals",""], currentUnitRole:["Role",""], workerFamilyID:["Family","-1 for none."], hp:["Health",""], DaysTotalWhenBorn:["Born on day",""],
  meleeTraining:["Melee training","The game's own base for attack and defence. 2 is a newly hired retainer; each point adds 2 to both (read from the game's code)."], archeryTraining:["Archery training","Not used by the game (read from the game's code)."],
  availableMercs:["Mercenary companies",""], cost:["Hire cost",""], arrivesIn:["Arrives in days",""], relationshipTags:["Relations between lords",""], Tag:["Relation",""],
  Type:["Type number","For goods: the good's number."]
};
window.DEFAULT_LABELS = {
  crops: ["Barley (?)", "Flax (?)", "Emmer (?)"],
  goods: {"15":"Stone","16":"Timber (?)","30":"Fish","32":"Eel","171":"Berries","279":"Mushrooms"},
  buildings: {"3":"Burgage plot (?)","30":"Camp (?)","39":"Fishing pond","85":"Region marker (?)","87":"Camp (?)","88":"Supply tent","100":"Bandit camp (?)"}
};
window.MONTHS = [["January",31],["February",28],["March",31],["April",30],["May",31],["June",30],["July",31],["August",31],["September",30],["October",31],["November",30],["December",31]];

-- Farming Patch Planner (Official RuneScape Client API - Lua 5.4.8 + PrettyUI)
-- Modular architecture: patches.lua (39 spots + tile coords), seeds.lua (IDs,
-- protection items, NPC vs GE shops, GE profit estimates), main.lua (live scan,
-- GPS guidance, protected-spot filtering, Current Step box, and PersistentDB).

local Patches = require("patches")
local Seeds = require("seeds")
local Growth = require("growth")

local geplOk, gepl = pcall(require, "gepl")
if not geplOk then
    gepl = nil
end

if type(gepl) == "table" and (type(gepl.getLatest) == "function" or type(gepl.getPrice) == "function") then
    Seeds.SetPriceResolver(function(itemId)
        local fn = gepl.getLatest or gepl.getPrice
        local ok, res = pcall(fn, itemId)
        if not ok or res == nil then
            return nil
        end
        if type(res) == "table" then
            return tonumber(res.price or res.high or res.low)
        end
        return tonumber(res)
    end)
end

local PATCHES = Patches.ALL
local CROP_SUMMARY = Patches.CROP_SUMMARY
local PATCH_BY_ID = {}
for _, p in ipairs(PATCHES) do
    PATCH_BY_ID[p.id] = p
end

local GEAR_RULES = {
    { key = "explorer", label = "Explorer's Ring", patterns = { "explorersring" }, requiredPieces = 1 },
    { key = "hat", label = "Farmer's Hat", patterns = { "farmershat" }, requiredPieces = 1 },
    { key = "mask", label = "Botanist's Mask", patterns = { "botanistsmask" }, requiredPieces = 1 },
    { key = "mfo", label = "Master Farmer", patterns = { "masterfarmer" }, requiredPieces = 5 },
    { key = "camo", label = "Camo Outfit", patterns = { "camouflage" }, requiredPieces = 5 },
    { key = "seed", label = "Crystal Seed", patterns = { "crystalteleportseed" }, requiredPieces = 1 },
    { key = "wsword", label = "Wildy Sword", patterns = { "wildernesssword" }, requiredPieces = 1 },
    { key = "sand", label = "Sand Seed", patterns = { "sandseed" }, requiredPieces = 1 },
    { key = "duel", label = "Ring of Duelling", patterns = { "ringofduelling" }, requiredPieces = 1 },
    { key = "nature", label = "Amulet of Nature", patterns = { "amuletofnature" }, requiredPieces = 1 },
    { key = "ecto", label = "Ectophial", patterns = { "ectophial" }, requiredPieces = 1 },
    { key = "fairy_staff", label = "Fairy Staff / Ring", patterns = { "dramenstaff", "lunarstaff", "portablefairyring" }, requiredPieces = 1 },
    { key = "secateurs", label = "Magic Secateurs (+10% yield)", patterns = { "magicsecateurs" }, requiredPieces = 1 },
    { key = "juju_farm", label = "Juju Farming Potion (+33% herb)", patterns = { "jujufarmingpotion", "perfectjujufarmingpotion" }, requiredPieces = 1 },
}

local GROWTH_MODES = { 80, 60, 40, 0 }

local COLOR_GREEN = 0x5CE67EFF
local COLOR_YELLOW = 0xF5C242FF
local COLOR_GOLD = 0xF2C66DFF
local COLOR_RED = 0xFF6B6BFF
local COLOR_NEUTRAL = 0xE7D7B0FF

local tickCount = 0
local lastClockMinute = nil
local subMinuteTicks = 0

local function readClockMinutes()
    local ok, mins = pcall(function()
        if var and var.VarPlayer and var.VarPlayer.CLOCK_TIME_DATE_MINUTES then
            return var.VarPlayer.CLOCK_TIME_DATE_MINUTES.value
        end
        return nil
    end)
    if ok and type(mins) == "number" and mins > 0 then
        return math.floor(mins)
    end
    return nil
end

local function nowSeconds()
    if os and os.time then
        local ok, t = pcall(function()
            return os.time()
        end)
        if ok and type(t) == "number" then
            return t
        end
    end
    local mins = readClockMinutes()
    if mins then
        if mins ~= lastClockMinute then
            lastClockMinute = mins
            subMinuteTicks = 0
        end
        return mins * 60 + math.min(59, math.floor(subMinuteTicks * 0.6))
    end
    return math.floor(tickCount * 0.6)
end

local state = {
    growthIndex = 1,
    runMode = "level",
    activeRunType = "plant",
    currentStep = 1,
    showStepWindow = true,
    bankPreset = 0,
    runCategories = {
        herb = true,
        tree = false,
        fruit_tree = false,
        cactus = true,
        flower = false,
        allotment = false,
        special = false,
    },
    amuletPatch = "tro",
    playerName = nil,
    farmingLevel = nil,
    quests = { myarm = false, pe = false, wizkid = false, priest = false, mep1 = false, jack_of_spades = false, fairy2 = false, fairy3 = false },
    miniquests = { menaphos_cactus = false, anachronia_cactus = false },
    teleports = {
        lodes = true,
        explorer = false,
        lunar = false,
        hat = false,
        ecto = false,
        fairy = false,
        fairy_staff = false,
        mask = false,
        mfo = false,
        wizkid = false,
        livid = false,
        nature = false,
        camo = false,
        seed = false,
        spirit = false,
        wsword = false,
        sand = false,
        duel = false,
    },
    autoTimers = {},
    bankSeeds = {},
    bankRawSeeds = {},
    bankGear = {},
    bankGearPieces = {},
    protectedPatches = {},
    patchHealth = {},
}

local mainWindow = nil
local stepWindow = nil
local contentView = nil
local windowVisible = true
local questsScanned = false
local backpackSeeds = { byId = {}, byEntry = {}, rawByEntry = {}, seedlingByEntry = {}, readyByEntry = {}, list = {} }
local wornGear = {}
local invGear = {}
local wornGearPieces = {}
local invGearPieces = {}
local wornGearItemIds = {}
local invGearItemIds = {}
local freeInvSlots = 28
local lastStepLayoutSig = nil
local lastStepSeedSig = nil
local lastStepTpSig = nil
local lastStepTpItemSig = nil
local loadedDbKey = nil

local LODESTONE_SPRITES = {
    { key = "lumbridge", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_0" },
    { key = "varrock", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_1" },
    { key = "falador", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_2" },
    { key = "ardougne", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_3" },
    { key = "ardy", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_3" },
    { key = "taverley", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_4" },
    { key = "catherby", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_6" },
    { key = "draynor", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_9" },
    { key = "yanille", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_10" },
    { key = "al kharid", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_12" },
    { key = "canifis", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_15" },
    { key = "karamja", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_19" },
    { key = "wildy", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_21" },
    { key = "wilderness", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_21" },
    { key = "prif", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_23" },
    { key = "menaphos", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_26" },
    { key = "anachronia", sprite = "RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_27" },
    { key = "wendlewick", sprite = "SPELL_TELEPORT_ICON_LODESTONE_WENDLEWICK" },
    { key = "lode", sprite = "RS3_ICON_WORLDMAP_LODESTONE" },
}

local function resolveTeleportSprite(tpLabel, tpKey)
    if not id or not id.Sprite then
        return nil
    end
    if tpKey == "spirit" then
        local spId = id.Sprite.AIF_SPIRITTREE_MAP_0
        if type(spId) == "number" and spId >= 0 then
            return math.floor(spId)
        end
    elseif tpKey == "fairy" then
        local spId = id.Sprite.RS3_ICON_LODESTONE_INSIGNIA_ACTIONBAR_10
        if type(spId) == "number" and spId >= 0 then
            return math.floor(spId)
        end
    end
    if not tpLabel then
        return nil
    end
    local low = string.lower(tostring(tpLabel))
    for _, rule in ipairs(LODESTONE_SPRITES) do
        if string.find(low, rule.key, 1, true) ~= nil then
            local spId = id.Sprite[rule.sprite]
            if type(spId) == "number" and spId >= 0 then
                return math.floor(spId)
            end
        end
    end
    return nil
end

local uiRefs = {
    summaryText = nil,
    runModeBtn = nil,
    stepHeader = nil,
    stepTpLabel = nil,
    stepTpIcon = nil,
    stepTpItemSlot = nil,
    stepAction = nil,
    stepPlantLabel = nil,
    stepSeedSlots = {},
    stepPlant = nil,
    stepGps = nil,
    stepProtect = nil,
    routeRows = {},
    lockedText = nil,
    checklistRows = {},
    autoTimerRows = {},
    accountText = nil,
    questStatusText = nil,
    buildStatusText = nil,
    integrationStatusText = nil,
    presetBtn = nil,
    plantRunBtn = nil,
    harvestRunBtn = nil,
    catBtns = {},
    gearRows = {},
}

local function dbKey()
    local charName = state.playerName
    if not charName and Player and Player.IsAvailable then
        local ok, avail = pcall(function()
            return Player.IsAvailable()
        end)
        if ok and avail then
            if Player.GetName then
                local okN, n = pcall(function()
                    return Player.GetName()
                end)
                if okN and type(n) == "string" and n ~= "" then
                    charName = n
                end
            end
            if not charName and Player.GetEntity then
                local okE, n = pcall(function()
                    local ent = Player.GetEntity()
                    return ent and ent.displayName or nil
                end)
                if okE and type(n) == "string" and n ~= "" then
                    charName = n
                end
            end
        end
    end
    if type(charName) == "string" and charName ~= "" then
        local norm = string.gsub(string.lower(charName), "[^%a%d]", "_")
        return "rs3_farming_helper_" .. norm
    end
    return "rs3_farming_helper_default"
end

local function saveState()
    if not PersistentDB then
        return
    end
    pcall(function()
        local payload = {
            growthIndex = state.growthIndex,
            runMode = state.runMode,
            activeRunType = state.activeRunType,
            currentStep = state.currentStep,
            showStepWindow = state.showStepWindow,
            bankPreset = state.bankPreset,
            runCategories = state.runCategories,
            amuletPatch = state.amuletPatch,
            quests = state.quests,
            miniquests = state.miniquests,
            teleports = state.teleports,
            autoTimers = state.autoTimers,
            bankSeeds = state.bankSeeds,
            bankRawSeeds = state.bankRawSeeds,
            bankGear = state.bankGear,
            bankGearPieces = state.bankGearPieces,
            protectedPatches = state.protectedPatches,
            patchHealth = state.patchHealth,
        }
        if PersistentDB.SetStructuredData then
            PersistentDB:SetStructuredData(dbKey(), payload)
        elseif PersistentDB.Set then
            PersistentDB.Set(dbKey(), payload)
        end
    end)
end

local function loadState()
    if not PersistentDB then
        return
    end
    local key = dbKey()
    loadedDbKey = key
    local ok, saved = pcall(function()
        if PersistentDB.GetStructuredData then
            return PersistentDB:GetStructuredData(key)
        elseif PersistentDB.Get then
            return PersistentDB.Get(key)
        end
        return nil
    end)
    if not ok or type(saved) ~= "table" then
        return
    end
    if saved.growthIndex and GROWTH_MODES[saved.growthIndex] then
        state.growthIndex = saved.growthIndex
    end
    if saved.runMode == "level" or saved.runMode == "bank" or saved.runMode == "inv" or saved.runMode == "profit" then
        state.runMode = saved.runMode
    elseif saved.runMode == "backpack" then
        state.runMode = "inv"
    end
    if saved.activeRunType == "harvest" or saved.activeRunType == "plant" then
        state.activeRunType = saved.activeRunType
    end
    if type(saved.currentStep) == "number" and saved.currentStep >= 1 then
        state.currentStep = math.floor(saved.currentStep)
    end
    if type(saved.showStepWindow) == "boolean" then
        state.showStepWindow = saved.showStepWindow
    end
    if type(saved.bankPreset) == "number" and saved.bankPreset >= 0 and saved.bankPreset <= 18 then
        state.bankPreset = math.floor(saved.bankPreset)
    end
    if type(saved.runCategories) == "table" then
        for k, v in pairs(saved.runCategories) do
            if state.runCategories[k] ~= nil then
                state.runCategories[k] = v == true
            end
        end
    end
    if saved.amuletPatch then
        state.amuletPatch = saved.amuletPatch
    end
    if type(saved.quests) == "table" then
        for k, v in pairs(saved.quests) do
            state.quests[k] = v == true
        end
    end
    if type(saved.miniquests) == "table" then
        for k, v in pairs(saved.miniquests) do
            state.miniquests[k] = v == true
        end
    end
    if type(saved.teleports) == "table" then
        for k, v in pairs(saved.teleports) do
            state.teleports[k] = v == true
        end
    end
    state.teleports.lodes = true
    if type(saved.autoTimers) == "table" then
        local cleanTimers = {}
        for _, rec in ipairs(saved.autoTimers) do
            local lbl = string.lower(tostring(rec and rec.label or ""))
            if lbl ~= "" and not string.find(lbl, "lodestone", 1, true)
                and not string.find(lbl, "bank", 1, true)
                and not string.find(lbl, "portal", 1, true) then
                table.insert(cleanTimers, rec)
            end
        end
        state.autoTimers = cleanTimers
    end
    if type(saved.bankSeeds) == "table" then
        state.bankSeeds = saved.bankSeeds
    end
    if type(saved.bankRawSeeds) == "table" then
        state.bankRawSeeds = saved.bankRawSeeds
    end
    if type(saved.bankGear) == "table" then
        state.bankGear = saved.bankGear
    end
    if type(saved.bankGearPieces) == "table" then
        state.bankGearPieces = saved.bankGearPieces
    end
    if type(saved.protectedPatches) == "table" then
        state.protectedPatches = saved.protectedPatches
    end
    if type(saved.patchHealth) == "table" then
        state.patchHealth = saved.patchHealth
    end
    if state.patchHealth["c_men"] ~= nil then
        state.miniquests.menaphos_cactus = true
    end
    if state.patchHealth["c_ana"] ~= nil then
        state.miniquests.anachronia_cactus = true
    end
    for _, rec in ipairs(state.autoTimers) do
        if rec.patchId == "c_men" then
            state.miniquests.menaphos_cactus = true
        elseif rec.patchId == "c_ana" then
            state.miniquests.anachronia_cactus = true
        end
    end
end

local function syncLiveAccount()
    if not Player or not Player.IsAvailable then
        return
    end
    local availOk, avail = pcall(function()
        return Player.IsAvailable()
    end)
    if not availOk or not avail then
        return
    end
    if Player.GetName then
        local ok, name = pcall(function()
            return Player.GetName()
        end)
        if ok and type(name) == "string" and name ~= "" then
            state.playerName = name
        end
    end
    if not state.playerName and Player.GetEntity then
        local ok, name = pcall(function()
            local ent = Player.GetEntity()
            return ent and ent.displayName or nil
        end)
        if ok and type(name) == "string" and name ~= "" then
            state.playerName = name
        end
    end
    if state.playerName and dbKey() ~= loadedDbKey then
        loadState()
    end
    if SkillType and SkillType.FARMING and Player.GetLevelUncapped then
        local ok, lvl = pcall(function()
            return Player.GetLevelUncapped(SkillType.FARMING)
        end)
        if ok and type(lvl) == "number" and lvl >= 1 then
            state.farmingLevel = math.floor(lvl)
        end
    elseif id and id.Skill and id.Skill.FARMING and Player.GetSkillLevel then
        local ok, lvl = pcall(function()
            return Player.GetSkillLevel(id.Skill.FARMING)
        end)
        if ok and type(lvl) == "number" then
            state.farmingLevel = math.floor(lvl)
        end
    end

    if not questsScanned and config and config.Quest and config.Quest.FromID then
        local readAnyQuest = false
        local changedQuests = false
        for questId = 0, 500 do
            local ok, q = pcall(function()
                return config.Quest.FromID(questId)
            end)
            if ok and q ~= nil then
                local isEmpty = (q.questPoints == 0 and q.difficulty == 0 and q.isMembers == false)
                if not isEmpty and type(q.name) == "string" and q.name ~= "" then
                    readAnyQuest = true
                    if q.hasFinishedQuest == true then
                        local folded = string.gsub(string.lower(q.name), "[^%a%d]", "")
                        if folded == "myarmsbigadventure" and not state.quests.myarm then
                            state.quests.myarm = true
                            changedQuests = true
                        elseif folded == "priestinperil" and not state.quests.priest then
                            state.quests.priest = true
                            changedQuests = true
                        elseif folded == "mourningsendparti" and not state.quests.mep1 then
                            state.quests.mep1 = true
                            changedQuests = true
                        elseif (folded == "thejackofspades" or folded == "jackofspades") and not state.quests.jack_of_spades then
                            state.quests.jack_of_spades = true
                            changedQuests = true
                        elseif folded == "plaguesend" and (not state.quests.pe or not state.quests.mep1) then
                            state.quests.pe = true
                            state.quests.mep1 = true
                            changedQuests = true
                        elseif folded == "wizkid" and not state.quests.wizkid then
                            state.quests.wizkid = true
                            changedQuests = true
                        elseif folded == "lunardiplomacy" and not state.teleports.lunar then
                            state.teleports.lunar = true
                            changedQuests = true
                        elseif (folded == "afairytaleiicureaqueen" or folded == "fairytaleiicureaqueen") and not state.quests.fairy2 then
                            state.quests.fairy2 = true
                            changedQuests = true
                        elseif (folded == "afairytaleiiibattleatorksrift" or folded == "fairytaleiiibattleatorksrift") and (not state.quests.fairy3 or not state.quests.fairy2) then
                            state.quests.fairy3 = true
                            state.quests.fairy2 = true
                            changedQuests = true
                        elseif folded == "treegnomevillage" and not state.teleports.spirit then
                            state.teleports.spirit = true
                            changedQuests = true
                        end
                    end
                end
            end
        end
        if readAnyQuest then
            questsScanned = true
            if changedQuests then
                saveState()
            end
        end
    end
end

local function isOptionUnlocked(patchId, optKey)
    if optKey == "lodes" then
        return state.teleports.lodes ~= false
    end
    if optKey == "fairy" then
        if state.quests.fairy3 == true then
            return true
        end
        return (state.quests.fairy2 == true or state.teleports.fairy == true) and state.teleports.fairy_staff == true
    end
    if optKey == "nature" then
        return state.teleports.nature == true and state.amuletPatch == patchId
    end
    if optKey == "wizkid" then
        return state.quests.wizkid == true or state.teleports.wizkid == true
    end
    return state.teleports[optKey] == true
end

local function bestOwnedSeedForCategory(catKey, includeBank)
    local lvl = state.farmingLevel or (includeBank and 1 or 999)
    local best = nil
    local bestInv = 0
    local bestBank = 0
    for _, entry in ipairs(Seeds.SEEDS) do
        if entry.category == catKey and (entry.level or 1) <= lvl then
            local invCnt = backpackSeeds.byEntry[entry] or 0
            local bankCnt = includeBank and (tonumber(state.bankSeeds[tostring(entry.id)]) or 0) or 0
            if (invCnt + bankCnt) > 0 then
                if not best or (entry.level or 1) > (best.level or 1) then
                    best = entry
                    bestInv = invCnt
                    bestBank = bankCnt
                end
            end
        end
    end
    return best, bestInv, bestBank
end

local function specialPatchHasSeed(patchId, includeBank)
    local lvl = state.farmingLevel or (includeBank and 1 or 999)
    local keyword = nil
    if patchId == "sp_mush" then
        keyword = "mushroom"
    elseif patchId == "sp_bell" then
        keyword = "nightshade"
    elseif patchId == "sp_calq" then
        keyword = "calquat"
    elseif patchId == "sp_crys" then
        keyword = "crystal"
    end
    for _, entry in ipairs(Seeds.SEEDS) do
        if entry.category == "special" and (entry.level or 1) <= lvl then
            local lname = string.lower(entry.name or "")
            local matchesPatch = (keyword == nil)
                or (string.find(lname, keyword, 1, true) ~= nil)
                or (patchId == "sp_mush" and string.find(lname, "spore", 1, true) ~= nil)
                or (patchId == "sp_bell" and string.find(lname, "belladonna", 1, true) ~= nil)
            if matchesPatch then
                local invCnt = backpackSeeds.byEntry[entry] or 0
                local bankCnt = includeBank and (tonumber(state.bankSeeds[tostring(entry.id)]) or 0) or 0
                if (invCnt + bankCnt) > 0 then
                    return entry, invCnt, bankCnt
                end
            end
        end
    end
    return nil, 0, 0
end

local function bestSpecialSeedForPatch(patchId, useProfit)
    local lvl = state.farmingLevel or 1
    local keyword = nil
    if patchId == "sp_mush" then
        keyword = "mushroom"
    elseif patchId == "sp_bell" then
        keyword = "nightshade"
    elseif patchId == "sp_calq" then
        keyword = "calquat"
    elseif patchId == "sp_crys" then
        keyword = "crystal"
    end
    local best = nil
    local lowest = nil
    local bestScore = -math.huge
    for _, entry in ipairs(Seeds.SEEDS) do
        if entry.category == "special" then
            local lname = string.lower(entry.name or "")
            local matchesPatch = (keyword == nil)
                or (string.find(lname, keyword, 1, true) ~= nil)
                or (patchId == "sp_mush" and string.find(lname, "spore", 1, true) ~= nil)
                or (patchId == "sp_bell" and string.find(lname, "belladonna", 1, true) ~= nil)
            if matchesPatch then
                if not lowest or (entry.level or 1) < (lowest.level or 1) then
                    lowest = entry
                end
                if (entry.level or 1) <= lvl then
                    local score = useProfit and Seeds.EstimatedProfit(entry) or (entry.level or 1)
                    if not best or score > bestScore then
                        best = entry
                        bestScore = score
                    end
                end
            end
        end
    end
    return best or lowest
end

local function pickSeedForStop(patch)
    if state.runMode == "bank" or state.runMode == "inv" then
        local includeBank = (state.runMode == "bank")
        if patch.cat == "special" then
            return specialPatchHasSeed(patch.id, includeBank)
        end
        return bestOwnedSeedForCategory(patch.cat, includeBank)
    elseif patch.cat == "special" then
        local owned = specialPatchHasSeed(patch.id, true)
        if owned then
            return owned
        end
        return bestSpecialSeedForPatch(patch.id, state.runMode == "profit")
    elseif state.runMode == "profit" then
        local bestProfit = Seeds.BestProfitForCategory(patch.cat, state.farmingLevel or 1)
        return bestProfit
    end
    return Seeds.BestForCategory(patch.cat, state.farmingLevel or 1)
end

local function seedPotState(entry, includeBank)
    if not entry or (not entry.altId and not entry.saplingName) then
        return "ready", 0, 0
    end
    local invReady = backpackSeeds.readyByEntry[entry] or 0
    local invRaw = backpackSeeds.rawByEntry[entry] or 0
    local invSeedling = backpackSeeds.seedlingByEntry[entry] or 0
    local bankTotal = includeBank and (tonumber(state.bankSeeds[tostring(entry.id)]) or 0) or 0
    local bankRaw = includeBank and (tonumber(state.bankRawSeeds[tostring(entry.id)]) or 0) or 0
    local bankReady = math.max(0, bankTotal - bankRaw)
    local readyTotal = invReady + bankReady
    local rawTotal = invRaw + bankRaw + invSeedling
    if readyTotal > 0 then
        return "ready", readyTotal, rawTotal
    elseif invSeedling > 0 then
        return "seedling", 0, rawTotal
    elseif rawTotal > 0 then
        return "pot_first", 0, rawTotal
    end
    return "missing", 0, 0
end

local HEALTH_PRIORITY = {
    diseased = 5,
    dead = 4,
    ready = 3,
    growing = 2,
    empty = 1,
}

local function mergeSpotStops(rawStops)
    local merged = {}
    local bySpot = {}
    for _, stop in ipairs(rawStops) do
        local p = stop.patch
        local spotKey = p.spot or p.id
        local existing = bySpot[spotKey]
        if not existing then
            local catShort = Seeds.CategoryLabel(p.cat):gsub("s$", "")
            local group = {
                patch = p,
                patches = { p },
                catLabels = { catShort },
                best = stop.best,
                bankBetter = stop.bankBetter,
                health = stop.health,
                isProtected = stop.isProtected,
                name = p.name,
            }
            bySpot[spotKey] = group
            table.insert(merged, group)
        else
            table.insert(existing.patches, p)
            local catShort = Seeds.CategoryLabel(p.cat):gsub("s$", "")
            table.insert(existing.catLabels, catShort)
            if stop.best.secs < existing.best.secs then
                existing.best = stop.best
                existing.bankBetter = stop.bankBetter
            end
            local curPri = HEALTH_PRIORITY[existing.health] or 0
            local newPri = HEALTH_PRIORITY[stop.health] or 0
            if newPri > curPri then
                existing.health = stop.health
            end
            existing.isProtected = existing.isProtected and stop.isProtected
            existing.name = p.spotName or existing.patch.name
        end
    end
    return merged
end

local function getPatchLiveStatus(patchId)
    local h = state.patchHealth[patchId]
    if h == "ready" or h == "diseased" or h == "dead" or h == "growing" or h == "empty" then
        return h
    end
    for _, rec in ipairs(state.autoTimers) do
        if rec.patchId == patchId and rec.health then
            return rec.health
        end
    end
    return nil
end

local function computeRoute()
    local reachable, locked = {}, {}
    local totalSec = 0
    local totalSelected = 0
    local skippedProtected = 0
    local includeBank = (state.runMode ~= "inv")
    local skipProtected = true

    if state.activeRunType == "harvest" then
        for _, patch in ipairs(PATCHES) do
            local health = getPatchLiveStatus(patch.id)
            if health == "ready" or health == "diseased" or health == "dead" then
                local isProtected = (state.protectedPatches[patch.id] == true or patch.diseaseFree == true)
                local best = nil
                local bestBank = nil
                for _, opt in ipairs(patch.options) do
                    if isOptionUnlocked(patch.id, opt.key) then
                        if not best or opt.secs < best.secs then
                            best = opt
                        end
                    elseif state.bankGear[opt.key] == true then
                        if opt.key ~= "nature" or state.amuletPatch == patch.id then
                            if not bestBank or opt.secs < bestBank.secs then
                                bestBank = opt
                            end
                        end
                    end
                end
                if best then
                    local fasterBank = (bestBank and bestBank.secs < best.secs) and bestBank or nil
                    table.insert(reachable, {
                        patch = patch,
                        best = best,
                        bankBetter = fasterBank,
                        health = health,
                        isProtected = isProtected,
                    })
                else
                    totalSelected = totalSelected + 1
                    table.insert(locked, { patch = patch, reason = "No teleport" })
                end
            end
        end

        table.sort(reachable, function(a, b)
            return a.best.secs < b.best.secs
        end)

        reachable = mergeSpotStops(reachable)
        for _, stop in ipairs(reachable) do
            totalSec = totalSec + stop.best.secs
            totalSelected = totalSelected + 1
        end
        return reachable, locked, totalSec, totalSelected, 0, {}
    end

    for _, patch in ipairs(PATCHES) do
        local catEnabled = (state.runCategories[patch.cat] == true)
        local includePatch = false
        if catEnabled then
            if patch.cat == "special" then
                includePatch = (specialPatchHasSeed(patch.id, includeBank) ~= nil)
            else
                includePatch = (bestOwnedSeedForCategory(patch.cat, includeBank) ~= nil)
            end
        end

        if includePatch then
            local health = state.patchHealth[patch.id]
            local isProtected = (state.protectedPatches[patch.id] == true or patch.diseaseFree == true)
            if skipProtected and isProtected and health == "growing" then
                skippedProtected = skippedProtected + 1
            else
                local gateOk = (patch.gate == nil) or (state.quests[patch.gate] == true)
                local mqOk = (patch.miniquest == nil) or (state.miniquests[patch.miniquest] == true)
                if not gateOk then
                    totalSelected = totalSelected + 1
                    table.insert(locked, { patch = patch, reason = "Quest: " .. (patch.unlockNote or patch.gate) })
                elseif not mqOk then
                    totalSelected = totalSelected + 1
                    table.insert(locked, { patch = patch, reason = "Miniquest: " .. (patch.unlockNote or patch.miniquest) })
                else
                    local best = nil
                    local bestBank = nil
                    for _, opt in ipairs(patch.options) do
                        if isOptionUnlocked(patch.id, opt.key) then
                            if not best or opt.secs < best.secs then
                                best = opt
                            end
                        elseif state.bankGear[opt.key] == true then
                            if opt.key ~= "nature" or state.amuletPatch == patch.id then
                                if not bestBank or opt.secs < bestBank.secs then
                                    bestBank = opt
                                end
                            end
                        end
                    end
                    if best then
                        local fasterBank = (bestBank and bestBank.secs < best.secs) and bestBank or nil
                        table.insert(reachable, {
                            patch = patch,
                            best = best,
                            bankBetter = fasterBank,
                            health = health,
                            isProtected = isProtected,
                        })
                    else
                        totalSelected = totalSelected + 1
                        table.insert(locked, { patch = patch, reason = "No teleport" })
                    end
                end
            end
        end
    end

    table.sort(reachable, function(a, b)
        return a.best.secs < b.best.secs
    end)

    local capByCat = {}
    for _, cat in ipairs(Seeds.CATEGORIES) do
        if cat.key ~= "special" then
            local bestEntry, invCnt, bankCnt = bestOwnedSeedForCategory(cat.key, includeBank)
            local perStop = (cat.key == "allotment") and 6 or ((bestEntry and bestEntry.perPatch) or 1)
            capByCat[cat.key] = math.floor((invCnt + (includeBank and bankCnt or 0)) / perStop)
        end
    end
    local usedByCat = {}
    local capped = {}
    for _, stop in ipairs(reachable) do
        local c = stop.patch.cat
        if c == "special" then
            table.insert(capped, stop)
        else
            local maxStops = capByCat[c] or 0
            local used = usedByCat[c] or 0
            if used < maxStops then
                usedByCat[c] = used + 1
                table.insert(capped, stop)
            end
        end
    end
    reachable = capped

    local catCounts = {}
    for _, stop in ipairs(reachable) do
        local c = stop.patch.cat
        catCounts[c] = (catCounts[c] or 0) + 1
    end

    reachable = mergeSpotStops(reachable)

    for _, stop in ipairs(reachable) do
        totalSec = totalSec + stop.best.secs
        totalSelected = totalSelected + 1
    end

    return reachable, locked, totalSec, totalSelected, skippedProtected, catCounts
end

local function formatGp(n)
    local abs = math.abs(math.floor(n or 0))
    local sign = (n or 0) < 0 and "-" or ""
    if abs >= 1000000 then
        return string.format("%s%.1fM", sign, abs / 1000000)
    elseif abs >= 1000 then
        return string.format("%s%.1fk", sign, abs / 1000)
    end
    return string.format("%s%dgp", sign, abs)
end

local function getPlayerTile()
    if not Player or not Player.IsAvailable then
        return nil, nil, 0
    end
    local ok, tx, tz, lvl = pcall(function()
        if not Player.IsAvailable() then
            return nil, nil, 0
        end
        local ent = Player.GetEntity and Player.GetEntity() or nil
        if ent and ent.position then
            return math.floor((ent.position.x or 0) / 512), math.floor((ent.position.z or 0) / 512), math.floor(ent.level or 0)
        end
        if Player.GetCoordGrid then
            local cg = Player.GetCoordGrid()
            if cg and cg.x and cg.z then
                return math.floor(cg.x), math.floor(cg.z), math.floor(cg.level or 0)
            end
        end
        return nil, nil, 0
    end)
    if ok and tx and tz then
        return tx, tz, lvl
    end
    return nil, nil, 0
end

local function formatGps(patch)
    if not patch or not patch.x or not patch.z then
        return "GPS: Tile coords unavailable"
    end
    local px, pz = getPlayerTile()
    if not px or not pz then
        return string.format("GPS Target: Tile (%d, %d)", patch.x, patch.z)
    end
    local dx = patch.x - px
    local dz = patch.z - pz
    local dist = math.max(math.abs(dx), math.abs(dz))
    if dist <= 6 then
        return string.format("GPS: ARRIVED at %s (%d, %d)", patch.name, patch.x, patch.z)
    end
    local ns = dz > 3 and "N" or (dz < -3 and "S" or "")
    local ew = dx > 3 and "E" or (dx < -3 and "W" or "")
    local dir = ns .. ew
    if dir == "" then
        dir = math.abs(dx) > math.abs(dz) and (dx > 0 and "E" or "W") or (dz > 0 and "N" or "S")
    end
    return string.format("GPS: Go %s %d tiles -> (%d, %d)", dir, dist, patch.x, patch.z)
end

local function healthTagForStop(stop)
    local h = stop.health
    if h == "diseased" then
        return " [DISEASED - CURE!]"
    elseif h == "dead" then
        return " [DEAD - CLEAR]"
    elseif h == "ready" then
        return " [READY]"
    elseif h == "growing" then
        return stop.isProtected and " [Protected]" or " [Growing - Unprotected]"
    elseif h == "empty" then
        return " [Empty]"
    end
    return ""
end

local activeHintSig = nil

local function makeCoordGrid(level, tx, tz)
    if not CoordGrid or not CoordGrid.new then
        return nil
    end
    local gx = math.floor(tonumber(tx) or 0)
    local gz = math.floor(tonumber(tz) or 0)
    local msx = math.floor(gx / 64)
    local msz = math.floor(gz / 64)
    return CoordGrid.new(level or 0, msx, msz, gx - msx * 64, gz - msz * 64)
end

local function clearTargetHint()
    activeHintSig = nil
    if not HintList then
        return
    end
    pcall(function()
        if HintList.RemoveArrow then
            HintList.RemoveArrow("rs3_farming_helper:arrow")
            HintList.RemoveArrow("rs3_farming_helper:pointer")
        end
        if HintList.RemovePolygon then
            HintList.RemovePolygon("rs3_farming_helper:map")
        end
    end)
end

local function updateTargetHint(patch)
    if not patch or not patch.x or not patch.z or not HintList then
        clearTargetHint()
        return
    end
    local sig = tostring(patch.id) .. ":" .. tostring(patch.x) .. ":" .. tostring(patch.z)
    if sig == activeHintSig then
        return
    end
    clearTargetHint()
    local ok = pcall(function()
        if HintList.AddArrow and CoordFine and CoordFine.new then
            HintList.AddArrow({
                name = "rs3_farming_helper:arrow",
                coordFine = CoordFine.new(0, patch.x * 512 + 256, 900, patch.z * 512 + 256),
                arrowID = 0,
            })
            if id and id.Model and type(id.Model.YELLOW_HINT_ARROW_SMALL) == "number" and id.Model.YELLOW_HINT_ARROW_SMALL >= 0 then
                HintList.AddArrow({
                    name = "rs3_farming_helper:pointer",
                    coordFine = CoordFine.new(0, patch.x * 512 + 256, 0, patch.z * 512 + 256),
                    pointerModelID = id.Model.YELLOW_HINT_ARROW_SMALL,
                })
            end
        end
        local cg = makeCoordGrid(0, patch.x, patch.z)
        if HintList.AddPolygon and cg then
            HintList.AddPolygon({
                name = "rs3_farming_helper:map",
                coordGrid = cg,
                polygon = { -6, 6, 6, 6, 6, -6, -6, -6 },
                drawOnWorldMap = true,
                drawOnMiniMap = true,
                fillRGBA = 0xFFD70088,
                outlineRGBA = 0xFFD700FF,
            })
        end
    end)
    if ok then
        activeHintSig = sig
    end
end

local activeShopKey = nil
local shopMapBtns = {}

local function resolveShopCoords(deal)
    if deal and deal.recommend == "Grand Exchange" then
        return { x = 3164, z = 3487, label = "Grand Exchange" }
    end
    local lowStore = string.lower(tostring(deal and deal.store or ""))
    if string.find(lowStore, "catherby", 1, true) then
        return { x = 2800, z = 3463, label = "Vanessa's Farming Shop (Catherby)" }
    elseif string.find(lowStore, "wyson", 1, true) or string.find(lowStore, "falador park", 1, true) then
        return { x = 3026, z = 3379, label = "Wyson the Gardener (Falador Park)" }
    elseif string.find(lowStore, "mandrith", 1, true) or string.find(lowStore, "wildy", 1, true) then
        return { x = 3095, z = 3503, label = "Mandrith (Edgeville)" }
    elseif string.find(lowStore, "taverley", 1, true) or string.find(lowStore, "falador tree", 1, true) then
        return { x = 2936, z = 3440, label = "Taverley Farming Shop" }
    elseif string.find(lowStore, "draynor", 1, true) or string.find(lowStore, "olivia", 1, true) then
        return { x = 3080, z = 3250, label = "Olivia's Seed Stall (Draynor)" }
    end
    return { x = 3080, z = 3250, label = "Olivia's Seed Stall (Draynor)" }
end

local function clearShopMapHint()
    activeShopKey = nil
    for _, b in ipairs(shopMapBtns) do
        pcall(function()
            if b and b.SetActive then
                b:SetActive(false)
            end
        end)
    end
    if not HintList then
        return
    end
    pcall(function()
        if HintList.RemoveArrow then
            HintList.RemoveArrow("rs3_farming_helper:shop_arrow")
        end
        if HintList.RemovePolygon then
            HintList.RemovePolygon("rs3_farming_helper:shop_map")
        end
    end)
end

local function toggleShopMapMarker(deal, clickedBtn)
    local coords = resolveShopCoords(deal)
    local key = tostring(deal and deal.seed and deal.seed.id or coords.label) .. ":" .. tostring(coords.x) .. ":" .. tostring(coords.z)
    if activeShopKey == key then
        clearShopMapHint()
        return
    end
    clearShopMapHint()
    activeShopKey = key
    if clickedBtn then
        pcall(function()
            if clickedBtn.SetActive then
                clickedBtn:SetActive(true)
            end
        end)
    end
    if not HintList then
        return
    end
    pcall(function()
        if HintList.AddArrow and CoordFine and CoordFine.new then
            HintList.AddArrow({
                name = "rs3_farming_helper:shop_arrow",
                coordFine = CoordFine.new(0, coords.x * 512 + 256, 900, coords.z * 512 + 256),
                arrowID = 0,
            })
        end
        local cg = makeCoordGrid(0, coords.x, coords.z)
        if HintList.AddPolygon and cg then
            HintList.AddPolygon({
                name = "rs3_farming_helper:shop_map",
                coordGrid = cg,
                polygon = { -8, 8, 8, 8, 8, -8, -8, -8 },
                drawOnWorldMap = true,
                drawOnMiniMap = true,
                fillRGBA = 0x19C9DE88,
                outlineRGBA = 0x19C9DEFF,
            })
        end
    end)
end

local function syncBuiltPatchesFromState()
    if state.patchHealth["c_men"] ~= nil then
        state.miniquests.menaphos_cactus = true
    end
    if state.patchHealth["c_ana"] ~= nil then
        state.miniquests.anachronia_cactus = true
    end
    for _, rec in ipairs(state.autoTimers) do
        if rec.patchId == "c_men" then
            state.miniquests.menaphos_cactus = true
        elseif rec.patchId == "c_ana" then
            state.miniquests.anachronia_cactus = true
        end
    end
end

local function formatVisitedAgo(ts, now)
    if type(ts) ~= "number" or type(now) ~= "number" or ts <= 0 or ts > now then
        return ""
    end
    local diff = math.floor(now - ts)
    if diff > 30 * 86400 then
        return ""
    elseif diff < 60 then
        return "visited just now"
    elseif diff < 3600 then
        return string.format("visited %dm ago", math.floor(diff / 60))
    end
    return string.format("visited %dh ago", math.floor(diff / 3600))
end

local function refreshUiInner()
    if not mainWindow then
        return
    end
    syncBuiltPatchesFromState()
    local reachable, locked, totalSec, totalSelected, skippedProtected, catCounts = computeRoute()
    local now = nowSeconds()

    local totalSteps = #reachable
    local cur = math.max(1, math.floor(state.currentStep or 1))
    if totalSteps == 0 then
        cur = 1
    elseif cur > totalSteps + 1 then
        cur = totalSteps + 1
    end
    local doneSteps = math.min(totalSteps, math.max(0, cur - 1))
    local pct = totalSteps > 0 and math.floor((doneSteps * 100) / totalSteps) or 0

    if uiRefs.runModeBtn and uiRefs.runModeBtn.content then
        local modeLabel = "Mode: By Level"
        if state.runMode == "bank" then
            modeLabel = "Mode: Auto (Bank)"
        elseif state.runMode == "inv" then
            modeLabel = "Mode: Auto (Inv Only)"
        elseif state.runMode == "profit" then
            modeLabel = "Mode: Profit (GE)"
        end
        uiRefs.runModeBtn.content.content = modeLabel
    end

    if uiRefs.plantRunBtn and uiRefs.plantRunBtn.SetActive then
        local isPlant = (state.activeRunType ~= "harvest")
        if uiRefs.plantRunBtn.active ~= isPlant then
            uiRefs.plantRunBtn:SetActive(isPlant)
        end
    end
    if uiRefs.harvestRunBtn and uiRefs.harvestRunBtn.SetActive then
        local isHarvest = (state.activeRunType == "harvest")
        if uiRefs.harvestRunBtn.active ~= isHarvest then
            uiRefs.harvestRunBtn:SetActive(isHarvest)
        end
    end

    if uiRefs.summaryText then
        local skipTxt = skippedProtected > 0 and string.format(" | %d protected skipped", skippedProtected) or ""
        local runTag = (state.activeRunType == "harvest") and "[HARVEST] " or "[PLANT] "
        uiRefs.summaryText.content = string.format(
            "%sStep %d/%d (%d%%) | %d/%d stops | ~%ds%s",
            runTag,
            math.min(cur, math.max(1, totalSteps)),
            totalSteps,
            pct,
            #reachable,
            totalSelected,
            totalSec,
            skipTxt
        )
    end

    for i = 1, #PATCHES do
        local row = uiRefs.routeRows[i]
        if row then
            local stop = reachable[i]
            if stop then
                local hTag = healthTagForStop(stop)
                local stopTitle = stop.name or stop.patch.name
                if i < cur then
                    row.content = string.format(
                        "[DONE] %d. %s - %s (%ds)",
                        i,
                        stopTitle,
                        stop.best.label,
                        stop.best.secs
                    )
                    row.rgba = COLOR_GREEN
                elseif i == cur then
                    row.content = string.format(
                        ">> %d. %s - %s (%ds)%s",
                        i,
                        stopTitle,
                        stop.best.label,
                        stop.best.secs,
                        hTag
                    )
                    row.rgba = (stop.health == "diseased" or stop.health == "dead") and COLOR_RED or COLOR_GOLD
                else
                    row.content = string.format(
                        "%d. %s - %s (%ds)%s",
                        i,
                        stopTitle,
                        stop.best.label,
                        stop.best.secs,
                        hTag
                    )
                    row.rgba = (stop.health == "diseased" or stop.health == "dead") and COLOR_RED or COLOR_NEUTRAL
                end
            else
                row.content = ""
                row.rgba = COLOR_NEUTRAL
            end
        end
    end

    if uiRefs.stepHeader and uiRefs.stepAction and uiRefs.stepGps and uiRefs.stepProtect then
        local presetText = (state.bankPreset > 0) and ("Preset #" .. tostring(state.bankPreset)) or "Bank Preset"
        local function clearStepTpIcon()
            if not uiRefs.stepTpIcon or lastStepTpSig == "" then
                return
            end
            lastStepTpSig = ""
            pcall(function()
                if uiRefs.stepTpIcon.SetTooltip then
                    uiRefs.stepTpIcon:SetTooltip(nil)
                end
                if uiRefs.stepTpIcon.root then
                    uiRefs.stepTpIcon.root.hidden = true
                end
            end)
        end

        local function setStepTpLabel(txt)
            if uiRefs.stepTpLabel then
                uiRefs.stepTpLabel.content = txt or ""
            end
        end

        local function clearStepTpItemSlot()
            if not uiRefs.stepTpItemSlot or lastStepTpItemSig == "" then
                return
            end
            lastStepTpItemSig = ""
            pcall(function()
                if uiRefs.stepTpItemSlot.SetObject then
                    uiRefs.stepTpItemSlot:SetObject(nil)
                end
                if uiRefs.stepTpItemSlot.SetTooltip then
                    uiRefs.stepTpItemSlot:SetTooltip(nil)
                end
                if uiRefs.stepTpItemSlot.root then
                    uiRefs.stepTpItemSlot.root.hidden = true
                end
            end)
        end

        local function clearStepSeedSlots()
            if uiRefs.stepPlantLabel then
                uiRefs.stepPlantLabel.content = ""
            end
            if lastStepSeedSig == "" then
                return
            end
            lastStepSeedSig = ""
            for _, slot in ipairs(uiRefs.stepSeedSlots) do
                pcall(function()
                    if slot.SetObject then
                        slot:SetObject(nil)
                    end
                    if slot.SetTooltip then
                        slot:SetTooltip(nil)
                    end
                    if slot.root then
                        slot.root.hidden = true
                    end
                end)
            end
        end

        if freeInvSlots <= 1 then
            local nextStop = (cur <= totalSteps) and reachable[cur] or nil
            uiRefs.stepHeader.content = string.format("[INVENTORY FULL] Free slots: %d", freeInvSlots)
            uiRefs.stepHeader.rgba = COLOR_RED
            if nextStop and nextStop.best and nextStop.best.key == "fairy" then
                uiRefs.stepAction.content = string.format(
                    "TP to Edgeville Lode -> Edgeville Bank (deposit & load %s), then use Edgeville Fairy Ring (%s) -> %s.",
                    presetText,
                    nextStop.best.label,
                    nextStop.name or nextStop.patch.name
                )
                uiRefs.stepGps.content = "GPS: Edgeville Bank (3094, 3491) -> Edgeville Fairy Ring (3129, 3496)"
            else
                uiRefs.stepAction.content = "Deposit produce at Bank and load " .. presetText .. " before harvesting."
                uiRefs.stepGps.content = "GPS: Use nearest Bank chest / Banker"
            end
            uiRefs.stepAction.rgba = COLOR_YELLOW
            setStepTpLabel("")
            clearStepTpIcon()
            clearStepTpItemSlot()
            clearStepSeedSlots()
            if uiRefs.stepPlant then
                uiRefs.stepPlant.content = ""
            end
            uiRefs.stepGps.rgba = COLOR_NEUTRAL
            uiRefs.stepProtect.content = (state.bankPreset > 0) and ("Active Bank Preset: #" .. tostring(state.bankPreset)) or "Tip: Set your Bank Preset in Setup."
            uiRefs.stepProtect.rgba = COLOR_NEUTRAL
            clearTargetHint()
        elseif totalSteps == 0 then
            if state.activeRunType == "harvest" then
                uiRefs.stepHeader.content = "[HARVEST] No ready/sick/dead crops (0/0)"
                uiRefs.stepHeader.rgba = COLOR_NEUTRAL
                uiRefs.stepAction.content = "Crops still growing or not scanned yet. Check Harvest tab or click Plant Run."
            else
                uiRefs.stepHeader.content = "[PLANT] No active stops (0/0)"
                uiRefs.stepHeader.rgba = COLOR_NEUTRAL
                uiRefs.stepAction.content = "Enable crop categories on Setup or carry seeds in Backpack."
            end
            uiRefs.stepAction.rgba = COLOR_NEUTRAL
            setStepTpLabel("")
            clearStepTpIcon()
            clearStepTpItemSlot()
            clearStepSeedSlots()
            if uiRefs.stepPlant then
                uiRefs.stepPlant.content = ""
            end
            uiRefs.stepGps.content = "GPS: Waiting for route"
            uiRefs.stepGps.rgba = COLOR_NEUTRAL
            uiRefs.stepProtect.content = (state.bankPreset > 0) and ("Preset #" .. tostring(state.bankPreset) .. " ready") or ""
            uiRefs.stepProtect.rgba = COLOR_NEUTRAL
            clearTargetHint()
        elseif cur > totalSteps then
            local donePrefix = (state.activeRunType == "harvest") and "[HARVEST] Run Complete!" or "[PLANT] Run Complete!"
            uiRefs.stepHeader.content = string.format("%s %d/%d (100%%)", donePrefix, totalSteps, totalSteps)
            uiRefs.stepHeader.rgba = COLOR_GREEN
            uiRefs.stepAction.content = (state.activeRunType == "harvest") and "All harvest stops done. Click Plant Run for planting." or "All patches planted. Click Reset Run."
            uiRefs.stepAction.rgba = COLOR_GREEN
            setStepTpLabel("")
            clearStepTpIcon()
            clearStepTpItemSlot()
            clearStepSeedSlots()
            if uiRefs.stepPlant then
                uiRefs.stepPlant.content = ""
            end
            uiRefs.stepGps.content = (state.bankPreset > 0) and ("Bank with Preset #" .. tostring(state.bankPreset) .. " when ready") or "GPS: Done"
            uiRefs.stepGps.rgba = COLOR_NEUTRAL
            uiRefs.stepProtect.content = ""
            uiRefs.stepProtect.rgba = COLOR_NEUTRAL
            clearTargetHint()
        else
            local activeStop = reachable[cur]
            local stopTitle = activeStop.name or activeStop.patch.name
            local stopPatches = activeStop.patches or { activeStop.patch }
            local actions = {}
            local slotItems = {}
            local protects = {}
            local seenProtect = {}
            local anyPotFirst = false
            local isHarvestRun = (state.activeRunType == "harvest")

            for _, subPatch in ipairs(stopPatches) do
                local catTag = Seeds.CategoryLabel(subPatch.cat):gsub("s$", "")
                if isHarvestRun then
                    local subHealth = getPatchLiveStatus(subPatch.id) or activeStop.health
                    if subHealth == "diseased" then
                        table.insert(actions, string.format("Cure %s", catTag))
                    elseif subHealth == "dead" then
                        table.insert(actions, string.format("Clear dead %s", catTag))
                    else
                        table.insert(actions, string.format("Harvest %s", catTag))
                    end
                else
                    local matchedSeed = pickSeedForStop(subPatch)
                    local seedName = matchedSeed and matchedSeed.name or (Seeds.CategoryLabel(subPatch.cat) .. " seed")
                    local potStatus = seedPotState(matchedSeed, state.runMode == "bank" or state.runMode == "level" or state.runMode == "profit")
                    if potStatus == "pot_first" then
                        anyPotFirst = true
                        table.insert(actions, string.format("POT & water %s (%s, 5m sapling)", seedName, catTag))
                        if matchedSeed and matchedSeed.id then
                            table.insert(slotItems, { id = matchedSeed.id, tip = string.format("Pot & water %s (%s)", seedName, catTag) })
                        end
                    elseif potStatus == "seedling" then
                        anyPotFirst = true
                        table.insert(actions, string.format("Wait for %s seedling (%s, 5m)", seedName, catTag))
                        if matchedSeed and matchedSeed.id then
                            table.insert(slotItems, { id = matchedSeed.id, tip = string.format("%s seedling (%s, ~5m)", seedName, catTag) })
                        end
                    elseif activeStop.health == "diseased" then
                        table.insert(actions, string.format("Cure + tend %s (%s)", seedName, catTag))
                        if matchedSeed and matchedSeed.id then
                            table.insert(slotItems, { id = matchedSeed.id, tip = string.format("Cure + tend %s (%s)", seedName, catTag) })
                        end
                    elseif activeStop.health == "dead" then
                        table.insert(actions, string.format("Clear dead + %s (%s)", seedName, catTag))
                        if matchedSeed and matchedSeed.id then
                            table.insert(slotItems, { id = matchedSeed.id, tip = string.format("Clear dead + %s (%s)", seedName, catTag) })
                        end
                    else
                        local qtyPrefix = (subPatch.cat == "allotment") and "6x " or ""
                        table.insert(actions, string.format("%s%s (%s)", qtyPrefix, seedName, catTag))
                        if matchedSeed and matchedSeed.id then
                            table.insert(slotItems, { id = matchedSeed.id, tip = string.format("%s%s (%s)", qtyPrefix, seedName, catTag) })
                        end
                    end

                    local protItem = (matchedSeed and matchedSeed.protect) or subPatch.defaultProtect or "Ultracompost"
                    if not seenProtect[protItem] then
                        seenProtect[protItem] = true
                        table.insert(protects, protItem)
                    end
                end
            end

            local hNote = healthTagForStop(activeStop)
            local presetTag = (state.bankPreset > 0) and (" | Preset #" .. tostring(state.bankPreset)) or ""
            local stepPrefix = isHarvestRun and "[HARVEST] " or "[PLANT] "

            uiRefs.stepHeader.content = string.format("%sStep %d/%d (%d%%)%s%s", stepPrefix, cur, totalSteps, pct, hNote, presetTag)
            uiRefs.stepHeader.rgba = (activeStop.health == "diseased" or activeStop.health == "dead") and COLOR_RED
                or (anyPotFirst and COLOR_YELLOW or (isHarvestRun and COLOR_GREEN or COLOR_GOLD))

            local actionPrefix = (isHarvestRun or anyPotFirst) and "Action" or "Plant"
            local actionBody = table.concat(actions, " + ")
            local tpKey = activeStop.best.key
            local tpLabel = (tpKey == "fairy") and ("Yanille Lode -> " .. activeStop.best.label) or activeStop.best.label
            local tpItemId = wornGearItemIds[tpKey] or invGearItemIds[tpKey]
            local tpSpriteId = resolveTeleportSprite(tpLabel, tpKey)
            local tpTip = (tpKey == "fairy") and activeStop.best.label or tpLabel
            if uiRefs.stepTpItemSlot and type(tpItemId) == "number" and tpItemId >= 0 then
                setStepTpLabel("TP:")
                clearStepTpIcon()
                local itemSig = tostring(tpItemId) .. ":" .. tostring(tpTip)
                if itemSig ~= lastStepTpItemSig then
                    lastStepTpItemSig = itemSig
                    pcall(function()
                        if uiRefs.stepTpItemSlot.root then
                            uiRefs.stepTpItemSlot.root.hidden = false
                        end
                        if uiRefs.stepTpItemSlot.SetObject then
                            uiRefs.stepTpItemSlot:SetObject({ id = math.floor(tpItemId) })
                        end
                        if uiRefs.stepTpItemSlot.SetTooltip then
                            uiRefs.stepTpItemSlot:SetTooltip(tpTip)
                        end
                    end)
                end
                uiRefs.stepAction.content = stopTitle
            elseif uiRefs.stepTpIcon and tpSpriteId then
                setStepTpLabel("TP:")
                clearStepTpItemSlot()
                local tpSig = tostring(tpSpriteId) .. ":" .. tostring(tpTip)
                if tpSig ~= lastStepTpSig then
                    lastStepTpSig = tpSig
                    pcall(function()
                        if uiRefs.stepTpIcon.root then
                            uiRefs.stepTpIcon.root.hidden = false
                        end
                        if uiRefs.stepTpIcon.SetSprite then
                            uiRefs.stepTpIcon:SetSprite(tpSpriteId)
                        elseif uiRefs.stepTpIcon.root then
                            uiRefs.stepTpIcon.root.sprite = tpSpriteId
                        end
                        if uiRefs.stepTpIcon.SetTooltip then
                            uiRefs.stepTpIcon:SetTooltip(tpTip)
                        end
                        if uiRefs.stepTpIcon.root then
                            uiRefs.stepTpIcon.root.clickthrough = false
                        end
                    end)
                end
                pcall(function()
                    if uiRefs.stepTpItemSlot and uiRefs.stepTpItemSlot.root and uiRefs.stepTpIcon.root and uiRefs.stepTpIcon.root.SetPos then
                        uiRefs.stepTpIcon.root:SetPos(uiRefs.stepTpItemSlot.root.x + 4, uiRefs.stepTpItemSlot.root.y + 4)
                    end
                end)
                if tpKey == "fairy" then
                    uiRefs.stepAction.content = string.format("%s -> %s", activeStop.best.label, stopTitle)
                else
                    uiRefs.stepAction.content = stopTitle
                end
            else
                setStepTpLabel("")
                clearStepTpIcon()
                clearStepTpItemSlot()
                uiRefs.stepAction.content = string.format("TP: %s -> %s", tpLabel, stopTitle)
            end
            uiRefs.stepAction.rgba = anyPotFirst and COLOR_YELLOW or COLOR_NEUTRAL

            if #uiRefs.stepSeedSlots > 0 and #slotItems > 0 then
                if uiRefs.stepPlantLabel then
                    uiRefs.stepPlantLabel.content = actionPrefix .. ":"
                    uiRefs.stepPlantLabel.rgba = anyPotFirst and COLOR_YELLOW or COLOR_GREEN
                end
                local seedSigParts = {}
                for idx = 1, #uiRefs.stepSeedSlots do
                    local spec = slotItems[idx]
                    table.insert(seedSigParts, spec and (tostring(spec.id) .. ":" .. tostring(spec.tip)) or "none")
                end
                local seedSig = table.concat(seedSigParts, "|")
                if seedSig ~= lastStepSeedSig then
                    lastStepSeedSig = seedSig
                    for idx, slot in ipairs(uiRefs.stepSeedSlots) do
                        local spec = slotItems[idx]
                    pcall(function()
                        if spec and spec.id then
                            if slot.root then
                                slot.root.hidden = false
                            end
                            if slot.SetObject then
                                slot:SetObject({ id = math.floor(spec.id) })
                            end
                            if slot.SetTooltip then
                                slot:SetTooltip(spec.tip)
                            end
                        else
                            if slot.SetObject then
                                slot:SetObject(nil)
                            end
                            if slot.SetTooltip then
                                slot:SetTooltip(nil)
                            end
                            if slot.root then
                                slot.root.hidden = true
                            end
                        end
                    end)
                    end
                end
                if uiRefs.stepPlant then
                    uiRefs.stepPlant.content = ""
                end
            else
                clearStepSeedSlots()
                if uiRefs.stepPlant then
                    uiRefs.stepPlant.content = string.format("%s: %s", actionPrefix, actionBody)
                    uiRefs.stepPlant.rgba = anyPotFirst and COLOR_YELLOW or COLOR_GREEN
                end
            end

            uiRefs.stepGps.content = formatGps(activeStop.patch)
            uiRefs.stepGps.rgba = string.find(uiRefs.stepGps.content, "ARRIVED", 1, true) and COLOR_GREEN or COLOR_YELLOW

            if isHarvestRun then
                uiRefs.stepProtect.content = "Tip: Harvest yield (or cure/clear) & note with Tool Leprechaun"
            else
                uiRefs.stepProtect.content = "Protect: " .. table.concat(protects, " | ")
            end
            uiRefs.stepProtect.rgba = COLOR_NEUTRAL
            updateTargetHint(activeStop.patch)
        end
        local sig = tostring(uiRefs.stepAction.content) .. "|" .. tostring(uiRefs.stepPlantLabel and uiRefs.stepPlantLabel.content or "") .. "|" .. tostring(uiRefs.stepPlant and uiRefs.stepPlant.content or "") .. "|" .. tostring(uiRefs.stepProtect.content) .. "|" .. tostring(cur) .. "|" .. tostring(totalSteps)
        if sig ~= lastStepLayoutSig then
            lastStepLayoutSig = sig
            if stepWindow and stepWindow.RefreshLayout then
                pcall(function()
                    stepWindow:RefreshLayout()
                end)
            end
        end
    end

    if uiRefs.lockedText then
        if totalSelected == 0 then
            if state.activeRunType == "harvest" then
                uiRefs.lockedText.content = "No ready, sick, or dead patches detected for Harvest Run."
            elseif state.runMode == "inv" then
                uiRefs.lockedText.content = "No seeds in backpack for Inv Only route."
            elseif state.runMode == "bank" then
                uiRefs.lockedText.content = "No owned seeds found for enabled crops (open Bank once)."
            else
                uiRefs.lockedText.content = "Select crop types on Setup tab."
            end
        elseif #locked > 0 then
            local names = {}
            for _, item in ipairs(locked) do
                table.insert(names, item.patch.name .. " (" .. item.reason .. ")")
            end
            uiRefs.lockedText.content = "Locked: " .. table.concat(names, ", ")
        else
            uiRefs.lockedText.content = string.format("All %d active stops unlocked!", totalSelected)
        end
    end

    catCounts = catCounts or {}
    local neededByCat = {
        herb = catCounts.herb or 9,
        cactus = catCounts.cactus or 3,
        tree = catCounts.tree or 6,
        fruit_tree = catCounts.fruit_tree or 7,
        flower = catCounts.flower or 5,
        allotment = (catCounts.allotment or 4) * 6,
        special = catCounts.special or 1,
    }

    local checkLines = {}
    if state.runMode == "inv" then
        for _, item in ipairs(backpackSeeds.list) do
            local s = item.seed
            local needed = neededByCat[s.category] or 1
            local invCnt = item.count or 0
            local pState, readyCnt, rawCnt = seedPotState(s, false)
            if pState == "pot_first" then
                table.insert(checkLines, {
                    text = string.format("[POT FIRST] %dx %s -> Pot + Water (5m)", rawCnt, s.name),
                    rgba = COLOR_YELLOW,
                })
            elseif pState == "seedling" then
                table.insert(checkLines, {
                    text = string.format("[WATERED POT] %dx %s seedling (~5m)", rawCnt, s.name),
                    rgba = COLOR_YELLOW,
                })
            else
                local showCnt = (s.altId or s.saplingName) and readyCnt or invCnt
                table.insert(checkLines, {
                    text = string.format("[INV %d/%d] %s (Lvl %d)", showCnt, needed, s.name, s.level or 1),
                    rgba = COLOR_GREEN,
                })
            end
        end
        if #checkLines == 0 then
            table.insert(checkLines, { text = "No farming seeds in backpack.", rgba = COLOR_NEUTRAL })
        end
    elseif state.runMode == "bank" then
        for _, cat in ipairs(Seeds.CATEGORIES) do
            if state.runCategories[cat.key] == true then
                local bestOwned, invCnt, bankCnt = bestOwnedSeedForCategory(cat.key, true)
                if bestOwned then
                    local needed = neededByCat[cat.key] or 1
                    local pState, readyTotal, rawTotal = seedPotState(bestOwned, true)
                    if pState == "pot_first" then
                        table.insert(checkLines, {
                            text = string.format("[POT FIRST] %dx %s -> Pot + Water (5m)", rawTotal, bestOwned.name),
                            rgba = COLOR_YELLOW,
                        })
                    elseif pState == "seedling" then
                        table.insert(checkLines, {
                            text = string.format("[WATERED POT] %dx %s seedling (~5m)", rawTotal, bestOwned.name),
                            rgba = COLOR_YELLOW,
                        })
                    elseif invCnt >= needed then
                        table.insert(checkLines, {
                            text = string.format("[INV %d/%d] %s (Lvl %d)", invCnt, needed, bestOwned.name, bestOwned.level or 1),
                            rgba = COLOR_GREEN,
                        })
                    else
                        table.insert(checkLines, {
                            text = string.format("[BANK %d] %s [%d/%d]", bankCnt, bestOwned.name, invCnt, needed),
                            rgba = COLOR_YELLOW,
                        })
                    end
                end
            end
        end
        if #checkLines == 0 then
            table.insert(checkLines, { text = "Open Bank once to detect bank seeds.", rgba = COLOR_NEUTRAL })
        end
    else
        local lvl = state.farmingLevel or 1
        for _, cat in ipairs(Seeds.CATEGORIES) do
            if state.runCategories[cat.key] == true then
                local best, estProfit
                if state.runMode == "profit" then
                    best, estProfit = Seeds.BestProfitForCategory(cat.key, lvl)
                else
                    best = Seeds.BestForCategory(cat.key, lvl)
                end
                if best then
                    local needed = neededByCat[cat.key] or 1
                    local invCnt = backpackSeeds.byEntry[best] or 0
                    local bankCnt = tonumber(state.bankSeeds[tostring(best.id)]) or 0
                    local profitTag = (state.runMode == "profit") and (" (" .. formatGp(estProfit) .. "/patch)") or string.format(" (Lvl %d)", best.level or 1)
                    if invCnt >= needed then
                        table.insert(checkLines, {
                            text = string.format("[INV %d/%d] %s%s", invCnt, needed, best.name, profitTag),
                            rgba = COLOR_GREEN,
                        })
                    elseif bankCnt > 0 then
                        table.insert(checkLines, {
                            text = string.format("[BANK %d] %s [%d/%d]%s", bankCnt, best.name, invCnt, needed, profitTag),
                            rgba = COLOR_YELLOW,
                        })
                    else
                        table.insert(checkLines, {
                            text = string.format("[%d/%d] %s%s", invCnt, needed, best.name, profitTag),
                            rgba = COLOR_RED,
                        })
                    end
                end
            end
        end
        if #checkLines == 0 then
            table.insert(checkLines, { text = "Enable crop types on Setup tab.", rgba = COLOR_NEUTRAL })
        end
    end

    for i = 1, 7 do
        local crow = uiRefs.checklistRows[i]
        if crow then
            local rowData = checkLines[i]
            if rowData then
                crow.content = rowData.text
                crow.rgba = rowData.rgba or COLOR_NEUTRAL
            else
                crow.content = ""
                crow.rgba = COLOR_NEUTRAL
            end
        end
    end

    for i = 1, 20 do
        local arow = uiRefs.autoTimerRows[i]
        if arow then
            local rec = state.autoTimers[i]
            if rec then
                local stText = "GROWING"
                local stColor = COLOR_YELLOW
                if rec.health == "ready" then
                    stText = "FULLY GROWN"
                    stColor = COLOR_GREEN
                elseif rec.health == "diseased" then
                    stText = "SICK"
                    stColor = COLOR_RED
                elseif rec.health == "dead" then
                    stText = "DEAD"
                    stColor = COLOR_RED
                end
                local pStr = (rec.patchId and state.protectedPatches[rec.patchId]) and " [PROT]" or ""
                local vStr = formatVisitedAgo(rec.visitedAt, now)
                local vSuffix = (vStr ~= "") and (" (" .. vStr .. ")") or ""
                arow.content = string.format("%d. %s: %s%s%s", i, rec.label or "Crop", stText, pStr, vSuffix)
                arow.rgba = stColor
            elseif i == 1 and #state.autoTimers == 0 then
                arow.content = "Plant any crop or stand near a planted patch."
                arow.rgba = COLOR_NEUTRAL
            else
                arow.content = ""
                arow.rgba = COLOR_NEUTRAL
            end
        end
    end

    for i, rule in ipairs(GEAR_RULES) do
        local grow = uiRefs.gearRows[i]
        if grow then
            local req = rule.requiredPieces or 1
            local wornCnt = 0
            if type(wornGearPieces[rule.key]) == "table" then
                for _ in pairs(wornGearPieces[rule.key]) do
                    wornCnt = wornCnt + 1
                end
            end
            local carriedMap = {}
            if type(wornGearPieces[rule.key]) == "table" then
                for pk in pairs(wornGearPieces[rule.key]) do
                    carriedMap[pk] = true
                end
            end
            if type(invGearPieces[rule.key]) == "table" then
                for pk in pairs(invGearPieces[rule.key]) do
                    carriedMap[pk] = true
                end
            end
            local carriedCnt = 0
            for _ in pairs(carriedMap) do
                carriedCnt = carriedCnt + 1
            end
            local totalMap = {}
            for pk in pairs(carriedMap) do
                totalMap[pk] = true
            end
            if type(state.bankGearPieces[rule.key]) == "table" then
                for pk in pairs(state.bankGearPieces[rule.key]) do
                    totalMap[pk] = true
                end
            end
            local totalCnt = 0
            for _ in pairs(totalMap) do
                totalCnt = totalCnt + 1
            end

            if carriedCnt >= req then
                if wornCnt >= req then
                    grow.content = "[EQUIP] " .. rule.label
                elseif wornCnt > 0 then
                    grow.content = "[EQUIP+INV] " .. rule.label
                else
                    grow.content = "[INV] " .. rule.label
                end
                grow.rgba = COLOR_GREEN
            elseif req > 1 and carriedCnt > 0 then
                if totalCnt >= req then
                    grow.content = "[BANK (" .. tostring(carriedCnt) .. "/" .. tostring(req) .. ")] " .. rule.label
                    grow.rgba = COLOR_YELLOW
                else
                    grow.content = "[PARTIAL " .. tostring(carriedCnt) .. "/" .. tostring(req) .. "] " .. rule.label
                    grow.rgba = COLOR_RED
                end
            elseif totalCnt >= req or (req == 1 and state.bankGear[rule.key] == true) then
                grow.content = "[BANK] " .. rule.label
                grow.rgba = COLOR_YELLOW
            else
                grow.content = "[MISSING] " .. rule.label
                grow.rgba = COLOR_RED
            end
        end
    end

    if uiRefs.presetBtn and uiRefs.presetBtn.content then
        uiRefs.presetBtn.content.content = (state.bankPreset > 0) and ("Preset #" .. tostring(state.bankPreset)) or "Preset: None"
    end
    if uiRefs.buildStatusText then
        uiRefs.buildStatusText.content = string.format(
            "Buildable Patches (Auto): Menaphos Cactus [%s] | Anachronia Cactus [%s]",
            state.miniquests.menaphos_cactus and "Built" or "Unbuilt",
            state.miniquests.anachronia_cactus and "Built" or "Unbuilt"
        )
    end
    if uiRefs.integrationStatusText then
        local geplConnected = (type(gepl) == "table" and (type(gepl.getLatest) == "function" or type(gepl.getPrice) == "function"))
        uiRefs.integrationStatusText.content = string.format(
            "GE Prices (GEPL): %s",
            geplConnected and "Connected" or "Static fallback"
        )
    end

    if uiRefs.accountText then
        local accStr = state.playerName and state.playerName or "Offline"
        local lvlStr = state.farmingLevel and tostring(state.farmingLevel) or "N/A (offline)"
        uiRefs.accountText.content = "Account: " .. accStr .. " | Farming Level: " .. lvlStr
    end
    if uiRefs.questStatusText then
        uiRefs.questStatusText.content = string.format(
            "Quests (Auto): My Arm [%s] | Plague's End [%s] | Priest [%s] | MEP1 [%s] | Jack of Spades [%s] | Wiz Kid [%s]",
            state.quests.myarm and "Yes" or "No",
            state.quests.pe and "Yes" or "No",
            state.quests.priest and "Yes" or "No",
            state.quests.mep1 and "Yes" or "No",
            state.quests.jack_of_spades and "Yes" or "No",
            state.quests.wizkid and "Yes" or "No"
        )
    end
end

local function refreshUi()
    local ok, err = pcall(refreshUiInner)
    if not ok then
        print("[Farming Patch Planner] refreshUi error: " .. tostring(err))
        if uiRefs.summaryText then
            pcall(function()
                uiRefs.summaryText.content = "Error: " .. tostring(err)
            end)
        end
    end
end

local function clearAllTimers()
    state.autoTimers = {}
    state.protectedPatches = {}
    state.patchHealth = {}
    if state.activeRunType == "harvest" then
        state.activeRunType = "plant"
        state.currentStep = 1
    end
    saveState()
    refreshUi()
end

local function toggleRunMode()
    if state.runMode == "level" then
        state.runMode = "bank"
    elseif state.runMode == "bank" then
        state.runMode = "inv"
    elseif state.runMode == "inv" then
        state.runMode = "profit"
    else
        state.runMode = "level"
    end
    state.currentStep = 1
    saveState()
    refreshUi()
end

local function cycleBankPreset()
    state.bankPreset = (state.bankPreset + 1) % 19
    saveState()
    refreshUi()
end

local function prevStep()
    if state.currentStep > 1 then
        state.currentStep = state.currentStep - 1
        saveState()
        refreshUi()
    end
end

local function nextStep()
    local reachable = computeRoute()
    if state.currentStep <= #reachable then
        state.currentStep = state.currentStep + 1
        saveState()
        refreshUi()
    end
end

local function resetRunSteps()
    state.currentStep = 1
    saveState()
    refreshUi()
end

local function setWindowVisible(win, visible)
    if not win then
        return
    end
    pcall(function()
        if visible then
            if type(win.Show) == "function" then
                win:Show()
            elseif type(win.SetVisible) == "function" then
                win:SetVisible(true)
            end
        else
            if type(win.Hide) == "function" then
                win:Hide()
            elseif type(win.SetVisible) == "function" then
                win:SetVisible(false)
            elseif type(win.Close) == "function" then
                win:Close()
            end
        end
    end)
end

local function startPlantRun()
    state.activeRunType = "plant"
    state.currentStep = 1
    state.showStepWindow = true
    setWindowVisible(stepWindow, true)
    saveState()
    refreshUi()
end

local function startHarvestRun()
    state.activeRunType = "harvest"
    state.currentStep = 1
    state.showStepWindow = true
    setWindowVisible(stepWindow, true)
    saveState()
    refreshUi()
end

local function toggleStepWindow()
    state.showStepWindow = not state.showStepWindow
    setWindowVisible(stepWindow, state.showStepWindow)
    saveState()
end

local function createPrettyWindow(gameArea, opts, startCategory)
    local baseCat = tonumber(startCategory) or 41
    for cat = baseCat, baseCat + 20 do
        local winOpts = {}
        for k, v in pairs(opts) do
            winOpts[k] = v
        end
        winOpts.categoryID = cat
        local ok, win = pcall(function()
            return prettyui.Window.new(gameArea, winOpts)
        end)
        if ok and win then
            return win
        end
    end
    local fallbackOpts = {}
    for k, v in pairs(opts) do
        fallbackOpts[k] = v
    end
    fallbackOpts.categoryID = "auto"
    local ok, win = pcall(function()
        return prettyui.Window.new(gameArea, fallbackOpts)
    end)
    if ok and win then
        return win
    end
    return nil
end

local function buildStepWindow(gameArea)
    stepWindow = createPrettyWindow(gameArea, {
        title = "Current Step",
        x = 500,
        y = 60,
        width = 440,
        height = 235,
        resizable = true,
        minWidth = 280,
        minHeight = 140,
        maxWidth = 1000,
        maxHeight = 500,
        scrollable = true,
        onClose = function()
            state.showStepWindow = false
            saveState()
        end,
    }, 41)
    if not stepWindow then
        return
    end
    uiRefs.stepHeader = stepWindow:AddText({ text = "Step 1: Loading...", maxLines = 1, width = 0, widthAnchor = 1.0, colour = COLOR_GOLD })
    uiRefs.stepTpLabel = nil
    uiRefs.stepTpItemSlot = nil
    uiRefs.stepTpIcon = nil
    if type(stepWindow.AddItemSlot) == "function" then
        pcall(function()
            uiRefs.stepTpLabel = stepWindow:AddText({ text = "TP:", width = 52, colour = COLOR_GOLD })
            uiRefs.stepTpItemSlot = stepWindow:AddItemSlot(nil, { inline = true, clickthrough = false })
            if uiRefs.stepTpItemSlot and uiRefs.stepTpItemSlot.root then
                uiRefs.stepTpItemSlot.root.hidden = true
            end
        end)
    end
    if uiRefs.stepTpItemSlot then
        uiRefs.stepAction = stepWindow:AddText({ text = "Loading instructions...", inline = true, width = 280 })
        local initTpSprite = (id and id.Sprite and id.Sprite.RS3_ICON_WORLDMAP_LODESTONE) or nil
        if type(stepWindow.AddSprite) == "function" and initTpSprite ~= nil then
            pcall(function()
                uiRefs.stepTpIcon = stepWindow:AddSprite(initTpSprite, { absolute = true, x = 74, y = 44, width = 32, height = 32 })
                if uiRefs.stepTpIcon and uiRefs.stepTpIcon.root then
                    uiRefs.stepTpIcon.root.hidden = true
                end
            end)
        end
    else
        uiRefs.stepAction = stepWindow:AddText({ text = "Loading instructions...", width = 0, widthAnchor = 1.0 })
    end
    uiRefs.stepSeedSlots = {}
    if type(stepWindow.AddItemSlot) == "function" then
        pcall(function()
            uiRefs.stepPlantLabel = stepWindow:AddText({ text = "Plant:", width = 52, colour = COLOR_GREEN })
            uiRefs.stepSeedSlots[1] = stepWindow:AddItemSlot(nil, { inline = true, clickthrough = false })
            uiRefs.stepSeedSlots[2] = stepWindow:AddItemSlot(nil, { inline = true, clickthrough = false })
            uiRefs.stepSeedSlots[3] = stepWindow:AddItemSlot(nil, { inline = true, clickthrough = false })
            for _, s in ipairs(uiRefs.stepSeedSlots) do
                if s and s.root then
                    s.root.hidden = true
                end
            end
        end)
    end
    uiRefs.stepPlant = stepWindow:AddText({ text = "", width = 0, widthAnchor = 1.0, colour = COLOR_GREEN })
    uiRefs.stepGps = stepWindow:AddText({ text = "GPS: Scanning location...", width = 0, widthAnchor = 1.0, colour = COLOR_YELLOW })
    uiRefs.stepProtect = stepWindow:AddText({ text = "Protect: --", width = 0, widthAnchor = 1.0 })
    stepWindow:AddSimpleButton("Prev", prevStep, { width = 64 })
    stepWindow:AddSimpleButton("Next", nextStep, { inline = true, width = 64 })
    setWindowVisible(stepWindow, state.showStepWindow)
end

local function buildPrettyUi()
    if not prettyui or not ui or not id or not id.Component then
        return
    end
    local ok, gameArea = pcall(function()
        return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    end)
    if not ok or not gameArea then
        return
    end

    buildStepWindow(gameArea)

    local skillIconSprite = (id and id.Sprite and id.Sprite.SKILL_FARMING) or nil
    mainWindow = createPrettyWindow(gameArea, {
        title = "Farming Patch Planner",
        icon = skillIconSprite,
        x = 60,
        y = 60,
        width = 430,
        height = 560,
        resizable = true,
        minWidth = 360,
        minHeight = 380,
        maxWidth = 860,
        maxHeight = 820,
        scrollable = false,
        rowBackgroundColours = { 0x24211EFF, 0x2E2825FF },
        onClose = function()
            windowVisible = false
            saveState()
        end,
    }, 42)
    if not mainWindow then
        return
    end

    local tabs = mainWindow:AddTabs({
        { text = "Plant" },
        { text = "Harvest" },
        { text = "Spots" },
        { text = "Setup" },
    }, {
        height = 0,
        heightAnchor = 1.0,
        scrollable = true,
        activeIndex = 1,
    })

    -- Tab 1: Plant (Planting Run)
    local pRun = tabs:GetPage(1)
    if skillIconSprite and type(pRun.AddSprite) == "function" then
        pcall(function()
            pRun:AddSprite(skillIconSprite, { width = 22, height = 22 })
        end)
        uiRefs.summaryText = pRun:AddText({ text = "Loading route...", inline = true, width = 330, maxLines = 1 })
    else
        uiRefs.summaryText = pRun:AddText({ text = "Loading route...", maxLines = 1 })
    end
    uiRefs.runModeBtn = pRun:AddSimpleButton("Mode: By Level", toggleRunMode, { width = 184 })
    uiRefs.plantRunBtn = pRun:AddSimpleButton("Plant Run", startPlantRun, { inline = true, width = 100, toggleable = true, active = (state.activeRunType ~= "harvest") })
    pRun:AddSimpleButton("Prev", prevStep, { width = 56 })
    pRun:AddSimpleButton("Next", nextStep, { inline = true, width = 56 })
    pRun:AddSimpleButton("Reset Run", resetRunSteps, { inline = true, width = 88 })
    pRun:AddSimpleButton("Step Box", toggleStepWindow, { inline = true, width = 84 })
    pRun:AddDivider()
    pRun:AddTitle("Seed Checklist (Inv & Bank)")
    for i = 1, 7 do
        uiRefs.checklistRows[i] = pRun:AddText({ text = "", maxLines = 1 })
    end
    pRun:AddTitle("Route")
    for i = 1, #PATCHES do
        uiRefs.routeRows[i] = pRun:AddText({ text = "" })
    end

    -- Tab 2: Harvest (Harvest Run / Patch Status)
    local pTimers = tabs:GetPage(2)
    uiRefs.harvestRunBtn = pTimers:AddSimpleButton("Start Harvest Run", startHarvestRun, { width = 152, toggleable = true, active = (state.activeRunType == "harvest") })
    pTimers:AddSimpleButton("Clear", clearAllTimers, { inline = true, width = 80 })
    pTimers:AddDivider()
    pTimers:AddTitle("Harvest Run (Auto)")
    for i = 1, 20 do
        local initText = (i == 1) and "Plant any crop or stand near a planted patch." or ""
        uiRefs.autoTimerRows[i] = pTimers:AddText({ text = initText, maxLines = 1 })
    end

    -- Tab 3: Spots & Buy Guide (NPC vs GE)
    local pSpots = tabs:GetPage(3)
    pSpots:AddTitle("Buy Guide (NPC Store vs GE)")
    pSpots:AddText({ text = "Hubs: Draynor Seed Stall (Olivia) | Catherby & Taverley Shops | GE", colour = COLOR_GOLD })
    shopMapBtns = {}
    for _, deal in ipairs(Seeds.NpcShopDeals()) do
        local c = (deal.recommend == "NPC Store") and COLOR_GREEN or COLOR_YELLOW
        pSpots:AddText({
            text = string.format("%s: NPC %s vs GE %s", deal.seed.name, formatGp(deal.npcPrice), formatGp(deal.gePrice)),
            width = 300,
            colour = c,
        })
        local shopBtn = nil
        shopBtn = pSpots:AddSimpleButton("Map", function()
            toggleShopMapMarker(deal, shopBtn)
        end, { inline = true, width = 52, toggleable = true, active = false })
        table.insert(shopMapBtns, shopBtn)
    end
    pSpots:AddDivider()
    pSpots:AddTitle("All RS3 Crop Patches")
    for _, line in ipairs(CROP_SUMMARY) do
        pSpots:AddText(line)
    end

    -- Tab 4: Setup
    local pSetup = tabs:GetPage(4)
    uiRefs.accountText = pSetup:AddText({ text = "Account: -- | Farming Level: --", maxLines = 1 })

    pSetup:AddTitle("Bank Preset")
    uiRefs.presetBtn = pSetup:AddSimpleButton("Preset: None", cycleBankPreset, { width = 128 })

    pSetup:AddTitle("Run Crops (Checklist)")
    for idx, cat in ipairs(Seeds.CATEGORIES) do
        local ckey = cat.key
        local btn = pSetup:AddSimpleButton(cat.label, function(_, active)
            state.runCategories[ckey] = active == true
            state.currentStep = 1
            saveState()
            refreshUi()
        end, { inline = ((idx - 1) % 3 ~= 0), toggleable = true, active = (state.runCategories[ckey] == true) })
        uiRefs.catBtns[ckey] = btn
    end

    pSetup:AddTitle("Requirements, Teleports & Bonuses")
    uiRefs.questStatusText = pSetup:AddText({ text = "Quests (Auto): Scanning...", width = 0, widthAnchor = 1.0, colour = COLOR_NEUTRAL })
    uiRefs.buildStatusText = pSetup:AddText({ text = "Buildable Patches (Auto): Menaphos Cactus [Unbuilt] | Anachronia Cactus [Unbuilt]", width = 0, widthAnchor = 1.0, colour = COLOR_NEUTRAL })
    uiRefs.integrationStatusText = pSetup:AddText({ text = "GE Prices (GEPL): Checking...", width = 0, widthAnchor = 1.0, colour = COLOR_NEUTRAL })
    uiRefs.lockedText = pSetup:AddText({ text = "", width = 0, widthAnchor = 1.0, colour = 0xAFA27FFF })
    for i, rule in ipairs(GEAR_RULES) do
        uiRefs.gearRows[i] = pSetup:AddText({ text = "[MISSING] " .. rule.label, colour = COLOR_RED, maxLines = 1 })
    end

    mainWindow:Show()
    windowVisible = true
end

local function toggleMainWindow()
    if not mainWindow then
        buildPrettyUi()
        refreshUi()
        return
    end
    if windowVisible then
        pcall(function()
            mainWindow:Hide()
        end)
        windowVisible = false
    else
        pcall(function()
            mainWindow:Show()
        end)
        windowVisible = true
        refreshUi()
    end
end

local function destroyContentView()
    if contentView then
        pcall(function()
            contentView:Destroy()
        end)
        contentView = nil
    end
end

local function mountContentLayer(event)
    destroyContentView()
    local ok, err = pcall(function()
        if not prettyui or not prettyui.SimpleView or not event or not event.component then
            return
        end
        local component = event.component
        contentView = prettyui.SimpleView.new(component, {
            categoryID = "auto",
            width = component.width,
            height = component.height,
        })
        local skillIcon = (id and id.Sprite and id.Sprite.SKILL_FARMING) or nil
        if skillIcon and type(contentView.AddSprite) == "function" then
            contentView:AddSprite(skillIcon, { width = 24, height = 24 })
            contentView:AddTitle({ text = "Farming Patch Planner", inline = true })
        else
            contentView:AddTitle("Farming Patch Planner")
        end
        contentView:AddSimpleButton("Show / Hide Window", toggleMainWindow)
    end)
    if not ok then
        print("[Farming Patch Planner] ContentLayerReady error: " .. tostring(err))
        destroyContentView()
    end
end

local function computeRemainingCropSec(stageMin, stages, currentStage, now, health)
    local modeMin = GROWTH_MODES[state.growthIndex]
    local fallbackStageMin = stageMin or (modeMin > 0 and (modeMin / 4) or 20)
    return Growth.ComputeRemainingSec(fallbackStageMin, stages, currentStage, now, health)
end

local function nearestPatchId(px, pz, expectedCat)
    if not px or not pz then
        return nil
    end
    local bestId = nil
    local bestDist = 999999
    for _, p in ipairs(PATCHES) do
        if expectedCat == nil or p.cat == expectedCat then
            local d = math.abs((p.x or 0) - px) + math.abs((p.z or 0) - pz)
            if d < bestDist then
                bestDist = d
                bestId = p.id
            end
        end
    end
    if bestId == nil and expectedCat ~= nil then
        for _, p in ipairs(PATCHES) do
            local d = math.abs((p.x or 0) - px) + math.abs((p.z or 0) - pz)
            if d < bestDist then
                bestDist = d
                bestId = p.id
            end
        end
    end
    return (bestDist <= 25) and bestId or nil
end

local function assessPatchHealth(childName, cfgName, parentName)
    local low = string.lower(tostring(childName or "") .. " " .. tostring(cfgName or ""))
    local lowParent = string.lower(tostring(parentName or ""))
    if string.find(low, "disease", 1, true) or string.find(low, "blight", 1, true) then
        return "diseased"
    elseif string.find(low, "dead", 1, true) or string.find(low, "wither", 1, true) then
        return "dead"
    elseif string.find(low, "ready", 1, true) or string.find(low, "fullygrown", 1, true)
        or string.find(low, "flowering", 1, true) or string.find(low, "ripe", 1, true) then
        return "ready"
    elseif low == "" or string.find(low, "weed", 1, true) or string.find(low, "empty", 1, true)
        or string.lower(tostring(childName or "")) == lowParent then
        return "empty"
    end
    return "growing"
end

local function onChatMessage(chatEvent)
    local ok, rawMsg = pcall(function()
        return chatEvent and chatEvent.chatMessage or nil
    end)
    if not ok or type(rawMsg) ~= "string" or rawMsg == "" then
        return
    end
    local clean = string.lower((string.gsub(rawMsg, "<[^>]*>", "")))
    local px, pz = getPlayerTile()
    local nearId = nearestPatchId(px, pz)
    if nearId == "c_men" then
        state.miniquests.menaphos_cactus = true
    elseif nearId == "c_ana" then
        state.miniquests.anachronia_cactus = true
    end

    -- Detect crop protection payment to gardener
    if string.find(clean, "look after", 1, true) or string.find(clean, "watch over", 1, true)
        or string.find(clean, "protect", 1, true) then
        if nearId then
            state.protectedPatches[nearId] = true
            saveState()
            refreshUi()
        end
        return
    end

    if string.find(clean, "cleared this patch", 1, true) or string.find(clean, "is now empty", 1, true) then
        if nearId then
            state.protectedPatches[nearId] = nil
            state.patchHealth[nearId] = "empty"
            saveState()
            refreshUi()
        end
        return
    end

    if string.find(clean, "you plant", 1, true) == nil then
        return
    end
    if string.find(clean, "plant pot", 1, true) ~= nil or string.find(clean, "plantpot", 1, true) ~= nil then
        return
    end

    local matchedRule = Growth.MatchRule(clean)
    local matchedLabel = matchedRule and matchedRule.label or "Planted Crop"
    local matchedStageMin = matchedRule and matchedRule.stageMin or nil
    local matchedStages = matchedRule and matchedRule.stages or 4

    local now = nowSeconds()
    if nearId then
        state.protectedPatches[nearId] = nil
        state.patchHealth[nearId] = "growing"
    end
    table.insert(state.autoTimers, 1, {
        patchId = nearId,
        label = matchedLabel,
        health = "growing",
        stage = 0,
        startedAt = now,
        visitedAt = now,
        durationSec = computeRemainingCropSec(matchedStageMin, matchedStages, 0, now, "growing"),
        snapped = true,
    })
    while #state.autoTimers > 20 do
        table.remove(state.autoTimers)
    end
    local reachable = computeRoute()
    if state.currentStep <= #reachable then
        state.currentStep = state.currentStep + 1
    end
    saveState()
    refreshUi()
end

local function getPlayerCoordGrid()
    if not Player or not Player.IsAvailable then
        return nil
    end
    local ok, cg = pcall(function()
        if not Player.IsAvailable() then
            return nil
        end
        if Player.GetCoordGrid then
            local direct = Player.GetCoordGrid()
            if direct ~= nil then
                return direct
            end
        end
        local ent = Player.GetEntity and Player.GetEntity() or nil
        if not ent then
            return nil
        end
        if ent.coordGrid ~= nil then
            return ent.coordGrid
        end
        local pos = ent.position
        if pos and CoordGrid and CoordGrid.new then
            local tx = math.floor((pos.x or 0) / 512)
            local tz = math.floor((pos.z or 0) / 512)
            local lvl = math.floor(ent.level or pos.level or 0)
            local msx = math.floor(tx / 64)
            local msz = math.floor(tz / 64)
            return CoordGrid.new(lvl, msx, msz, tx - msx * 64, tz - msz * 64)
        end
        return nil
    end)
    if ok then
        return cg
    end
    return nil
end

local function scanNearbyPatches()
    if not LocList or not LocList.ByDistance then
        return
    end
    local coord = getPlayerCoordGrid()
    if not coord then
        return
    end
    local ok, locs = pcall(function()
        return LocList.ByDistance(coord, 20, true)
    end)
    if not ok or type(locs) ~= "table" then
        return
    end

    local changed = false
    for _, loc in ipairs(locs) do
        local lok, row = pcall(function()
            if not loc or loc.isValid ~= true or loc.isMultiLoc ~= true then
                return nil
            end
            local parentCfg = loc.parentConfig
            local childCfg = loc.config
            local cg = loc.coordGrid
            if not parentCfg or not childCfg or not cg then
                return nil
            end
            local parentName = tostring(parentCfg.name or parentCfg.configName or "")
            local parentCfgName = tostring(parentCfg.configName or "")
            local childName = tostring(childCfg.name or childCfg.configName or "")
            local cfgName = tostring(childCfg.configName or "")
            local lowParentAll = string.lower(parentName .. " " .. parentCfgName)
            local lowChild = string.lower(childName)
            local lowAll = lowParentAll .. " " .. lowChild .. " " .. string.lower(cfgName)
            if string.find(lowParentAll, "lodestone", 1, true) or string.find(lowParentAll, "bank", 1, true)
                or string.find(lowParentAll, "portal", 1, true) or string.find(lowParentAll, "statue", 1, true)
                or string.find(lowParentAll, "gate", 1, true) or string.find(lowParentAll, "door", 1, true)
                or string.find(lowAll, "hops", 1, true)
                or string.find(lowAll, "bush", 1, true) or string.find(lowChild, "lodestone", 1, true) then
                return nil
            end
            if not (string.find(lowParentAll, "patch", 1, true) or string.find(lowParentAll, "farming_", 1, true)) then
                return nil
            end
            local lowCombined = lowParentAll .. " " .. lowChild
            local rule = Growth.MatchRule(lowChild .. " " .. lowParentAll)
            if not rule then
                return nil
            end
            local expectedCat = nil
            if string.find(lowParentAll, "flower", 1, true) then
                expectedCat = "flower"
            elseif string.find(lowParentAll, "allotment", 1, true) then
                expectedCat = "allotment"
            elseif string.find(lowParentAll, "herb", 1, true) then
                expectedCat = "herb"
            elseif string.find(lowParentAll, "cactus", 1, true) then
                expectedCat = "cactus"
            elseif string.find(lowParentAll, "fruit", 1, true) then
                expectedCat = "fruit_tree"
            elseif string.find(lowParentAll, "tree", 1, true) then
                expectedCat = "tree"
            end
            local health = assessPatchHealth(childName, cfgName, parentName)
            local pid = tostring(parentCfg.id or parentName)
            local cx = tonumber(cg.x) or 0
            local cz = tonumber(cg.z) or 0
            local key = pid .. ":" .. tostring(cx) .. "," .. tostring(cz)
            local nearId = nearestPatchId(cx, cz, expectedCat)
            if health == "empty" then
                if nearId then
                    for _, p in ipairs(PATCHES) do
                        if p.id == nearId and expectedCat and p.cat ~= expectedCat then
                            return nil
                        end
                    end
                end
                return { emptyPatchId = nearId }
            end
            local curStage = Growth.ExtractStage(cfgName, childName, rule.stages)
            local label = (childName ~= "" and childName ~= "null") and childName or rule.label
            return { key = key, patchId = nearId, label = label, health = health, stage = curStage, stageMin = rule.stageMin, stages = rule.stages }
        end)
        if lok and row then
            local detectedId = row.emptyPatchId or row.patchId
            if detectedId == "c_men" and not state.miniquests.menaphos_cactus then
                state.miniquests.menaphos_cactus = true
                changed = true
            elseif detectedId == "c_ana" and not state.miniquests.anachronia_cactus then
                state.miniquests.anachronia_cactus = true
                changed = true
            end
            if row.emptyPatchId then
                if state.patchHealth[row.emptyPatchId] ~= "empty" then
                    state.patchHealth[row.emptyPatchId] = "empty"
                    state.protectedPatches[row.emptyPatchId] = nil
                    changed = true
                end
            else
                if row.patchId and state.patchHealth[row.patchId] ~= row.health then
                    state.patchHealth[row.patchId] = row.health
                    changed = true
                end
                local now = nowSeconds()
                local snappedDur = computeRemainingCropSec(row.stageMin, row.stages, row.stage, now, row.health)
                local foundIdx = nil
                for idx, existing in ipairs(state.autoTimers) do
                    if existing.key == row.key then
                        foundIdx = idx
                        break
                    end
                end
                if foundIdx then
                    local rec = state.autoTimers[foundIdx]
                    local stageChanged = (rec.stage ~= row.stage)
                    if rec.visitedAt ~= now then
                        rec.visitedAt = now
                        changed = true
                    end
                    if rec.label ~= row.label or rec.health ~= row.health then
                        rec.label = row.label
                        rec.health = row.health
                        changed = true
                    end
                    if row.health == "ready" and rec.durationSec ~= 0 then
                        rec.startedAt = now
                        rec.durationSec = 0
                        rec.stage = row.stage
                        rec.snapped = true
                        changed = true
                    elseif rec.snapped ~= true or stageChanged then
                        rec.startedAt = now
                        rec.durationSec = snappedDur
                        rec.stage = row.stage
                        rec.snapped = true
                        changed = true
                    end
                else
                    table.insert(state.autoTimers, 1, {
                        key = row.key,
                        patchId = row.patchId,
                        label = row.label,
                        health = row.health,
                        stage = row.stage,
                        startedAt = now,
                        visitedAt = now,
                        durationSec = snappedDur,
                        snapped = true,
                        source = "live",
                    })
                    changed = true
                end
            end
        end
    end

    while #state.autoTimers > 20 do
        table.remove(state.autoTimers)
        changed = true
    end
    if changed then
        saveState()
        refreshUi()
    end
end

local function foldItemName(s)
    local noCharges = string.gsub(tostring(s or ""), "%s*%b()%s*$", "")
    return (string.gsub(string.lower(noCharges), "[^%a%d]", ""))
end

local function countUnionPieces(t1, t2, t3)
    local seen = {}
    local function addTable(tbl)
        if type(tbl) == "table" then
            for pk, v in pairs(tbl) do
                if v then
                    seen[pk] = true
                end
            end
        end
    end
    addTable(t1)
    addTable(t2)
    addTable(t3)
    local n = 0
    for _ in pairs(seen) do
        n = n + 1
    end
    return n
end

local function matchGearKeys(cfgName, dispName, outGear, outPieces, itemId, outItemIds)
    local fCfg = foldItemName(cfgName)
    local fDisp = foldItemName(dispName)
    local pieceKey = (fDisp ~= "" and fDisp or fCfg)
    for _, rule in ipairs(GEAR_RULES) do
        for _, pat in ipairs(rule.patterns) do
            if (fCfg ~= "" and string.find(fCfg, pat, 1, true) ~= nil)
                or (fDisp ~= "" and string.find(fDisp, pat, 1, true) ~= nil) then
                outGear[rule.key] = true
                if outItemIds and type(itemId) == "number" and itemId >= 0 then
                    if not outItemIds[rule.key]
                        or string.find(fDisp, "hat", 1, true) ~= nil
                        or string.find(fDisp, "hood", 1, true) ~= nil
                        or string.find(fDisp, "head", 1, true) ~= nil then
                        outItemIds[rule.key] = math.floor(itemId)
                    end
                end
                if outPieces and pieceKey ~= "" then
                    if not outPieces[rule.key] then
                        outPieces[rule.key] = {}
                    end
                    outPieces[rule.key][pieceKey] = true
                end
                break
            end
        end
    end
end

local function scanContainer(candidateNames)
    local result = {
        byId = {},
        byEntry = {},
        rawByEntry = {},
        seedlingByEntry = {},
        readyByEntry = {},
        list = {},
        gear = {},
        gearPieces = {},
        gearItemIds = {},
        loaded = false,
        hasSlots = false,
        freeSlots = 28,
    }
    if not Inventory or not Inventory.Find or not config or not config.Inv then
        return result
    end
    pcall(function()
        local invObj = nil
        for _, invName in ipairs(candidateNames) do
            local invType = config.Inv[invName]
            if invType ~= nil then
                local found = Inventory.Find(invType)
                if found ~= nil then
                    invObj = found
                    break
                end
            end
        end
        if not invObj or not invObj.GetSlots then
            return
        end
        local slots = invObj:GetSlots()
        if type(slots) ~= "table" then
            return
        end
        result.hasSlots = true
        local usedSlots = 0
        for _, slot in ipairs(slots) do
            local count = tonumber(slot and slot.count) or 0
            local obj = slot and slot.obj or nil
            local itemId = obj and tonumber(obj.id) or nil
            if count > 0 and itemId and itemId >= 0 then
                result.loaded = true
                usedSlots = usedSlots + 1
                local cfgName = obj.configName and tostring(obj.configName) or ""
                local dispName = obj.name and tostring(obj.name) or ""
                local isPlaceholder = (slot.isPlaceholder == true)
                    or (obj.isPlaceholder == true)
                    or (obj.placeholder == true)
                    or (string.find(string.upper(cfgName), "PLACEHOLDER", 1, true) ~= nil)
                    or (string.find(string.lower(dispName), "placeholder", 1, true) ~= nil)
                if not isPlaceholder then
                    matchGearKeys(cfgName, dispName, result.gear, result.gearPieces, itemId, result.gearItemIds)
                    local seedEntry = Seeds.MatchItem(itemId, cfgName, dispName)
                    if seedEntry then
                        local mid = math.floor(itemId)
                        result.byId[mid] = (result.byId[mid] or 0) + count
                        result.byEntry[seedEntry] = (result.byEntry[seedEntry] or 0) + count
                        local potKind = Seeds.IsTreeSaplingItem(seedEntry, itemId, cfgName, dispName)
                        if potKind == "seed" then
                            result.rawByEntry[seedEntry] = (result.rawByEntry[seedEntry] or 0) + count
                        elseif potKind == "seedling" then
                            result.seedlingByEntry[seedEntry] = (result.seedlingByEntry[seedEntry] or 0) + count
                        else
                            result.readyByEntry[seedEntry] = (result.readyByEntry[seedEntry] or 0) + count
                        end
                    end
                end
            end
        end
        result.freeSlots = math.max(0, 28 - usedSlots)
        for _, entry in ipairs(Seeds.SEEDS) do
            local cnt = result.byEntry[entry]
            if cnt and cnt > 0 then
                table.insert(result.list, { seed = entry, count = cnt })
            end
        end
    end)
    return result
end

local function scanContainers()
    local nextWorn = scanContainer({ "WORN", "WORNITEMS", "WORN_ITEMS", "WORN_INV", "WORN_EQUIPMENT", "EQUIPMENT", "EQUIP", "EQUIPPED" })
    local nextInv = scanContainer({ "INV", "BACKPACK", "INVENTORY" })

    if nextWorn.hasSlots then
        wornGear = nextWorn.gear
        wornGearPieces = nextWorn.gearPieces
        wornGearItemIds = nextWorn.gearItemIds
    end
    if nextInv.hasSlots then
        invGear = nextInv.gear
        invGearPieces = nextInv.gearPieces
        invGearItemIds = nextInv.gearItemIds
        backpackSeeds = nextInv
        freeInvSlots = nextInv.freeSlots
    end

    for _, rule in ipairs(GEAR_RULES) do
        local k = rule.key
        local req = rule.requiredPieces or 1
        local carriedCount = countUnionPieces(wornGearPieces[k], invGearPieces[k])
        state.teleports[k] = (carriedCount >= req)
        if state.bankGearPieces[k] ~= nil then
            local totalCount = countUnionPieces(wornGearPieces[k], invGearPieces[k], state.bankGearPieces[k])
            state.bankGear[k] = (totalCount >= req and carriedCount < req) and true or nil
        elseif carriedCount >= req then
            state.bankGear[k] = nil
        end
    end

    local nextBank = scanContainer({ "BANK" })
    if nextBank.loaded then
        local newSeedsCache = {}
        local newRawCache = {}
        for _, item in ipairs(nextBank.list) do
            local keyId = tostring(item.seed.id)
            newSeedsCache[keyId] = item.count
            local rawCnt = nextBank.rawByEntry[item.seed] or 0
            if rawCnt > 0 then
                newRawCache[keyId] = rawCnt
            end
        end
        local newGearPiecesCache = {}
        local newGearCache = {}
        for _, rule in ipairs(GEAR_RULES) do
            local k = rule.key
            local req = rule.requiredPieces or 1
            local bankPieces = nextBank.gearPieces[k]
            if type(bankPieces) == "table" and next(bankPieces) ~= nil then
                newGearPiecesCache[k] = bankPieces
            end
            local carriedCount = countUnionPieces(wornGearPieces[k], invGearPieces[k])
            local totalCount = countUnionPieces(wornGearPieces[k], invGearPieces[k], bankPieces)
            if totalCount >= req and carriedCount < req then
                newGearCache[k] = true
            end
        end
        local bankChanged = false
        for k, v in pairs(newSeedsCache) do
            if state.bankSeeds[k] ~= v then
                bankChanged = true
                break
            end
        end
        if not bankChanged then
            for k in pairs(state.bankSeeds) do
                if newSeedsCache[k] == nil then
                    bankChanged = true
                    break
                end
            end
        end
        if not bankChanged then
            for k, v in pairs(newRawCache) do
                if state.bankRawSeeds[k] ~= v then
                    bankChanged = true
                    break
                end
            end
        end
        if not bankChanged then
            for k in pairs(state.bankRawSeeds) do
                if newRawCache[k] == nil then
                    bankChanged = true
                    break
                end
            end
        end
        if not bankChanged then
            for k, v in pairs(newGearCache) do
                if state.bankGear[k] ~= v then
                    bankChanged = true
                    break
                end
            end
        end
        if not bankChanged then
            for k in pairs(state.bankGear) do
                if newGearCache[k] == nil then
                    bankChanged = true
                    break
                end
            end
        end
        if not bankChanged then
            for _, rule in ipairs(GEAR_RULES) do
                local k = rule.key
                local oldP = state.bankGearPieces[k] or {}
                local newP = newGearPiecesCache[k] or {}
                for pk, v in pairs(newP) do
                    if oldP[pk] ~= v then
                        bankChanged = true
                        break
                    end
                end
                if bankChanged then
                    break
                end
                for pk in pairs(oldP) do
                    if newP[pk] == nil then
                        bankChanged = true
                        break
                    end
                end
                if bankChanged then
                    break
                end
            end
        end
        if bankChanged then
            state.bankSeeds = newSeedsCache
            state.bankRawSeeds = newRawCache
            state.bankGear = newGearCache
            state.bankGearPieces = newGearPiecesCache
            saveState()
        end
    end
end

local function onServerTick()
    tickCount = tickCount + 1
    local mins = readClockMinutes()
    if mins then
        if mins ~= lastClockMinute then
            lastClockMinute = mins
            subMinuteTicks = 0
        else
            subMinuteTicks = subMinuteTicks + 1
        end
    end
    pcall(syncLiveAccount)
    if tickCount % 3 == 0 then
        pcall(scanContainers)
    end
    if tickCount % 5 == 0 then
        pcall(scanNearbyPatches)
    end
    refreshUi()
end

loadState()
syncLiveAccount()
pcall(scanContainers)
buildPrettyUi()
pcall(scanNearbyPatches)
refreshUi()

if Event and Event.ServerLogic and Event.ServerLogic.Subscribe then
    pcall(function()
        Event.ServerLogic.Subscribe("rs3_farming_helper_tick", onServerTick)
    end)
end

if Event and Event.ContentLayerReady and Event.ContentLayerReady.Subscribe then
    pcall(function()
        Event.ContentLayerReady.Subscribe("rs3_farming_helper_content", mountContentLayer)
    end)
end

if Event and Event.ChatMessage and Event.ChatMessage.Subscribe then
    pcall(function()
        Event.ChatMessage.Subscribe("rs3_farming_helper_chat", onChatMessage)
    end)
end

function PluginShutdown()
    saveState()
    clearTargetHint()
    clearShopMapHint()
    if Event and Event.ServerLogic and Event.ServerLogic.Unsubscribe then
        pcall(function()
            Event.ServerLogic.Unsubscribe("rs3_farming_helper_tick")
        end)
    end
    if Event and Event.ContentLayerReady and Event.ContentLayerReady.Unsubscribe then
        pcall(function()
            Event.ContentLayerReady.Unsubscribe("rs3_farming_helper_content")
        end)
    end
    if Event and Event.ChatMessage and Event.ChatMessage.Unsubscribe then
        pcall(function()
            Event.ChatMessage.Unsubscribe("rs3_farming_helper_chat")
        end)
    end
    destroyContentView()
    if stepWindow then
        pcall(function()
            stepWindow:Destroy()
        end)
        stepWindow = nil
    end
    if mainWindow then
        pcall(function()
            mainWindow:Destroy()
        end)
        mainWindow = nil
    end
end

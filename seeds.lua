-- RS3 Farming Seeds & Saplings Catalog:
-- item IDs, configNames, Farming levels, crop protection payments,
-- NPC store prices vs estimated GE prices, and Profit Mode rankings.

local Seeds = {}
local livePriceResolver = nil

function Seeds.SetPriceResolver(fn)
    if type(fn) == "function" then
        livePriceResolver = fn
    else
        livePriceResolver = nil
    end
end

local function resolveGePrice(itemId, fallback)
    if livePriceResolver and itemId then
        local ok, price = pcall(livePriceResolver, itemId)
        if ok and type(price) == "number" and price > 0 then
            return math.floor(price)
        end
    end
    return fallback or 0
end

Seeds.CATEGORIES = {
    { key = "herb", label = "Herbs" },
    { key = "tree", label = "Trees" },
    { key = "fruit_tree", label = "Fruit Trees" },
    { key = "cactus", label = "Cactus" },
    { key = "flower", label = "Flowers" },
    { key = "allotment", label = "Allotments" },
    { key = "special", label = "Special" },
}

Seeds.SEEDS = {
    -- Herbs (all 20 RS3 herb seeds - Ultracompost recommended; no gardener payment)
    { id = 5291, config = "GUAM_SEED", name = "Guam seed", category = "herb", level = 9, perPatch = 1, protect = "Ultracompost", geSeed = 280, geProduce = 650, avgYield = 8, npcShop = { store = "Vinesweeper / Farming Shop", price = 500 } },
    { id = 5292, config = "MARRENTILL_SEED", name = "Marrentill seed", category = "herb", level = 14, perPatch = 1, protect = "Ultracompost", geSeed = 220, geProduce = 420, avgYield = 8 },
    { id = 5293, config = "TARROMIN_SEED", name = "Tarromin seed", category = "herb", level = 19, perPatch = 1, protect = "Ultracompost", geSeed = 240, geProduce = 550, avgYield = 8 },
    { id = 5294, config = "HARRALANDER_SEED", name = "Harralander seed", category = "herb", level = 26, perPatch = 1, protect = "Ultracompost", geSeed = 500, geProduce = 980, avgYield = 8 },
    { id = 6311, config = "VILLAGE_RARE_TUBER", name = "Gout tuber", category = "herb", level = 29, perPatch = 1, protect = "Ultracompost", geSeed = 850000, geProduce = 1800, avgYield = 2 },
    { id = 5295, config = "RANARR_SEED", name = "Ranarr seed", category = "herb", level = 32, perPatch = 1, protect = "Ultracompost", geSeed = 14500, geProduce = 3200, avgYield = 8 },
    { id = 12176, config = "LORE_SPIRIT_WEED_SEED", name = "Spirit weed seed", category = "herb", level = 36, perPatch = 1, protect = "Ultracompost", geSeed = 5200, geProduce = 2400, avgYield = 8 },
    { id = 5296, config = "TOADFLAX_SEED", name = "Toadflax seed", category = "herb", level = 38, perPatch = 1, protect = "Ultracompost", geSeed = 12000, geProduce = 4900, avgYield = 8 },
    { id = 5297, config = "IRIT_SEED", name = "Irit seed", category = "herb", level = 44, perPatch = 1, protect = "Ultracompost", geSeed = 4200, geProduce = 3400, avgYield = 8 },
    { id = 14870, config = "WERGALI_SEED", name = "Wergali seed", category = "herb", level = 46, perPatch = 1, protect = "Ultracompost", geSeed = 2100, geProduce = 1600, avgYield = 8 },
    { id = 5298, config = "AVANTOE_SEED", name = "Avantoe seed", category = "herb", level = 50, perPatch = 1, protect = "Ultracompost", geSeed = 13500, geProduce = 5800, avgYield = 8 },
    { id = 5299, config = "KWUARM_SEED", name = "Kwuarm seed", category = "herb", level = 56, perPatch = 1, protect = "Ultracompost", geSeed = 15000, geProduce = 6200, avgYield = 8 },
    { id = 37952, config = "BLOODWEED_SEED", name = "Bloodweed seed", category = "herb", level = 57, perPatch = 1, protect = "Ultracompost (Wildy)", geSeed = 26000, geProduce = 16500, avgYield = 7, npcShop = { store = "Mandrith (Wildy Diary)", price = 25000 } },
    { id = 5300, config = "SNAPDRAGON_SEED", name = "Snapdragon seed", category = "herb", level = 62, perPatch = 1, protect = "Ultracompost", geSeed = 22000, geProduce = 6800, avgYield = 8 },
    { id = 5301, config = "CADANTINE_SEED", name = "Cadantine seed", category = "herb", level = 67, perPatch = 1, protect = "Ultracompost", geSeed = 14000, geProduce = 5400, avgYield = 8 },
    { id = 5302, config = "LANTADYME_SEED", name = "Lantadyme seed", category = "herb", level = 73, perPatch = 1, protect = "Ultracompost", geSeed = 18000, geProduce = 6900, avgYield = 8 },
    { id = 48201, config = "ARBUCK_SEED", name = "Arbuck seed", category = "herb", level = 77, perPatch = 1, protect = "Ultracompost", geSeed = 42000, geProduce = 12800, avgYield = 8 },
    { id = 5303, config = "DWARF_WEED_SEED", name = "Dwarf weed seed", category = "herb", level = 79, perPatch = 1, protect = "Ultracompost", geSeed = 24000, geProduce = 7900, avgYield = 8 },
    { id = 5304, config = "TORSTOL_SEED", name = "Torstol seed", category = "herb", level = 85, perPatch = 1, protect = "Ultracompost", geSeed = 28000, geProduce = 7400, avgYield = 8 },
    { id = 21621, config = "FELLSTALK_SEED", name = "Fellstalk seed", category = "herb", level = 91, perPatch = 1, protect = "Ultracompost", geSeed = 29000, geProduce = 9800, avgYield = 8 },

    -- Wood Trees
    { id = 5370, altId = 5312, config = "ACORN", saplingName = "Oak sapling", name = "Oak sapling", category = "tree", level = 15, perPatch = 1, protect = "1 Basket of tomatoes", geSeed = 950, geProduce = 0, avgYield = 0, npcShop = { store = "Taverley / Falador Tree Shop", price = 500 } },
    { id = 5371, altId = 5313, config = "WILLOW_SEED", saplingName = "Willow sapling", name = "Willow sapling", category = "tree", level = 30, perPatch = 1, protect = "1 Basket of apples", geSeed = 1800, geProduce = 0, avgYield = 0, npcShop = { store = "Coeden / Taverley Shop", price = 2000 } },
    { id = 5372, altId = 5314, config = "MAPLE_SEED", saplingName = "Maple sapling", name = "Maple sapling", category = "tree", level = 45, perPatch = 1, protect = "1 Basket of oranges", geSeed = 12500, geProduce = 0, avgYield = 0 },
    { id = 5373, altId = 5315, config = "YEW_SEED", saplingName = "Yew sapling", name = "Yew sapling", category = "tree", level = 60, perPatch = 1, protect = "10 Cactus spines", geSeed = 34000, geProduce = 0, avgYield = 0 },
    { id = 5374, altId = 5316, config = "MAGIC_TREE_SEED", saplingName = "Magic sapling", name = "Magic sapling", category = "tree", level = 75, perPatch = 1, protect = "25 Coconuts", geSeed = 148000, geProduce = 0, avgYield = 0 },
    { id = 32294, altId = 31437, config = "ELDER_TREE_SEED", saplingName = "Elder sapling", name = "Elder sapling", category = "tree", level = 90, perPatch = 1, protect = "25 Morchella mushrooms (or Ultracompost)", geSeed = 390000, geProduce = 0, avgYield = 0 },

    -- Fruit Trees
    { id = 5496, altId = 5283, config = "APPLE_TREE_SEED", saplingName = "Apple sapling", name = "Apple sapling", category = "fruit_tree", level = 27, perPatch = 1, protect = "9 Sweetcorn", geSeed = 1600, geProduce = 950, avgYield = 6, npcShop = { store = "Catherby / Coeden Shop", price = 600 } },
    { id = 5497, altId = 5284, config = "BANANA_TREE_SEED", saplingName = "Banana sapling", name = "Banana sapling", category = "fruit_tree", level = 33, perPatch = 1, protect = "4 Baskets of apples", geSeed = 2900, geProduce = 600, avgYield = 6, npcShop = { store = "Catherby / Brimhaven Shop", price = 1400 } },
    { id = 5498, altId = 5285, config = "ORANGE_TREE_SEED", saplingName = "Orange sapling", name = "Orange sapling", category = "fruit_tree", level = 39, perPatch = 1, protect = "3 Baskets of strawberries", geSeed = 4800, geProduce = 700, avgYield = 6 },
    { id = 5499, altId = 5286, config = "CURRY_TREE_SEED", saplingName = "Curry sapling", name = "Curry sapling", category = "fruit_tree", level = 42, perPatch = 1, protect = "5 Baskets of bananas", geSeed = 7200, geProduce = 900, avgYield = 6 },
    { id = 5500, altId = 5287, config = "PINEAPPLE_SEED", saplingName = "Pineapple sapling", name = "Pineapple sapling", category = "fruit_tree", level = 51, perPatch = 1, protect = "10 Watermelons", geSeed = 14000, geProduce = 1200, avgYield = 6 },
    { id = 5501, altId = 5288, config = "PAPAYA_TREE_SEED", saplingName = "Papaya sapling", name = "Papaya sapling", category = "fruit_tree", level = 57, perPatch = 1, protect = "10 Pineapples", geSeed = 28000, geProduce = 2400, avgYield = 6 },
    { id = 5502, altId = 5289, config = "PALM_TREE_SEED", saplingName = "Palm sapling", name = "Palm sapling", category = "fruit_tree", level = 68, perPatch = 1, protect = "15 Papaya fruit", geSeed = 82000, geProduce = 13500, avgYield = 6 },
    { id = 48705, altId = 48767, config = "GUARANA_SEED", saplingName = "Guarana sapling", name = "Guarana sapling", category = "fruit_tree", level = 103, perPatch = 1, protect = "5 Dragonfruit (or Ultracompost)", geSeed = 34000, geProduce = 8500, avgYield = 6 },
    { id = 48709, altId = 48769, config = "CIKU_SEED", saplingName = "Ciku sapling", name = "Ciku sapling", category = "fruit_tree", level = 108, perPatch = 1, protect = "5 Guarana (or Ultracompost)", geSeed = 46000, geProduce = 9800, avgYield = 6 },
    { id = 48707, altId = 48768, config = "CARAMBOLA_SEED", saplingName = "Carambola sapling", name = "Carambola sapling", category = "fruit_tree", level = 113, perPatch = 1, protect = "5 Ciku (or Ultracompost)", geSeed = 62000, geProduce = 12000, avgYield = 6 },

    -- Cactus
    { id = 5280, config = "CACTUS_SEED", name = "Cactus seed", category = "cactus", level = 55, perPatch = 1, protect = "6 Cadava berries", geSeed = 8500, geProduce = 7200, avgYield = 3 },
    { id = 28258, config = "POTATO_CACTUS_SEED", name = "Potato cactus seed", category = "cactus", level = 64, perPatch = 1, protect = "8 Snape grass", geSeed = 4500, geProduce = 3600, avgYield = 6 },
    { id = 28259, config = "PRICKLY_PEAR_SEED", name = "Prickly pear seed", category = "cactus", level = 70, perPatch = 1, protect = "8 Cadava berries", geSeed = 12000, geProduce = 7500, avgYield = 4 },
    { id = 48763, config = "DRAGONFRUIT_SEED", name = "Dragonfruit seed", category = "cactus", level = 81, perPatch = 1, protect = "8 Prickly pears", geSeed = 19000, geProduce = 9500, avgYield = 4 },
    { id = 48764, config = "GOLDEN_DRAGONFRUIT_SEED", name = "Golden dragonfruit seed", category = "cactus", level = 116, perPatch = 1, protect = "Ultracompost", geSeed = 52000, geProduce = 24000, avgYield = 4 },

    -- Flowers
    { id = 5096, config = "MARIGOLD_SEED", name = "Marigold seed", category = "flower", level = 2, perPatch = 1, protect = "Ultracompost + Water", geSeed = 900, geProduce = 6500, avgYield = 1, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 2 } },
    { id = 5097, config = "ROSEMARY_SEED", name = "Rosemary seed", category = "flower", level = 11, perPatch = 1, protect = "Ultracompost + Water", geSeed = 350, geProduce = 900, avgYield = 1, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 10 } },
    { id = 5098, config = "NASTURTIUM_SEED", name = "Nasturtium seed", category = "flower", level = 24, perPatch = 1, protect = "Ultracompost + Water", geSeed = 500, geProduce = 1200, avgYield = 1, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 15 } },
    { id = 5099, config = "WOAD_SEED", name = "Woad seed", category = "flower", level = 25, perPatch = 1, protect = "Ultracompost + Water", geSeed = 400, geProduce = 1100, avgYield = 3, npcShop = { store = "Wyson (Falador Park, 25gp)", price = 25 } },
    { id = 5100, config = "LIMPWURT_SEED", name = "Limpwurt seed", category = "flower", level = 26, perPatch = 1, protect = "Ultracompost + Water", geSeed = 1800, geProduce = 3900, avgYield = 4 },
    { id = 14589, config = "ATFAL_LILY_SEED", name = "White lily seed", category = "flower", level = 52, perPatch = 1, protect = "Ultracompost + Water", geSeed = 3200, geProduce = 4200, avgYield = 1 },
    { id = 58976, config = "STARBLOOM_FLOWER_SEED", name = "Starbloom flower seed", category = "flower", level = 100, perPatch = 1, protect = "Ultracompost + Water", geSeed = 16000, geProduce = 9200, avgYield = 4 },

    -- Allotments (3 seeds per patch; 6 per 2-patch farm)
    { id = 5318, config = "POTATO_SEED", name = "Potato seed", category = "allotment", level = 1, perPatch = 3, protect = "2 Onions (or Marigold)", geSeed = 120, geProduce = 300, avgYield = 9, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 2 } },
    { id = 5319, config = "ONION_SEED", name = "Onion seed", category = "allotment", level = 5, perPatch = 3, protect = "1 Potato (or Marigold)", geSeed = 140, geProduce = 320, avgYield = 9, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 3 } },
    { id = 5324, config = "CABBAGE_SEED", name = "Cabbage seed", category = "allotment", level = 7, perPatch = 3, protect = "1 Onion (or Rosemary)", geSeed = 110, geProduce = 260, avgYield = 9, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 4 } },
    { id = 5322, config = "TOMATO_SEED", name = "Tomato seed", category = "allotment", level = 12, perPatch = 3, protect = "2 Cabbages (or Marigold)", geSeed = 180, geProduce = 350, avgYield = 9, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 5 } },
    { id = 5320, config = "SWEETCORN_SEED", name = "Sweetcorn seed", category = "allotment", level = 20, perPatch = 3, protect = "10 Jute fibres (or Scarecrow)", geSeed = 450, geProduce = 620, avgYield = 9, npcShop = { store = "Draynor Seed Stall (Olivia)", price = 15 } },
    { id = 5323, config = "STRAWBERRY_SEED", name = "Strawberry seed", category = "allotment", level = 31, perPatch = 3, protect = "1 Basket of apples (or White lily)", geSeed = 1200, geProduce = 950, avgYield = 9 },
    { id = 28262, config = "SNAPE_GRASS_SEED", name = "Snape grass seed", category = "allotment", level = 34, perPatch = 3, protect = "15 Dwellberries (or White lily)", geSeed = 3400, geProduce = 3800, avgYield = 10 },
    { id = 5321, config = "WATERMELON_SEED", name = "Watermelon seed", category = "allotment", level = 47, perPatch = 3, protect = "10 Curry leaves (or White lily)", geSeed = 2100, geProduce = 1200, avgYield = 9 },
    { id = 28261, config = "SUNCHOKE_SEED", name = "Sunchoke seed", category = "allotment", level = 87, perPatch = 3, protect = "15 Yanillian hops", geSeed = 8500, geProduce = 0, avgYield = 0 },
    { id = 28260, config = "FLY_TRAP_SEED", name = "Fly trap seed", category = "allotment", level = 93, perPatch = 3, protect = "15 Cadava berries", geSeed = 11000, geProduce = 0, avgYield = 0 },

    -- Special Patches
    { id = 5282, config = "MUSHROOM_SEED", name = "Bittercap mushroom spore", category = "special", level = 53, perPatch = 1, protect = "Ultracompost (no payment)", geSeed = 2400, geProduce = 4100, avgYield = 9 },
    { id = 5281, config = "BELLADONNA_SEED", name = "Cave nightshade seed", category = "special", level = 63, perPatch = 1, protect = "Ultracompost (wear gloves)", geSeed = 3500, geProduce = 0, avgYield = 1 },
    { id = 5503, altId = 5290, config = "CALQUAT_TREE_SEED", saplingName = "Calquat sapling", name = "Calquat sapling", category = "special", level = 72, perPatch = 1, protect = "8 Poison ivy berries (Imiago)", geSeed = 4800, geProduce = 1600, avgYield = 6 },
    { id = 21620, config = "MORCHELLA_MUSHROOM_SEED", name = "Morchella mushroom spore", category = "special", level = 74, perPatch = 1, protect = "Ultracompost (no payment)", geSeed = 21000, geProduce = 5800, avgYield = 9 },
    { id = 48765, config = "STINKSHROOM_SEED", name = "Stinkshroom spore", category = "special", level = 80, perPatch = 1, protect = "Ultracompost (no payment)", geSeed = 3200, geProduce = 2200, avgYield = 9 },
    { id = 5375, altId = 5317, config = "SPIRIT_TREE_SEED", saplingName = "Spirit sapling", name = "Spirit sapling", category = "special", level = 83, perPatch = 1, protect = "5 Monkey nuts + 1 Banana + 1 Ground tooth", geSeed = 0, geProduce = 0, avgYield = 0 },
    { id = 48766, config = "TOMBSHROOM_SEED", name = "Tombshroom spore", category = "special", level = 90, perPatch = 1, protect = "Ultracompost (no payment)", geSeed = 9500, geProduce = 4400, avgYield = 9 },
    { id = 32264, config = "CRYSTAL_TREE_SEED", name = "Crystal acorn", category = "special", level = 94, perPatch = 1, protect = "Never dies", geSeed = 0, geProduce = 0, avgYield = 0 },
}

local BY_ID = {}
local BY_CONFIG = {}
local BY_FOLDED = {}

local function fold(s)
    return (string.gsub(string.lower(tostring(s or "")), "[^%a%d]", ""))
end

for _, entry in ipairs(Seeds.SEEDS) do
    if entry.id then
        BY_ID[entry.id] = entry
    end
    if entry.altId and not BY_ID[entry.altId] then
        BY_ID[entry.altId] = entry
    end
    if entry.config then
        BY_CONFIG[string.upper(entry.config)] = entry
    end
    if entry.name then
        BY_FOLDED[fold(entry.name)] = entry
    end
    if entry.saplingName then
        BY_FOLDED[fold(entry.saplingName)] = entry
    end
end

function Seeds.ByItemId(itemId)
    if type(itemId) ~= "number" then
        return nil
    end
    return BY_ID[math.floor(itemId)]
end

function Seeds.MatchItem(itemId, configName, displayName)
    if type(configName) == "string" and configName ~= "" then
        local byCfg = BY_CONFIG[string.upper(configName)]
        if byCfg then
            return byCfg
        end
    end
    if type(displayName) == "string" and displayName ~= "" then
        local byFold = BY_FOLDED[fold(displayName)]
        if byFold then
            return byFold
        end
        local lowDisp = string.lower(displayName)
        local looksLikeSeed = (string.find(lowDisp, "seed", 1, true) ~= nil)
            or (string.find(lowDisp, "sapling", 1, true) ~= nil)
            or (string.find(lowDisp, "seedling", 1, true) ~= nil)
            or (string.find(lowDisp, "spore", 1, true) ~= nil)
            or (string.find(lowDisp, "acorn", 1, true) ~= nil)
        if not looksLikeSeed then
            return nil
        end
    end
    return Seeds.ByItemId(itemId)
end

function Seeds.EstimatedProfit(entry)
    if not entry then
        return 0
    end
    local rev = (entry.avgYield or 1) * (entry.geProduce or 0)
    local cost = resolveGePrice(entry.id, entry.geSeed or 0)
    return math.floor(rev - cost)
end

function Seeds.BestForCategory(category, farmingLevel)
    local lvl = type(farmingLevel) == "number" and farmingLevel or 1
    local best = nil
    local lowest = nil
    for _, entry in ipairs(Seeds.SEEDS) do
        if entry.category == category then
            if not lowest or entry.level < lowest.level then
                lowest = entry
            end
            if entry.level <= lvl then
                if not best or entry.level > best.level then
                    best = entry
                end
            end
        end
    end
    return best or lowest
end

function Seeds.BestProfitForCategory(category, farmingLevel)
    local lvl = type(farmingLevel) == "number" and farmingLevel or 1
    local best = nil
    local bestProfit = -math.huge
    local lowest = nil
    for _, entry in ipairs(Seeds.SEEDS) do
        if entry.category == category then
            if not lowest or entry.level < lowest.level then
                lowest = entry
            end
            if entry.level <= lvl then
                local profit = Seeds.EstimatedProfit(entry)
                if not best or profit > bestProfit then
                    best = entry
                    bestProfit = profit
                end
            end
        end
    end
    return best or lowest, bestProfit
end

function Seeds.NpcShopDeals()
    local deals = {}
    for _, entry in ipairs(Seeds.SEEDS) do
        if entry.npcShop and entry.npcShop.price then
            local npcPrice = entry.npcShop.price
            local gePrice = resolveGePrice(entry.id, entry.geSeed or 0)
            local diff = gePrice - npcPrice
            local rec = (npcPrice <= gePrice) and "NPC Store" or "Grand Exchange"
            table.insert(deals, {
                seed = entry,
                store = entry.npcShop.store,
                npcPrice = npcPrice,
                gePrice = gePrice,
                savings = diff,
                recommend = rec,
            })
        end
    end
    table.sort(deals, function(a, b)
        return a.savings > b.savings
    end)
    return deals
end

function Seeds.IsTreeSaplingItem(entry, itemId, configName, displayName)
    if not entry or (not entry.altId and not entry.saplingName) then
        return "direct"
    end
    local numId = tonumber(itemId) and math.floor(tonumber(itemId)) or -1
    if numId == entry.id then
        return "sapling"
    end
    local fDisp = fold(displayName)
    if fDisp ~= "" then
        if string.find(fDisp, "seedling", 1, true) ~= nil then
            return "seedling"
        end
        if string.find(fDisp, "sapling", 1, true) ~= nil then
            return "sapling"
        end
    end
    if entry.altId and numId == entry.altId then
        return "seed"
    end
    if type(configName) == "string" and entry.config and string.upper(configName) == string.upper(entry.config) then
        return "seed"
    end
    return "sapling"
end

function Seeds.CategoryLabel(catKey)
    for _, cat in ipairs(Seeds.CATEGORIES) do
        if cat.key == catKey then
            return cat.label
        end
    end
    return tostring(catKey)
end

return Seeds

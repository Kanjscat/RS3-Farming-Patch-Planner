-- RS3 Farming Growth Module: per-crop stage durations, stage extraction from
-- live scene config names, and snapped remaining-time calculation.

local Growth = {}

-- Ordered specific-crop phrases first, then category fallbacks.
Growth.RULES = {
    -- Special & Specific Cactus
    { phrase = "potato cactus", label = "Potato Cactus", stageMin = 10, stages = 7 },
    { phrase = "golden dragonfruit", label = "Golden Dragonfruit", stageMin = 80, stages = 7 },
    { phrase = "dragonfruit", label = "Dragonfruit", stageMin = 80, stages = 7 },
    { phrase = "prickly pear", label = "Prickly Pear", stageMin = 80, stages = 7 },
    { phrase = "crystal tree", label = "Crystal Tree", stageMin = 80, stages = 6 },
    { phrase = "crystal acorn", label = "Crystal Tree", stageMin = 80, stages = 6 },
    { phrase = "spirit tree", label = "Spirit Tree", stageMin = 320, stages = 12 },
    { phrase = "calquat", label = "Calquat Tree", stageMin = 160, stages = 8 },
    { phrase = "belladonna", label = "Belladonna", stageMin = 80, stages = 4 },
    { phrase = "nightshade", label = "Belladonna", stageMin = 80, stages = 4 },
    { phrase = "morchella", label = "Morchella Mushroom", stageMin = 40, stages = 6 },
    { phrase = "bittercap", label = "Bittercap Mushroom", stageMin = 40, stages = 6 },
    { phrase = "stinkshroom", label = "Stinkshroom", stageMin = 40, stages = 6 },
    { phrase = "tombshroom", label = "Tombshroom", stageMin = 40, stages = 6 },

    -- Specific Wood Trees (exact RS3 stage counts * 40m)
    { phrase = "elder tree", label = "Elder Tree", stageMin = 320, stages = 14 },
    { phrase = "elder sapling", label = "Elder Tree", stageMin = 320, stages = 14 },
    { phrase = "magic tree", label = "Magic Tree", stageMin = 40, stages = 12 },
    { phrase = "magic sapling", label = "Magic Tree", stageMin = 40, stages = 12 },
    { phrase = "yew tree", label = "Yew Tree", stageMin = 40, stages = 10 },
    { phrase = "yew sapling", label = "Yew Tree", stageMin = 40, stages = 10 },
    { phrase = "maple tree", label = "Maple Tree", stageMin = 40, stages = 8 },
    { phrase = "maple sapling", label = "Maple Tree", stageMin = 40, stages = 8 },
    { phrase = "willow tree", label = "Willow Tree", stageMin = 40, stages = 6 },
    { phrase = "willow sapling", label = "Willow Tree", stageMin = 40, stages = 6 },
    { phrase = "oak tree", label = "Oak Tree", stageMin = 40, stages = 4 },
    { phrase = "oak sapling", label = "Oak Tree", stageMin = 40, stages = 4 },

    -- Specific Fruit Trees (160m * 6 stages = 16h)
    { phrase = "carambola", label = "Carambola Tree", stageMin = 160, stages = 6 },
    { phrase = "ciku", label = "Ciku Tree", stageMin = 160, stages = 6 },
    { phrase = "guarana", label = "Guarana Tree", stageMin = 160, stages = 6 },
    { phrase = "palm", label = "Palm Tree", stageMin = 160, stages = 6 },
    { phrase = "papaya", label = "Papaya Tree", stageMin = 160, stages = 6 },
    { phrase = "pineapple", label = "Pineapple Tree", stageMin = 160, stages = 6 },
    { phrase = "curry", label = "Curry Tree", stageMin = 160, stages = 6 },
    { phrase = "orange", label = "Orange Tree", stageMin = 160, stages = 6 },
    { phrase = "banana", label = "Banana Tree", stageMin = 160, stages = 6 },
    { phrase = "apple", label = "Apple Tree", stageMin = 160, stages = 6 },

    -- Specific Flowers (5m * 4 stages = 20m)
    { phrase = "starbloom", label = "Starbloom Flower", stageMin = 5, stages = 4 },
    { phrase = "white lily", label = "White Lily", stageMin = 5, stages = 4 },
    { phrase = "limpwurt", label = "Limpwurt", stageMin = 5, stages = 4 },
    { phrase = "woad", label = "Woad", stageMin = 5, stages = 4 },
    { phrase = "nasturtium", label = "Nasturtium", stageMin = 5, stages = 4 },
    { phrase = "rosemary", label = "Rosemary", stageMin = 5, stages = 4 },
    { phrase = "marigold", label = "Marigold", stageMin = 5, stages = 4 },

    -- Specific Allotments
    { phrase = "fly trap", label = "Fly Trap", stageMin = 10, stages = 20 },
    { phrase = "sunchoke", label = "Sunchoke", stageMin = 10, stages = 20 },
    { phrase = "snape grass", label = "Snape Grass", stageMin = 10, stages = 7 },
    { phrase = "watermelon", label = "Watermelon", stageMin = 10, stages = 8 },
    { phrase = "strawberry", label = "Strawberry", stageMin = 10, stages = 6 },
    { phrase = "sweetcorn", label = "Sweetcorn", stageMin = 10, stages = 6 },
    { phrase = "tomato", label = "Tomato", stageMin = 10, stages = 4 },
    { phrase = "cabbage", label = "Cabbage", stageMin = 10, stages = 4 },
    { phrase = "onion", label = "Onion", stageMin = 10, stages = 4 },
    { phrase = "potato", label = "Potato", stageMin = 10, stages = 4 },

    -- Specific Herbs (20m * 4 stages = 80m)
    { phrase = "fellstalk", label = "Fellstalk", stageMin = 20, stages = 4 },
    { phrase = "torstol", label = "Torstol", stageMin = 20, stages = 4 },
    { phrase = "dwarf weed", label = "Dwarf Weed", stageMin = 20, stages = 4 },
    { phrase = "arbuck", label = "Arbuck", stageMin = 20, stages = 4 },
    { phrase = "lantadyme", label = "Lantadyme", stageMin = 20, stages = 4 },
    { phrase = "cadantine", label = "Cadantine", stageMin = 20, stages = 4 },
    { phrase = "snapdragon", label = "Snapdragon", stageMin = 20, stages = 4 },
    { phrase = "bloodweed", label = "Bloodweed", stageMin = 20, stages = 4 },
    { phrase = "kwuarm", label = "Kwuarm", stageMin = 20, stages = 4 },
    { phrase = "avantoe", label = "Avantoe", stageMin = 20, stages = 4 },
    { phrase = "wergali", label = "Wergali", stageMin = 20, stages = 4 },
    { phrase = "irit", label = "Irit", stageMin = 20, stages = 4 },
    { phrase = "toadflax", label = "Toadflax", stageMin = 20, stages = 4 },
    { phrase = "spirit weed", label = "Spirit Weed", stageMin = 20, stages = 4 },
    { phrase = "ranarr", label = "Ranarr", stageMin = 20, stages = 4 },
    { phrase = "harralander", label = "Harralander", stageMin = 20, stages = 4 },
    { phrase = "tarromin", label = "Tarromin", stageMin = 20, stages = 4 },
    { phrase = "marrentill", label = "Marrentill", stageMin = 20, stages = 4 },
    { phrase = "guam", label = "Guam", stageMin = 20, stages = 4 },

    -- Category Fallbacks
    { phrase = "fruit tree", label = "Fruit Tree", stageMin = 160, stages = 6 },
    { phrase = "cactus", label = "Cactus", stageMin = 80, stages = 7 },
    { phrase = "mushroom", label = "Mushroom", stageMin = 40, stages = 6 },
    { phrase = "flower", label = "Flower", stageMin = 5, stages = 4 },
    { phrase = "herb", label = "Herb", stageMin = 20, stages = 4 },
    { phrase = "tree", label = "Tree", stageMin = 40, stages = 8 },
}

function Growth.MatchRule(text)
    local low = string.lower(tostring(text or ""))
    for _, rule in ipairs(Growth.RULES) do
        local pat = "%f[%a]" .. rule.phrase .. "%f[%A]"
        if string.find(low, pat) ~= nil then
            return rule
        end
    end
    return nil
end

function Growth.ExtractStage(cfgName, childName, totalStages)
    local total = math.max(1, tonumber(totalStages) or 4)
    local lowCfg = string.lower(tostring(cfgName or ""))
    local lowChild = string.lower(tostring(childName or ""))
    if string.find(lowCfg, "fullygrown", 1, true)
        or string.find(lowCfg, "ready", 1, true)
        or string.find(lowChild, "fully grown", 1, true)
        or string.find(lowChild, "ready", 1, true)
        or string.find(lowChild, "ripe", 1, true) then
        return total
    end
    local n = string.match(lowCfg, "_(%d+)$") or string.match(lowChild, "stage%s*(%d+)")
    if n then
        local val = tonumber(n)
        if val then
            return math.max(0, math.min(total, math.floor(val)))
        end
    end
    return 0
end

function Growth.ComputeRemainingSec(stageMin, totalStages, currentStage, nowSec, health)
    if health == "ready" then
        return 0
    end
    local resolvedStageMin = tonumber(stageMin) or 20
    local resolvedStages = math.max(1, tonumber(totalStages) or 4)
    local stageSec = math.max(60, resolvedStageMin * 60)
    local cur = math.max(0, math.min(resolvedStages - 1, math.floor(tonumber(currentStage) or 0)))
    local remStages = math.max(1, resolvedStages - cur)
    local now = math.floor(tonumber(nowSec) or 0)
    local remToNext = stageSec - (now % stageSec)
    if remToNext == 0 then
        remToNext = stageSec
    end
    return remToNext + (remStages - 1) * stageSec
end

return Growth

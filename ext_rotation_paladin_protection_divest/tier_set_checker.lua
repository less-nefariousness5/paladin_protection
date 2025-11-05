-- Tier Set Bonus Detection Module
-- Protection Paladin - The War Within Season 3
-- Vows of the Lucent Battalion

local M = {}
local izi = require("common/izi_sdk")

-- Hero spec keystone talents for detection
local TEMPLAR_KEYSTONE = izi.spell(431536)   -- Templar: Light's Deliverance
local LIGHTSMITH_KEYSTONE = izi.spell(433583) -- Lightsmith: Holy Armaments

-- ============================================================================
-- TIER SET ITEM IDs (TWW Season 3)
-- ============================================================================
-- Protection Paladin tier pieces for Season 3
-- Source: https://www.wowhead.com/guide/classes/paladin/protection/tier-set-bonuses-wow

local TIER_SET_ITEMS = {
    -- Vows of the Lucent Battalion (Season 3)
    -- Head
    [237619] = true,  -- Lightmane of the Lucent Battalion
    -- Shoulders
    [237617] = true,  -- Chargers of the Lucent Battalion
    -- Chest
    [237622] = true,  -- Cuirass of the Lucent Battalion
    -- Hands
    [237620] = true,  -- Protectors of the Lucent Battalion
    -- Legs
    [237618] = true,  -- Cuisses of the Lucent Battalion
}

-- ============================================================================
-- CACHE
-- ============================================================================
-- Cache tier status to avoid rechecking every frame
local tier_status_cache = {
    equipped = 0,
    has_2pc = false,
    has_4pc = false,
    last_check_time = 0,
}

local CACHE_DURATION = 1.0  -- Recalculate every 1 second

-- ============================================================================
-- CORE FUNCTIONS
-- ============================================================================

---Count how many tier pieces are currently equipped
---@param player game_object Player object
---@return integer Number of tier pieces equipped
local function count_equipped_tier_pieces(player)
    if not player or not player:is_valid() then
        return 0
    end
    
    local tier_count = 0
    
    -- Method 1: Check all equipped items
    local equipped_items = player:get_equipped_items()
    if equipped_items then
        for _, item_info in ipairs(equipped_items) do
            if item_info and item_info.object then
                local item_id = item_info.object:get_item_id()
                
                if TIER_SET_ITEMS[item_id] then
                    tier_count = tier_count + 1
                end
            end
        end
    end
    
    return tier_count
end

---Get tier set status with caching
---@param player game_object Player object
---@return table Status table with equipped count and active bonuses
function M.GetTierStatus(player)
    local current_time = core.time()
    
    -- Return cached result if still valid
    if current_time - tier_status_cache.last_check_time < CACHE_DURATION then
        return tier_status_cache
    end
    
    -- Recalculate
    local equipped = count_equipped_tier_pieces(player)
    
    tier_status_cache = {
        equipped = equipped,
        has_2pc = equipped >= 2,
        has_4pc = equipped >= 4,
        last_check_time = current_time,
    }
    
    return tier_status_cache
end

---Check if 2-piece bonus is active
---@param player game_object Player object
---@return boolean True if 2-piece is active
function M.Has2Piece(player)
    local status = M.GetTierStatus(player)
    return status.has_2pc
end

---Check if 4-piece bonus is active
---@param player game_object Player object
---@return boolean True if 4-piece is active
function M.Has4Piece(player)
    local status = M.GetTierStatus(player)
    return status.has_4pc
end

---Get count of equipped tier pieces
---@param player game_object Player object
---@return integer Number of tier pieces equipped
function M.GetEquippedCount(player)
    local status = M.GetTierStatus(player)
    return status.equipped
end

---Force cache refresh (call after equipment changes)
function M.InvalidateCache()
    tier_status_cache.last_check_time = 0
end

---Debug: Print tier status to console
---@param player game_object Player object
function M.DebugPrintStatus(player)
    local status = M.GetTierStatus(player)
    core.log(string.format("[Tier Set] Equipped: %d/5 | 2pc: %s | 4pc: %s",
        status.equipped,
        tostring(status.has_2pc),
        tostring(status.has_4pc)
    ))
end

-- ============================================================================
-- TIER SET BONUS EFFECTS
-- ============================================================================

---Check if we should prioritize abilities based on tier bonuses
---@param player game_object Player object
---@param hero_spec string "templar" or "lightsmith"
---@return table Priority modifiers
function M.GetTierPriorityModifiers(player, hero_spec)
    local status = M.GetTierStatus(player)
    local modifiers = {
        boost_empyrean_hammer = false,
        boost_hammer_of_light = false,
        boost_hammer_and_anvil = false,
        expect_masterwork = false,
    }
    
    if hero_spec == "templar" then
        -- Templar 2pc: Empyrean Hammer deals 20% increased crit damage
        --              50% chance to grant +1 Light's Deliverance stack
        if status.has_2pc then
            modifiers.boost_empyrean_hammer = true
        end
        
        -- Templar 4pc: Hammer of Light deals 35% increased damage
        --              Strikes 3 additional targets
        --              Can be cast 1 more time after Eye of Tyr
        if status.has_4pc then
            modifiers.boost_hammer_of_light = true
        end
        
    elseif hero_spec == "lightsmith" then
        -- Lightsmith 2pc: Hammer and Anvil damage +15%
        --                 Activates from Blessed Hammer/HotR at 40% effectiveness
        if status.has_2pc then
            modifiers.boost_hammer_and_anvil = true
        end
        
        -- Lightsmith 4pc: Hammer and Anvil grants Masterwork stack
        --                 Next Holy Armament Override casts Lesser Weapon on ally per stack
        if status.has_4pc then
            modifiers.expect_masterwork = true
        end
    end
    
    return modifiers
end

-- ============================================================================
-- HERO SPEC DETECTION
-- ============================================================================

---Detect which hero talent tree the player is using
---@param player game_object Player object
---@return string "templar" or "lightsmith" or "unknown"
function M.DetectHeroSpec(player)
    -- Check hero specialization by checking keystone talent
    if TEMPLAR_KEYSTONE:is_learned() then
        return "templar"
    elseif LIGHTSMITH_KEYSTONE:is_learned() then
        return "lightsmith"
    end

    -- Return unknown if cannot determine
    return "unknown"
end

return M
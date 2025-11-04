-- Dual Targeting System
-- Automatically selects melee or ranged target based on spell type
-- Simplified using IZI SDK for consistent target handling

local izi = require("common/izi_sdk")

local M = {}

-- ============================================================================
-- TARGET SELECTION
-- ============================================================================

-- Melee-range abilities (need to be in melee)
local MELEE_ABILITIES = {
    [53595] = true,  -- Hammer of the Righteous
    [204019] = true, -- Blessed Hammer
    [387174] = true, -- Eye of Tyr
    [24275] = true,  -- Hammer of Wrath (melee spell)
}

-- Ranged abilities (can be cast from range)
local RANGED_ABILITIES = {
    [275779] = true,  -- Judgment
    [31935] = true,   -- Avenger's Shield
    [375576] = true,  -- Divine Toll
}

-- Helper: Get nearest enemy in range (simplified)
local function get_nearest_enemy_in_range(range, player)
    local enemies = izi.enemies(range)
    if not enemies or #enemies == 0 then
        return nil
    end
    
    -- Sort by distance using proper IZI SDK methods
    table.sort(enemies, function(a, b)
        return player:distance(a) < player:distance(b)
    end)
    
    return enemies[1]
end

-- Get best melee target
M.GetMeleeTarget = function(player)
    -- Use IZI SDK for consistent target handling
    local current_target = izi.target()

    -- Prefer current target if in melee range
    if current_target and current_target:is_valid() and current_target:is_alive() and current_target:is_in_range(5) then
        return current_target
    end

    -- Find nearest enemy in melee range
    local nearest_enemy = get_nearest_enemy_in_range(5, player)
    return nearest_enemy or current_target  -- Fallback to current target
end

-- Get best ranged target
M.GetRangedTarget = function(player, max_range)
    max_range = max_range or 40

    -- Use IZI SDK for consistent target handling
    local current_target = izi.target()

    -- Prefer current target if in range
    if current_target and current_target:is_valid() and current_target:is_alive() and current_target:is_in_range(max_range) then
        return current_target
    end

    -- Find nearest enemy in range
    local nearest_enemy = get_nearest_enemy_in_range(max_range, player)
    return nearest_enemy or current_target  -- Fallback
end

-- Auto-select target based on spell type
M.GetTargetForSpell = function(player, spell_id)
    if MELEE_ABILITIES[spell_id] then
        return M.GetMeleeTarget(player)
    elseif RANGED_ABILITIES[spell_id] then
        return M.GetRangedTarget(player, 40)
    else
        -- Default: use current target with IZI SDK
        return izi.target()
    end
end

return M

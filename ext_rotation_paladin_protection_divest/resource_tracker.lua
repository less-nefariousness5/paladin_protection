-- Resource Tracker with Queue-Aware Prediction
-- Simplified using IZI SDK for cleaner resource management

local izi = require("common/izi_sdk")
local enums = require("common/enums")

local M = {}

-- ============================================================================
-- HOLY POWER TRACKING (IZI SDK methods)
-- ============================================================================

M.GetCurrentHolyPower = function(player)
    return player:power_current(enums.power_type.HOLYPOWER)
end

M.GetMaxHolyPower = function(player)
    return player:power_max(enums.power_type.HOLYPOWER)
end

M.GetHolyPowerDeficit = function(player)
    return player:power_deficit(enums.power_type.HOLYPOWER)
end

-- Enhanced methods using IZI SDK
M.GetHolyPowerPercentage = function(player)
    return player:power_pct(enums.power_type.HOLYPOWER)
end

M.IsHolyPowerFull = function(player)
    return player:power_deficit(enums.power_type.HOLYPOWER) == 0
end

M.GetHolyPowerDeficitPercentage = function(player)
    return player:power_deficit_pct(enums.power_type.HOLYPOWER)
end

-- ============================================================================
-- QUEUE-AWARE PREDICTION
-- ============================================================================
-- Predicts Holy Power after queued spells complete

local HP_GENERATORS = {
    [275779] = 1,  -- Judgment
    [20271] = 1,   -- Judgment (Baseline)
    [53595] = 1,   -- Hammer of the Righteous
    [204019] = 1,  -- Blessed Hammer
    [24275] = 1,   -- Hammer of Wrath (GENERATOR, not spender!)
    [375576] = 5,  -- Divine Toll
}

local HP_SPENDERS = {
    [53600] = 3,   -- Shield of the Righteous
    [85673] = 3,   -- Word of Glory (only with Shining Light proc)
}

M.PredictHolyPowerAfterQueue = function(player)
    -- Simplified: Just return current HP (queue prediction disabled for now)
    -- The spell_queue module doesn't expose a simple get_queue API
    -- This still provides value through GetCurrentHolyPower abstraction
    return M.GetCurrentHolyPower(player)
end

-- ============================================================================
-- RESOURCE CHECKS
-- ============================================================================

M.CanAffordAfterQueue = function(player, spell_id, cost)
    local predicted_hp = M.PredictHolyPowerAfterQueue(player)
    return predicted_hp >= cost
end

M.WillCapHolyPower = function(player, generation_amount)
    local predicted_hp = M.PredictHolyPowerAfterQueue(player)
    local max_hp = M.GetMaxHolyPower(player)
    return (predicted_hp + generation_amount) >= max_hp
end

M.ShouldDumpHolyPower = function(player, dump_threshold)
    local predicted_hp = M.PredictHolyPowerAfterQueue(player)
    return predicted_hp >= dump_threshold
end

-- ============================================================================
-- JUDGMENT CHARGE TRACKING (IZI SDK spell objects)
-- ============================================================================
-- Prevents charge overcapping by prioritizing Judgment when:
-- 1. At max charges (2 with talents)
-- 2. Cooldown remaining is small (approaching next charge)

local JUDGMENT_SPELL = izi.spell(275779)  -- Protection Paladin Judgment

M.GetJudgmentCharges = function()
    return JUDGMENT_SPELL:charges(), JUDGMENT_SPELL:max_charges()
end

M.ShouldCastJudgmentUrgent = function()
    local charges = JUDGMENT_SPELL:charges()
    local max_charges = JUDGMENT_SPELL:max_charges()
    
    -- Cast if at max charges (prevent overcapping)
    if charges >= max_charges then
        return true
    end
    
    -- Cast if close to gaining a charge (CD < 1.5s, about to cap)
    -- This approximates "full_recharge_time <= gcd.max" from SimC
    if JUDGMENT_SPELL:cooldown_remains() <= 1.5 then
        return true
    end
    
    return false
end

-- ============================================================================
-- LEGACY COMPATIBILITY FUNCTIONS (DEPRECATED - DO NOT USE IN NEW CODE)
-- ============================================================================
-- WARNING: These functions exist only for backward compatibility.
-- NEW CODE: Use M.GetJudgmentCharges() and M.CountNearbyEnemies() directly.
-- MIGRATION: Remove unnecessary spell_id and player parameters from calls.

---@deprecated Use M.GetJudgmentCharges() instead (no parameters needed)
-- Legacy function for backward compatibility - DO NOT USE IN NEW CODE
M.GetJudgmentChargesLegacy = function(spell_id)
    -- For backward compatibility - can accept spell_id but uses IZI SDK
    if spell_id == 20271 then  -- Baseline Judgment
        local baseline_judgment = izi.spell(20271)
        return baseline_judgment:charges(), baseline_judgment:max_charges()
    end
    -- Default to Protection Paladin Judgment
    return JUDGMENT_SPELL:charges(), JUDGMENT_SPELL:max_charges()
end

-- ============================================================================
-- AOE TARGET COUNTING (IZI SDK enemy management)
-- ============================================================================
-- SimC uses "spell_targets.shield_of_the_righteous" as the primary metric
-- This counts enemies in melee range (~8 yards) for AoE rotation decisions

M.CountNearbyEnemies = function(range)
    -- Use IZI SDK for cleaner enemy counting
    return #izi.enemies(range or 8)
end

-- Enhanced enemy counting with validation
M.CountNearbyValidEnemies = function(range)
    return #izi.enemies_if(range or 8, function(u)
        return u:is_valid_enemy() and u:is_alive()
    end)
end

---@deprecated Use M.CountNearbyEnemies(range) instead (player parameter not needed)
-- Legacy function for backward compatibility - DO NOT USE IN NEW CODE
M.CountNearbyEnemiesLegacy = function(player, range)
    -- For backward compatibility - player parameter not needed with IZI SDK
    return M.CountNearbyEnemies(range)
end

return M

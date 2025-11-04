-- Protection Paladin Auto Health Potion Module
-- Automatically uses health potions when HP falls below threshold
-- Uses izi_sdk for best potion detection and safe usage

local izi = require("common/izi_sdk")

local M = {}

-- ============================================================================
-- STATE TRACKING
-- ============================================================================

local state = {
    last_potion_time = 0,
    total_potions_used = 0,
}

-- Potion cooldown (shared CD for all health potions)
local POTION_COOLDOWN = 60.0  -- 60 seconds (1 minute)

-- ============================================================================
-- HELPER: Check if potion is off cooldown
-- ============================================================================

local function is_potion_ready()
    return (izi.now() - state.last_potion_time) >= POTION_COOLDOWN
end

-- ============================================================================
-- MAIN FUNCTION: Auto Health Potion Usage
-- ============================================================================

function M.Run(player, menu)
    if not player or not player:is_valid() or not player:is_alive() then
        return false
    end

    -- Check if auto potion is enabled
    if not menu or not menu.elements then return false end

    local enabled = false
    local hp_threshold = 40  -- Default: 40%

    pcall(function()
        enabled = menu.elements.prot_auto_health_potion:get_state()
    end)

    if not enabled then return false end

    pcall(function()
        hp_threshold = menu.elements.prot_health_potion_hp:get()
    end)

    -- Only use in combat
    if not player:is_in_combat() then
        return false
    end

    -- Check HP threshold using IZI SDK method
    local current_hp_pct = player:get_health_percentage()
    if current_hp_pct > hp_threshold then
        return false
    end

    -- Check potion cooldown
    if not is_potion_ready() then
        return false
    end

    -- Use best health potion with safe checks
    -- Options: skip_moving and skip_casting to allow usage during combat
    local success = izi.use_best_health_potion_safe({
        skip_moving = false,      -- Can use while moving
        skip_casting = false,     -- Can use while casting (potions don't interrupt casts)
        skip_gcd = true,          -- Potions don't trigger GCD
    })

    if success then
        state.last_potion_time = izi.now()
        state.total_potions_used = state.total_potions_used + 1
        return true
    end

    return false
end

-- ============================================================================
-- ANALYTICS
-- ============================================================================

function M.GetPotionsUsed()
    return state.total_potions_used
end

function M.GetLastPotionTime()
    return state.last_potion_time
end

function M.ResetMetrics()
    state.last_potion_time = 0
    state.total_potions_used = 0
end

return M

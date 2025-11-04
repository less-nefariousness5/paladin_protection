-- Interrupts Module
-- Automatic interrupt rotation using Rebuke, Hammer of Justice, Avenger's Shield, Blinding Light
-- Simplified using IZI SDK for cleaner range checking and spell casting

local izi = require("common/izi_sdk")
local S = require("spells")
local C = require("constants")

local M = {}

-- ============================================================================
-- SPELL OBJECTS (IZI SDK)
-- ============================================================================

local REBUKE_SPELL = izi.spell(96231)
local HOJ_SPELL = izi.spell(853)
local AVENGERS_SHIELD_SPELL = izi.spell(31935)
local BLINDING_LIGHT_SPELL = izi.spell(115750)

-- ============================================================================
-- HELPERS (Simplified)
-- ============================================================================

-- Helper: Check if target is casting and interruptible
local function is_casting_interruptible(unit)
    if not unit or not unit:is_valid() then
        return false
    end
    
    -- Check if unit is casting or channeling
    if not unit:is_casting() and not unit:is_channeling() then
        return false
    end
    
    -- Get the spell being cast to check if it's interruptible
    local casting_spell_id = unit:get_active_spell_id()
    if not casting_spell_id then
        return false
    end
    
    -- Check if the spell is interruptible (most spells are interruptible unless they're immune)
    -- For now, assume all casts are interruptible unless we have specific immunity data
    -- TODO: Add specific spell interruptibility checks if needed
    
    return true
end

-- Helper: Check if we should interrupt now (humanizer delay)
local function should_interrupt_now(target, menu)
    if not target or not target:is_valid() then return false end

    -- Get the interrupt delay threshold from menu (0-95%)
    local interrupt_threshold = 0
    local success, result = pcall(function()
        return menu.elements.prot_interrupt_delay_percent:get()
    end)
    if success then
        interrupt_threshold = result
    end

    -- If threshold is 0%, interrupt immediately (no humanization)
    if interrupt_threshold == 0 then
        return true
    end

    local current_time = izi.now()
    local cast_start = 0
    local cast_end = 0

    -- Get cast timing using confirmed IZI SDK methods
    cast_start = target:get_active_spell_cast_start_time()
    cast_end = target:get_active_spell_cast_end_time()

    -- Calculate cast progress
    local remaining_time = cast_end - current_time
    local total_duration = cast_end - cast_start

    -- Validate timing data
    if total_duration <= 0 then
        return true  -- Invalid data, allow interrupt
    end

    -- Calculate percentage of cast remaining
    local percent_remaining = (remaining_time / total_duration) * 100

    -- Only interrupt if cast completion is past our threshold
    -- Example: threshold 20% means interrupt when 80%+ of cast is done (20% or less remaining)
    return percent_remaining <= interrupt_threshold
end

-- Helper: Get interrupt priority targets
local function get_interrupt_targets(player)
    local targets = {}

    -- Primary target using IZI SDK
    local target = izi.target()
    if target and target:is_alive() and is_casting_interruptible(target) then
        table.insert(targets, {unit = target, priority = 1})  -- Primary target = highest priority
    end

    -- Nearby enemies
    local enemies = izi.enemies(30)  -- 30 yard range
    if enemies then
        for _, enemy in ipairs(enemies) do
            if enemy:is_valid() and enemy:is_alive() and is_casting_interruptible(enemy) then
                -- Skip if already added (simplified comparison)
                if not (target and enemy == target) then
                    table.insert(targets, {unit = enemy, priority = 2})  -- Nearby casters = lower priority
                end
            end
        end
    end

    -- Sort by priority
    table.sort(targets, function(a, b) return a.priority < b.priority end)

    return targets
end

-- ============================================================================
-- REBUKE (Primary Interrupt)
-- ============================================================================

function M.rebuke(player, menu)
    if not menu.elements.prot_auto_interrupts:get_state() then return false end
    if not menu.elements.prot_rebuke_enable:get_state() then return false end

    local targets = get_interrupt_targets(player)

    for _, target_data in ipairs(targets) do
        local target = target_data.unit

        -- Validate target before range check
        if not target or not target:is_valid() or not target:is_alive() then
            goto continue
        end

        -- Use IZI SDK range check for melee range (5 yards)
        if target:is_in_range(5) then
            -- Check humanizer delay before interrupting
            if should_interrupt_now(target, menu) then
                if REBUKE_SPELL:cast_safe(target, "Rebuke (Interrupt)") then
                    return true
                end
            end
        end

        ::continue::
    end

    return false
end

-- ============================================================================
-- HAMMER OF JUSTICE (Stun/Interrupt)
-- ============================================================================

function M.hammer_of_justice(player, menu)
    if not menu.elements.prot_auto_interrupts:get_state() then return false end
    if not menu.elements.prot_hoj_enable:get_state() then return false end

    local targets = get_interrupt_targets(player)

    for _, target_data in ipairs(targets) do
        local target = target_data.unit

        -- Validate target
        if not target or not target:is_valid() or not target:is_alive() then
            goto continue
        end

        -- Use IZI SDK range check for HoJ range (10 yards)
        if target:is_in_range(10) then
            -- Check humanizer delay before interrupting
            if should_interrupt_now(target, menu) then
                if HOJ_SPELL:cast_safe(target, "Hammer of Justice (Interrupt)") then
                    return true
                end
            end
        end

        ::continue::
    end

    return false
end

-- ============================================================================
-- AVENGER'S SHIELD (Ranged Interrupt/Silence)
-- ============================================================================

function M.avengers_shield_interrupt(player, menu)
    if not menu.elements.prot_auto_interrupts:get_state() then return false end
    if not menu.elements.prot_avengers_shield_interrupt_enable:get_state() then return false end

    local targets = get_interrupt_targets(player)

    for _, target_data in ipairs(targets) do
        local target = target_data.unit

        -- Validate target
        if not target or not target:is_valid() or not target:is_alive() then
            goto continue
        end

        -- Use IZI SDK range check for Avenger's Shield range (30 yards)
        if target:is_in_range(30) then
            -- Check humanizer delay before interrupting
            if should_interrupt_now(target, menu) then
                if AVENGERS_SHIELD_SPELL:cast_safe(target, "Avenger's Shield (Interrupt)") then
                    return true
                end
            end
        end

        ::continue::
    end

    return false
end

-- ============================================================================
-- BLINDING LIGHT (AoE Disorient/Interrupt)
-- ============================================================================

function M.blinding_light(player, menu)
    if not menu.elements.prot_auto_interrupts:get_state() then return false end
    if not menu.elements.prot_blinding_light_enable:get_state() then return false end

    -- Blinding Light is AoE - use when multiple enemies are casting
    local casting_count = 0
    local ready_to_interrupt_count = 0
    local enemies = izi.enemies(10)  -- 10 yard radius

    if enemies then
        for _, enemy in ipairs(enemies) do
            if enemy:is_valid() and is_casting_interruptible(enemy) then
                casting_count = casting_count + 1
                -- Check if this enemy's cast is ready to interrupt (humanizer delay)
                if should_interrupt_now(enemy, menu) then
                    ready_to_interrupt_count = ready_to_interrupt_count + 1
                end
            end
        end
    end

    -- Use if 2+ enemies are casting interruptible spells AND at least one is ready to interrupt
    -- This ensures we don't waste Blinding Light too early
    if casting_count >= 2 and ready_to_interrupt_count >= 1 then
        if BLINDING_LIGHT_SPELL:cast_safe(player, "Blinding Light (AoE Interrupt)", {skip_facing = true, skip_range = true}) then
            return true
        end
    end

    return false
end

-- ============================================================================
-- MAIN EXECUTION
-- ============================================================================

function M.Run(player, menu)
    if not menu or not menu.elements then return false end

    -- Check if using core kicks module instead
    if menu.elements.prot_use_core_kicks:get_state() then
        -- Core kicks module is enabled - disable our custom logic
        return false
    end

    -- Custom interrupt logic (only if core kicks is disabled)
    -- Interrupt priority: Rebuke > HoJ > Avenger's Shield > Blinding Light

    -- Rebuke is primary (15s CD, melee)
    if M.rebuke(player, menu) then return true end

    -- Hammer of Justice is backup (60s CD, 10yd)
    if M.hammer_of_justice(player, menu) then return true end

    -- Avenger's Shield for ranged (15s CD, 30yd)
    if M.avengers_shield_interrupt(player, menu) then return true end

    -- Blinding Light for emergency AoE (90s CD, 10yd radius, 2+ targets)
    if M.blinding_light(player, menu) then return true end

    return false
end

return M

-- Blessings Module
-- Automatic party support blessings with IZI SDK damage prediction

local izi = require("common/izi_sdk")
local enums = require("common/enums")
local dungeons_helper = require("common/utility/dungeons_helper")

local S = require("spells")
local C = require("constants")

local M = {}

-- ============================================================================
-- SIMPLIFIED PARTY SPELL CASTING (IZI SDK)
-- ============================================================================

-- Helper: Cast spell on party member using IZI SDK spell objects
local function cast_party_spell(spell_obj, target, message)
    if not spell_obj or not target then return false end
    
    -- Use IZI SDK's cast_safe method with options to support party member casting
    return spell_obj:cast_safe(target, message, {skip_facing = true, skip_range = true})
end

-- Helper: Check if in M+ dungeon
local function is_mythic_plus()
    return dungeons_helper:is_mythic_plus_dungeon()
end

-- Helper: Check if in raid (instance type is "raid")
local function is_in_raid()
    local instance_type = core.get_instance_type()
    return instance_type == "raid"
end

-- ============================================================================
-- SIMPLIFIED PARTY MANAGEMENT (IZI SDK)
-- ============================================================================

-- Helper: Get party members sorted by role priority
local function get_party_members_by_priority(player, range)
    if not player then return {} end

    range = range or 40  -- Default 40 yard range
    local members = {}

    -- Use IZI SDK to get party members in range
    -- get_party_members_in_range is the correct method for party members only
    local party_members = player:get_party_members_in_range(range) or {}
    
    for _, member in ipairs(party_members) do
        if member and member:is_valid() and member:is_alive() and member ~= player then
            local priority = 2  -- Default to DPS priority (most common role)

            -- Use IZI SDK built-in role detection methods
            if member:is_tank() then
                priority = 3  -- Tank lowest priority (don't waste blessings on other tanks)
            elseif member:is_dps() then
                priority = 2  -- DPS second priority
            else
                priority = 1  -- Assume healer for non-tank/non-DPS (healer highest priority)
            end

            table.insert(members, {
                unit = member,
                priority = priority,
                is_healer = priority == 1,
                is_dps = priority == 2,
                is_tank = priority == 3
            })
        end
    end

    -- Sort by priority (lower number = higher priority)
    table.sort(members, function(a, b) return a.priority < b.priority end)

    return members
end

-- ============================================================================
-- BLESSING OF SACRIFICE
-- ============================================================================

function M.blessing_of_sacrifice(player, menu)
    if not menu.elements.prot_blessings_enable:get_state() then return false end
    if not menu.elements.prot_sacrifice_enable:get_state() then return false end

    -- Check if in appropriate content
    local in_raid = is_in_raid()
    local use_in_raids = menu.elements.prot_sacrifice_raids:get_state()

    if in_raid and not use_in_raids then
        return false  -- Disabled in raids
    end

    -- Check self HP requirement
    local self_hp_pct = player:get_health_percentage()
    local min_self_hp = menu.elements.prot_sacrifice_self_hp:get()

    if self_hp_pct < min_self_hp then
        return false  -- Self HP too low to transfer damage
    end

    -- Get party members by priority
    local party_members = get_party_members_by_priority(player, 40)
    local target_hp_threshold = menu.elements.prot_sacrifice_target_hp:get()

    -- Defensive filters for Blessing of Sacrifice (damage transfer)
    local filters = {
        block_time = 2.0,
        health_percentage_threshold_raw = target_hp_threshold,  -- Current HP gate
        health_percentage_threshold_incoming = target_hp_threshold,  -- Predicted HP gate (same threshold)
        physical_damage_percentage_threshold = 0,  -- Ignored - no damage type filtering
        magical_damage_percentage_threshold = 0,  -- Ignored - no damage type filtering
    }

    for _, member_data in ipairs(party_members) do
        local member = member_data.unit

        -- Validate spell is castable before attempting defensive cast
        local party_opts = { skip_gcd = true, skip_facing = true, skip_range = true }
        if S.BLESSING_OF_SACRIFICE:is_castable_to_unit(member, party_opts) then
            -- Use spell:cast_defensive instance method with filters and party casting options
            if S.BLESSING_OF_SACRIFICE:cast_defensive(member, filters, "Blessing of Sacrifice", party_opts) then
                return true
            end
        end
    end

    return false
end

-- ============================================================================
-- BLESSING OF PROTECTION
-- ============================================================================

function M.blessing_of_protection(player, menu)
    if not menu.elements.prot_blessings_enable:get_state() then return false end
    if not menu.elements.prot_bop_enable:get_state() then return false end

    local hp_threshold = menu.elements.prot_bop_lethal_threshold:get()

    -- Get party members by priority
    local party_members = get_party_members_by_priority(player, 40)

    -- Defensive filters for Blessing of Protection (physical immunity)
    local filters = {
        block_time = 2.0,
        health_percentage_threshold_raw = hp_threshold,  -- Current HP gate
        health_percentage_threshold_incoming = hp_threshold,  -- Predicted HP gate (same threshold)
        physical_damage_percentage_threshold = 50,  -- Requires at least 50% physical damage
        magical_damage_percentage_threshold = 0,  -- Ignored
    }

    for _, member_data in ipairs(party_members) do
        local member = member_data.unit

        -- Validate spell is castable before attempting defensive cast
        local party_opts = { skip_gcd = true, skip_facing = true, skip_range = true }
        if S.BLESSING_OF_PROTECTION:is_castable_to_unit(member, party_opts) then
            -- Use spell:cast_defensive instance method with filters and party casting options
            if S.BLESSING_OF_PROTECTION:cast_defensive(member, filters, "Blessing of Protection (Lethal Phys)", party_opts) then
                return true
            end
        end
    end

    return false
end

-- ============================================================================
-- BLESSING OF SPELLWARDING
-- ============================================================================

function M.blessing_of_spellwarding(player, menu)
    if not menu.elements.prot_blessings_enable:get_state() then return false end
    if not menu.elements.prot_spellwarding_enable:get_state() then return false end

    -- Check if in appropriate content
    local in_raid = is_in_raid()
    local use_in_raids = menu.elements.prot_spellwarding_raids:get_state()

    if in_raid and not use_in_raids then
        return false  -- Disabled in raids
    end

    local hp_threshold = menu.elements.prot_spellwarding_lethal_threshold:get()

    -- Defensive filters for Blessing of Spellwarding (magical immunity)
    local filters = {
        block_time = 2.0,
        health_percentage_threshold_raw = hp_threshold,  -- Current HP gate
        health_percentage_threshold_incoming = hp_threshold,  -- Predicted HP gate (same threshold)
        magical_damage_percentage_threshold = 50,  -- Requires at least 50% magical damage
        physical_damage_percentage_threshold = 0,  -- Ignored
    }

    -- Priority: Self first, then party
    -- Use spell:cast_defensive instance method on self first
    if S.BLESSING_OF_SPELLWARDING:cast_defensive(player, filters, "Blessing of Spellwarding (Lethal Magic)", { skip_gcd = true }) then
        return true
    end

    -- Add party members if in M+
    if is_mythic_plus() then
        local party_members = get_party_members_by_priority(player, 40)
        for _, member_data in ipairs(party_members) do
            local member = member_data.unit
            
            -- Validate spell is castable before attempting defensive cast
            local party_opts = { skip_gcd = true, skip_facing = true, skip_range = true }
            if S.BLESSING_OF_SPELLWARDING:is_castable_to_unit(member, party_opts) then
                -- Use spell:cast_defensive instance method with filters and party casting options
                if S.BLESSING_OF_SPELLWARDING:cast_defensive(member, filters, "Blessing of Spellwarding (Lethal Magic)", party_opts) then
                    return true
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- BLESSING OF FREEDOM
-- ============================================================================

function M.blessing_of_freedom(player, menu)
    if not menu.elements.prot_blessings_enable:get_state() then return false end
    if not menu.elements.prot_freedom_enable:get_state() then return false end

    local self_only = menu.elements.prot_freedom_self_only:get_state()

    -- Helper: Check if unit is rooted or slowed
    local function needs_freedom(unit)
        if not unit then return false end

        -- Check if rooted using izi_sdk API (if available)
        -- 500ms minimum duration to avoid triggering on nearly-expired roots
        local success_root, is_rooted = pcall(function()
            return unit:is_rooted(500)
        end)

        -- Only use the result if the method exists and returned a value
        if success_root and is_rooted == true then
            return true
        end

        -- Check if slowed using izi_sdk API (if available)
        -- 30% threshold means trigger on 30% or more movement speed reduction
        -- 500ms minimum duration to avoid triggering on nearly-expired slows
        local success_slow, is_slowed = pcall(function()
            return unit:is_slowed(0.30, 500)
        end)

        -- Only use the result if the method exists and returned a value
        if success_slow and is_slowed == true then
            return true
        end

        -- If both izi_sdk methods are available and returned false, trust them
        if success_root and success_slow then
            return false
        end

        -- Fallback: Check movement speed manually ONLY if izi_sdk methods not available
        -- AND unit is actually moving (to avoid false positives on standing units)
        if unit:is_moving() then
            local current_speed = unit:get_movement_speed()
            local max_speed = unit:get_movement_speed_max()

            if current_speed and max_speed and max_speed > 0 then
                local speed_ratio = current_speed / max_speed
                -- If moving at less than 50% of max speed, consider slowed
                -- More conservative threshold to avoid false positives
                if speed_ratio < 0.50 then
                    return true
                end
            end
        end

        return false
    end

    -- Priority: Self first
    if needs_freedom(player) then
        if S.BLESSING_OF_FREEDOM:cast_safe(player, "Blessing of Freedom (Self)", {skip_facing = true, skip_range = true}) then
            return true
        end
    end

    -- Check party members if not self-only and in M+
    if not self_only and is_mythic_plus() then
        local party_members = get_party_members_by_priority(player, 40)

        for _, member_data in ipairs(party_members) do
            local member = member_data.unit

            -- Check if healer/DPS is rooted or slowed
            if member_data.priority <= 2 then  -- Only healers and DPS
                if needs_freedom(member) then

                    -- Use IZI SDK spell object from spells.lua
                    if cast_party_spell(S.BLESSING_OF_FREEDOM, member, "Blessing of Freedom (Party)") then
                        return true
                    end
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- MAIN EXECUTION (IZI SDK MODERNIZED)
-- ============================================================================

function M.Run(player, menu)
    -- Run in priority order using IZI SDK spell objects
    -- Protection and Spellwarding are highest priority (life-saving)
    if M.blessing_of_protection(player, menu) then return true end
    if M.blessing_of_spellwarding(player, menu) then return true end

    -- Freedom is medium priority (utility)
    if M.blessing_of_freedom(player, menu) then return true end

    -- Sacrifice is lowest priority (HP management, not life-saving)
    if M.blessing_of_sacrifice(player, menu) then return true end

    return false
end

return M

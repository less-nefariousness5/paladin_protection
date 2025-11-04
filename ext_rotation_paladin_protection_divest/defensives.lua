--[[
    Protection Paladin Defensive System

    Clean, simple priority-based defensive handling using IZI SDK's cast_defensive
    for intelligent health prediction and damage-type filtering.

    Architecture:
    - Emergency Defensives (HP ≤ 20%): Divine Shield, Lay on Hands, Ardent (cheat death)
    - Major Defensives (Proactive): Guardian, Ardent (>20%), Holy Bulwark, Spellwarding
    - Reactive Healing: Word of Glory (Shining Light procs, emergency)
    - Party Support: LoH, WoG, Blessing of Protection, Blessing of Sacrifice

    Note: SotR and Consecration are baseline mitigation handled in rotation.lua
]]

local izi = require("common/izi_sdk")
local enums = require("common/enums")
local S = require("spells")
local C = require("constants")
local RT = require("resource_tracker")

local M = {}

-- ============================================================================
-- DEFENSIVE MODE CONSTANTS (1-indexed to match combobox values)
-- ============================================================================
local MODE_DISABLED = 1
local MODE_PROACTIVE = 2  -- Uses health prediction
local MODE_REACTIVE = 3   -- Uses current HP only
local MODE_MANUAL = 4     -- Manual mode (disabled for automation)

-- ============================================================================
-- HELPER FUNCTIONS
-- ============================================================================

-- Build defensive_filters based on mode
local function get_defensive_filters(mode, current_hp_threshold, predicted_hp_threshold, block_time, damage_type_threshold)
    if mode == MODE_DISABLED then
        return nil  -- Don't cast
    end

    ---@type defensive_filters
    local filters = {
        block_time = block_time or 2
    }

    if mode == MODE_PROACTIVE then
        -- Use only predicted HP (proactive mode)
        filters.health_percentage_threshold_raw = 100  -- Never trigger on current HP
        filters.health_percentage_threshold_incoming = predicted_hp_threshold or current_hp_threshold
    elseif mode == MODE_REACTIVE then
        -- Use only current HP (disable prediction by setting incoming to 0)
        filters.health_percentage_threshold_raw = current_hp_threshold
        filters.health_percentage_threshold_incoming = 0  -- Never trigger on prediction
    end

    -- Add damage type filtering if provided
    if damage_type_threshold then
        if damage_type_threshold.magical then
            filters.magical_damage_percentage_threshold = damage_type_threshold.magical
        end
        if damage_type_threshold.physical then
            filters.physical_damage_percentage_threshold = damage_type_threshold.physical
        end
    end

    return filters
end

-- Check if player is in a dungeon or raid
local function is_in_group_content()
    local me = izi.me()
    if not me then return false end

    -- Check if in a group (dungeon or raid)
    local party_members = me:get_party_members_in_range(100)
    return #party_members > 0
end

-- Get most injured party member below threshold
local function get_injured_party_member(hp_threshold, player_hp_min)
    local me = izi.me()
    if not me then return nil end

    -- Only heal party if we're healthy enough
    if me:get_health_percentage() < player_hp_min then
        return nil
    end

    local party_members = me:get_party_members_in_range(40) -- Typical heal range
    local most_injured = nil
    local lowest_hp = hp_threshold

    for i = 1, #party_members do
        local member = party_members[i]
        if member and member:is_valid() and member:is_alive() then
            local member_hp = member:get_health_percentage()
            if member_hp <= lowest_hp then
                most_injured = member
                lowest_hp = member_hp
            end
        end
    end

    return most_injured
end

-- ============================================================================
-- PHASE 1: EMERGENCY DEFENSIVES (HP ≤ 20%)
-- ============================================================================

local function handle_emergency(player, menu, def_opts)
    local hp_pct = player:get_health_percentage()

    -- Only run emergency logic if HP ≤ 20%
    if hp_pct > 20 then
        return false
    end

    -- Emergency filters: Very permissive (we're already low)
    ---@type defensive_filters
    local emergency_filters = {
        health_percentage_threshold_raw = 20,
        health_percentage_threshold_incoming = 20,
        block_time = 1  -- Allow other emergencies soon after
    }

    -- Priority 1: Divine Shield - Immediate immunity
    if S.DIVINE_SHIELD_SELF:cast_defensive(player, emergency_filters, "EMERGENCY: Divine Shield", def_opts) then
        return true
    end

    -- Priority 2: Lay on Hands (Self) - Full heal
    -- NOTE: LoH uses a 3-option combobox: 1=Disabled, 2=Reactive, 3=Manual
    local loh_mode = menu.elements.prot_loh_mode:get()
    if loh_mode == 2 then -- Reactive mode (LoH is always reactive, never proactive)
        local loh_hp_threshold = menu.elements.prot_loh_hp:get()

        -- Emergency: Use if HP ≤ 20% OR if below configured threshold
        if (hp_pct <= 20 or hp_pct <= loh_hp_threshold) and S.LAY_ON_HANDS_SELF:cooldown_up() then
            if S.LAY_ON_HANDS_SELF:cast_safe(player, "EMERGENCY: Lay on Hands (Self)") then
                return true
            end
        end
    end

    -- Priority 3: Ardent Defender (Cheat Death Mode)
    if S.ARDENT_DEFENDER:cast_defensive(player, emergency_filters, "EMERGENCY: Ardent Defender (Cheat Death)", def_opts) then
        return true
    end

    -- Priority 4: Word of Glory (Emergency with resources)
    local current_hp = RT.GetCurrentHolyPower(player)
    local shining_light = player:get_buff_stacks(C.BUFFS.SHINING_LIGHT_FREE)

    if shining_light > 0 then
        if S.WORD_OF_GLORY_SELF:cast_safe(player, "EMERGENCY: WoG (Shining Light)", {skip_facing = true, skip_range = true, skip_resources = true}) then
            return true
        end
    elseif current_hp >= 3 then
        if S.WORD_OF_GLORY_SELF:cast_safe(player, "EMERGENCY: WoG (3 HP)", {skip_facing = true, skip_range = true}) then
            return true
        end
    end

    return false
end

-- ============================================================================
-- PHASE 2: MAJOR DEFENSIVES (Proactive Damage Smoothing)
-- ============================================================================

local function handle_major_defensives(player, menu, def_opts)
    local hp_pct = player:get_health_percentage()

    -- Check for active major defensives (buff IDs same as spell IDs)
    local goak_active = player:buff_up(86659)     -- Guardian of Ancient Kings
    local ardent_active = player:buff_up(31850)   -- Ardent Defender
    local divine_shield_active = player:buff_up(642)  -- Divine Shield

    -- Priority 0: Divine Shield
    -- Can be used if Ardent or GoAK is active and HP falls below slider value
    if hp_pct > 20 then
        local divine_shield_mode = menu.elements.prot_divine_shield_mode:get()

        -- Don't cast if Divine Shield is already active
        if not divine_shield_active then
            local divine_shield_filters = get_defensive_filters(
                divine_shield_mode,
                menu.elements.prot_divine_shield_hp:get(),
                menu.elements.prot_divine_shield_predicted_hp:get(),
                6  -- Block time
            )

            if divine_shield_filters then
                if S.DIVINE_SHIELD_SELF:cast_defensive(player, divine_shield_filters, "Divine Shield", def_opts) then
                    return true
                end
            end
        end
    end

    -- Priority 1: Guardian of Ancient Kings
    -- Don't cast if Ardent or Divine Shield is active
    if not ardent_active and not divine_shield_active then
        local goak_mode = menu.elements.prot_goak_mode:get()
        local goak_filters = get_defensive_filters(
            goak_mode,
            menu.elements.prot_goak_hp:get(),
            menu.elements.prot_goak_predicted_hp:get(),
            6  -- Block time
        )

        if goak_filters then
            if S.GUARDIAN_OF_ANCIENT_KINGS:cast_defensive(player, goak_filters, "Guardian of Ancient Kings", def_opts) then
                return true
            end
        end
    end

    -- Priority 2: Ardent Defender (Proactive Mode) - Only if HP > 20%
    -- Don't cast if GoAK or Divine Shield is active
    if hp_pct > 20 and not goak_active and not divine_shield_active then
        local ardent_mode = menu.elements.prot_ardent_mode:get()
        local ardent_filters = get_defensive_filters(
            ardent_mode,
            menu.elements.prot_ardent_hp:get(),
            menu.elements.prot_ardent_predicted_hp:get(),
            4  -- Block time
        )

        if ardent_filters then
            if S.ARDENT_DEFENDER:cast_defensive(player, ardent_filters, "Ardent Defender (Proactive)", def_opts) then
                return true
            end
        end
    end

    -- Priority 3: Holy Bulwark
    -- CRITICAL: Holy Bulwark (432459) is a dynamic spell that alternates between Sacred Weapon and Holy Bulwark
    -- - Holy Armament Override (432478) indicates which spell is NEXT
    -- - Override present = Sacred Weapon is the NEXT spell (BLOCK during AW)
    -- - Override absent = Holy Bulwark is the NEXT spell (ALLOW during AW)
    local holy_bulwark_mode = menu.elements.prot_holy_bulwark_mode:get()
    local holy_bulwark_filters = get_defensive_filters(
        holy_bulwark_mode,
        menu.elements.prot_holy_bulwark_hp:get(),
        menu.elements.prot_holy_bulwark_predicted_hp:get(),  -- Use dedicated predicted HP slider
        2  -- Block time
    )

    if holy_bulwark_filters then
        -- CRITICAL: Check hidden aura FIRST to determine which spell will actually cast
        local has_override = player:has_aura(C.BUFFS.HOLY_ARMAMENT_OVERRIDE)
        
        if has_override then
            -- Override present = Sacred Weapon would be cast - BLOCK during AW
            local aw_active = player:buff_up(C.BUFFS.AVENGING_WRATH)
            if aw_active then
                -- AW is active, do NOT cast (would cast Sacred Weapon during AW)
                -- Skip Holy Bulwark defensive cast
            else
                -- AW not active, safe to cast (will cast Sacred Weapon, which is fine outside AW)
                if S.HOLY_BULWARK:cast_defensive(player, holy_bulwark_filters, "Holy Bulwark", def_opts) then
                    return true
                end
            end
        else
            -- Override absent = Holy Bulwark will be cast - ALLOW during AW
            if S.HOLY_BULWARK:cast_defensive(player, holy_bulwark_filters, "Holy Bulwark", def_opts) then
                return true
            end
        end
    end

    -- Priority 4: Blessing of Spellwarding (Self) - Magic damage protection
    local spellwarding_mode = menu.elements.prot_spellwarding_self_mode:get()
    local spellwarding_hp_threshold = menu.elements.prot_spellwarding_self_hp:get()
    local spellwarding_predicted_threshold = menu.elements.prot_spellwarding_self_predicted_hp:get()
    local current_hp = player:get_health_percentage()
    
    local spellwarding_filters = get_defensive_filters(
        spellwarding_mode,
        spellwarding_hp_threshold,
        spellwarding_predicted_threshold,
        3,  -- Block time
        { magical = 5.0 }  -- Only cast if magical damage >= 5%
    )

    if spellwarding_filters then
        if S.BLESSING_OF_SPELLWARDING:cast_defensive(player, spellwarding_filters, "Blessing of Spellwarding (Magic)", def_opts) then
            return true
        end
    end

    return false
end

-- ============================================================================
-- PHASE 3: REACTIVE HEALING (Word of Glory)
-- ============================================================================

local function handle_reactive_healing(player, menu)
    local hp_pct = player:get_health_percentage()
    local shining_light_stacks = player:get_buff_stacks(C.BUFFS.SHINING_LIGHT_FREE)
    local current_hp = RT.GetCurrentHolyPower(player)

    -- Two Shining Light Stacks - Aggressive usage
    if shining_light_stacks >= 2 then
        local two_stack_threshold = menu.elements.prot_wog_two_stack_hp:get()
        if hp_pct <= two_stack_threshold then
            if S.WORD_OF_GLORY_SELF:cast_safe(player, "WoG (2 Shining Light Stacks)", {skip_facing = true, skip_range = true, skip_resources = true}) then
                return true
            end
        end
    end

    -- One Shining Light Stack - Conservative usage
    if shining_light_stacks >= 1 then
        local one_stack_threshold = menu.elements.prot_wog_one_stack_hp:get()
        if hp_pct <= one_stack_threshold then
            if S.WORD_OF_GLORY_SELF:cast_safe(player, "WoG (1 Shining Light Stack)", {skip_facing = true, skip_range = true, skip_resources = true}) then
                return true
            end
        end
    end

    -- Emergency WoG with Holy Power (15-35% HP exception)
    -- This is handled in rotation.lua as it affects SotR priority
    -- Only cast here if we somehow got here with low HP
    if hp_pct >= 15 and hp_pct <= 35 and shining_light_stacks == 0 and current_hp >= 3 then
        if S.WORD_OF_GLORY_SELF:cast_safe(player, "WoG (Emergency 15-35% HP)", {skip_facing = true, skip_range = true}) then
            return true
        end
    end

    return false
end

-- ============================================================================
-- PHASE 4: PARTY SUPPORT (Dungeons/Raids Only)
-- ============================================================================

local function handle_party_support(player, menu, def_opts)
    -- Check if party healing is enabled
    if not menu.elements.prot_enable_party_healing:get_state() then
        return false
    end

    -- Check if in group content
    if not is_in_group_content() then
        return false
    end

    local player_hp = player:get_health_percentage()

    -- Priority 1: Lay on Hands (Party) - Save dying party member
    local party_loh_threshold = menu.elements.prot_party_loh_hp:get()
    local party_loh_player_min_hp = 70  -- Only heal party if we're >70% HP

    local loh_target = get_injured_party_member(party_loh_threshold, party_loh_player_min_hp)
    if loh_target and S.LAY_ON_HANDS_SELF:cooldown_up() then
        if S.LAY_ON_HANDS_SELF:cast_safe(loh_target, "Lay on Hands (Party Save)") then
            return true
        end
    end

    -- Priority 2: Word of Glory (Party) - Emergency party heal (with Shining Light only)
    local shining_light_stacks = player:get_buff_stacks(C.BUFFS.SHINING_LIGHT_FREE)
    if shining_light_stacks > 0 then
        local party_wog_threshold = menu.elements.prot_party_wog_hp:get()
        local party_wog_player_min_hp = 70

        local wog_target = get_injured_party_member(party_wog_threshold, party_wog_player_min_hp)
        if wog_target then
            if S.WORD_OF_GLORY_SELF:cast_safe(wog_target, "WoG (Party Save)", {skip_facing = true, skip_range = true, skip_resources = true}) then
                return true
            end
        end
    end

    -- Priority 3: Blessing of Protection (Party) - Physical immunity
    local party_bop_mode = menu.elements.prot_party_bop_mode:get()
    if party_bop_mode ~= MODE_DISABLED and party_bop_mode ~= MODE_MANUAL then
        local party_bop_threshold = menu.elements.prot_party_bop_hp:get()
        local bop_target = get_injured_party_member(party_bop_threshold, 50)

        if bop_target then
            local bop_filters = get_defensive_filters(
                party_bop_mode,
                party_bop_threshold,
                party_bop_threshold - 10,  -- Predicted HP
                2  -- Block time
            )

            if bop_filters then
                if S.BLESSING_OF_PROTECTION:cast_defensive(bop_target, bop_filters, "BoP (Party)", def_opts) then
                    return true
                end
            end
        end
    end

    -- Priority 4: Blessing of Sacrifice (Party) - Damage transfer
    local party_sacrifice_mode = menu.elements.prot_party_sacrifice_mode:get()
    if party_sacrifice_mode ~= MODE_DISABLED and party_sacrifice_mode ~= MODE_MANUAL then
        local self_hp_min = menu.elements.prot_party_sacrifice_self_hp_min:get()

        -- Only if we're healthy enough
        if player_hp >= self_hp_min then
            local party_sacrifice_threshold = menu.elements.prot_party_sacrifice_hp:get()
            local sacrifice_target = get_injured_party_member(party_sacrifice_threshold, self_hp_min)

            if sacrifice_target then
                local sacrifice_filters = get_defensive_filters(
                    party_sacrifice_mode,
                    party_sacrifice_threshold,
                    party_sacrifice_threshold - 10,  -- Predicted HP
                    2  -- Block time
                )

                if sacrifice_filters then
                    if S.BLESSING_OF_SACRIFICE:cast_defensive(sacrifice_target, sacrifice_filters, "Blessing of Sacrifice (Party)", def_opts) then
                        return true
                    end
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- MAIN ENTRY POINT
-- ============================================================================

M.Run = function(player, menu)
    if not player or not menu or not menu.elements then
        return false
    end

    -- Shared defensive options: Skip GCD (most defensives are off-GCD)
    ---@type unit_cast_opts
    local def_opts = { skip_gcd = true }

    -- Phase 1: EMERGENCY (HP ≤ 20%)
    if handle_emergency(player, menu, def_opts) then
        return true
    end

    -- Phase 2: MAJOR DEFENSIVES (Proactive damage smoothing)
    if handle_major_defensives(player, menu, def_opts) then
        return true
    end

    -- Phase 3: REACTIVE HEALING (Word of Glory)
    if handle_reactive_healing(player, menu) then
        return true
    end

    -- Phase 4: PARTY SUPPORT (if in group)
    if handle_party_support(player, menu, def_opts) then
        return true
    end

    return false
end

return M

-- DPS Rotation (IZI SDK Enhanced - Defensives Module Integration)
-- Data-driven priority list from 400 logs + SimC APL optimizations
-- Uses IZI SDK spell objects and cast_safe() methods
-- CRITICAL: Defensives module handles Consecration, SotR, WoG, Divine Purpose BEFORE rotation

local izi = require("common/izi_sdk")
local enums = require("common/enums")

---@type table
local S = require("spells")
local C = require("constants")
local RT = require("resource_tracker")
local dual_target = require("dual_targeting")
local utility_spells = require("utility_spells")
local target_priority = require("target_priority")
local tier_checker = require("tier_set_checker")
local defensives = require("defensives")

local M = {}

-- ============================================================================
-- PRIORITY LEVELS (for spell queue)
-- ============================================================================
-- Per Project Sylvanas docs: All DPS spells should use priority 1
local PRIORITY_DPS = 1

-- ============================================================================
-- HELPER: Check if checkbox AND keybind (if set) are both enabled
-- ============================================================================
---@param menu table The menu module
---@param checkbox_element any The checkbox menu element
---@param keybind_element any|nil The keybind menu element (optional)
---@return boolean True if feature is enabled (checkbox on AND keybind toggled on if exists)
local function is_feature_enabled(menu, checkbox_element, keybind_element)
    -- Check checkbox state
    local checkbox_enabled = false
    if checkbox_element then
        local success, result = pcall(function()
            return checkbox_element:get_state()
        end)
        if success then
            checkbox_enabled = result
        end
    end

    -- If checkbox is disabled, return false immediately
    if not checkbox_enabled then
        return false
    end

    -- If no keybind element provided, just return checkbox state
    if not keybind_element then
        return checkbox_enabled
    end

    -- Check if keybind has a key assigned
    local has_keybind = false
    local keybind_enabled = false
    pcall(function()
        local key_code = keybind_element:get_key_code()
        if key_code and key_code ~= 0 then
            has_keybind = true
            keybind_enabled = keybind_element:get_toggle_state()
        end
    end)

    -- If no keybind assigned, checkbox state determines everything
    -- If keybind assigned, both checkbox AND toggle must be enabled
    return checkbox_enabled and (not has_keybind or keybind_enabled)
end

-- ============================================================================
-- HELPER: Check if spell should be blocked for rez priority
-- ============================================================================
local function is_hp_spender_blocked(player)
    -- Block HP spenders if we're mousing over dead or rez is pending
    if utility_spells.is_mousing_over_dead or utility_spells.is_rez_pending then
        return true
    end

    -- TEMPLAR: Block SoTR when Hammer of Light Ready buff is active
    -- Don't waste HP before consuming the proc
    if player:buff_up(C.BUFFS.HAMMER_OF_LIGHT_READY) then
        return true
    end

    return false
end

-- ============================================================================
-- DPS ROTATION
-- ============================================================================

M.Run = function(player, menu)
    -- Exit early if mounted (prevent casting errors)
    if player:is_mounted() then
        return false
    end

    local target = player:get_target()

    -- ========================================================================
    -- MOVEMENT TRACKING (For Remix Time Logic)
    -- ========================================================================
    local game_time_ms = izi.now_game_time_ms()
    local last_movement_time_ms = M.last_movement_time_ms or 0
    
    -- Update movement tracking
    if player:is_moving() then
        M.last_movement_time_ms = game_time_ms
        last_movement_time_ms = game_time_ms
    end
    
    -- Time since last movement in seconds
    local time_since_last_movement_sec = (game_time_ms - last_movement_time_ms) / 1000

    -- ========================================================================
    -- TIER SET DETECTION
    -- ========================================================================
    -- Detect tier bonuses and hero spec for rotation adjustments
    local tier_status = tier_checker.GetTierStatus(player)
    local hero_spec = tier_checker.DetectHeroSpec(player)
    local tier_modifiers = tier_checker.GetTierPriorityModifiers(player, hero_spec)

    -- Auto-target if HUD target is invalid and we're in combat
    if not target or not target:is_alive() or not player:can_attack(target) then
        if player:is_in_combat() then
            -- Find nearest enemy to continue rotation using IZI SDK
            local nearby_enemies = player:get_enemies_in_range(40)

            if nearby_enemies and #nearby_enemies > 0 then
                -- Validate first enemy before using
                local first_enemy = nearby_enemies[1]
                if first_enemy and first_enemy:is_valid() and first_enemy:is_alive() then
                    target = first_enemy
                else
                    return false  -- No valid enemies
                end
            else
                return false  -- No enemies in range
            end
        else
            return false  -- Out of combat, no target needed
        end
    end

    -- Safety check: Ensure we have a valid target before continuing
    if not target or not target:is_alive() or not player:can_attack(target) then
        return false
    end

    local hp_current = RT.GetCurrentHolyPower(player)
    local hp_predicted = RT.PredictHolyPowerAfterQueue(player)

    -- Count nearby enemies for AoE decisions (SimC: spell_targets.shield_of_the_righteous)
    local nearby_enemies = RT.CountNearbyEnemies(C.AOE_THRESHOLDS.SCAN_RANGE())

    -- Get Time to Die (TTD) for offensive cooldown gating
    local ttd_global = izi.get_time_to_die_global()

    -- ========================================================================
    -- BASELINE MITIGATION (ABSOLUTE PRIORITY - 100% Uptime)
    -- ========================================================================
    -- Shield of the Righteous and Consecration are baseline defensives
    -- These MUST be maintained before anything else (including other defensives)

    -- Check if we're in the emergency WoG exception zone (15-35% HP, no Shining Light)
    local hp_pct = player:get_health_percentage()
    local shining_light_stacks = player:get_buff_stacks(C.BUFFS.SHINING_LIGHT_FREE)
    local emergency_wog_exception = (hp_pct >= 15 and hp_pct <= 35 and shining_light_stacks == 0)

    -- Shield of the Righteous: 100% uptime priority
    local has_sotr = player:buff_up(C.BUFFS.SHIELD_OF_THE_RIGHTEOUS)
    if not has_sotr and hp_current >= 3 and not emergency_wog_exception then
        if S.SHIELD_OF_THE_RIGHTEOUS:cast_safe(player, "SotR (Baseline Mitigation)") then
            return true
        end
    end

    -- Consecration: 100% uptime priority
    if not player:buff_up(C.BUFFS.CONSECRATION) then
        -- Check Sanctuary talent and stationary setting
        local has_sanctuary = S.HasTalent(379021)  -- Sanctuary: Can cast while moving
        local is_stationary = not player:is_moving()
        local stationary_only = menu.elements.prot_consecration_only_stationary:get_state()

        -- Logic: Can cast if Sanctuary OR (not stationary_only OR stationary)
        local can_cast_consec = has_sanctuary or (not stationary_only) or (stationary_only and is_stationary)

        if can_cast_consec then
            if S.CONSECRATION:cast_safe(player, "Consecration (Baseline Mitigation)") then
                return true
            end
        end
    end

    -- ========================================================================
    -- CRITICAL DEFENSIVES (High Priority - cast_defensive)
    -- ========================================================================
    -- Run defensives module - handles emergency, major defensives, healing, party support
    -- Uses IZI SDK's cast_defensive for intelligent health prediction
    if defensives.Run(player, menu) then
        return true  -- Defensive was used, don't run DPS rotation this frame
    end

    -- ========================================================================
    -- DPS ROTATION (Lower Priority than Defensives)
    -- ========================================================================
    -- Only proceed to DPS rotation if critical defensives are handled

    -- ========================================================================
    -- GRAND CRUSADER (ABSOLUTE HIGHEST DPS PRIORITY)
    -- ========================================================================
    -- Grand Crusader proc gives FREE Avenger's Shield reset - must be used immediately
    -- Missing this proc wastes a major cooldown reduction opportunity
    local grand_crusader_active = player:aura_up(C.BUFFS.GRAND_CRUSADER)

    -- HIGHEST priority if Grand Crusader proc active (free reset)
    if grand_crusader_active then
        -- Try cast on current target first
        if target and target:is_valid() and target:is_alive() then
            if S.AVENGERS_SHIELD:cast_safe(target, "Avenger's Shield (Grand Crusader)", {skip_facing = true}) then
                return true
            end
        else
            -- If no valid target, try to find one for the Grand Crusader proc
            local nearby_enemies = player:get_enemies_in_range(30)
            if nearby_enemies and #nearby_enemies > 0 then
                -- Validate first enemy before using
                local first_enemy = nearby_enemies[1]
                if first_enemy and first_enemy:is_valid() and first_enemy:is_alive() then
                    if S.AVENGERS_SHIELD:cast_safe(first_enemy, "Avenger's Shield (Grand Crusader - Auto Target)", {skip_facing = true}) then
                        return true
                    end
                end
            end
        end
    end

    -- ========================================================================
    -- TEMPLAR: HAMMER OF LIGHT (Transformation Spell)
    -- ========================================================================
    -- SimC: hammer_of_light,if=(buff.blessing_of_dawn.up|fight_remains<2)&
    --   (debuff.judgment.up|buff.hammer_of_light_ready.remains<2|
    --    buff.hammer_of_light_ready.stack>1|buff.hammer_of_light_free.up|
    --    (cooldown.eye_of_tyr.remains<3))
    --
    -- Hammer of Light is a transformation of Eye of Tyr (like Holy Armaments)
    -- Becomes available at 60 Light's Deliverance stacks
    --
    -- TIER SET BONUS (4pc): Hammer of Light can be cast 1 additional time after Eye of Tyr
    --                       +35% damage to primary target, strikes 3 additional targets
    --
    -- NOT GATED by weighted targeting - this is a limited-duration proc that must be used
    --
    -- Usage modes:
    -- - Immediate (default): Cast as soon as ready to prevent wasting proc
    -- - Optimal: Wait for Blessing of Dawn / buff expiring / Eye of Tyr sync

    local use_offensive_cds_hammer = menu.elements.prot_use_offensive_cds:get_state()

    if use_offensive_cds_hammer and menu.elements.prot_enable_hammer_of_light:get_state() and (S.HasTalent(427453) or S.HasTalent(427445)) then  -- Hammer of Light or Light's Guidance talent
        if player:buff_up(C.BUFFS.HAMMER_OF_LIGHT_READY) then
            local should_cast = false
            local wait_for_optimal = menu.elements.prot_hammer_of_light_mode:get_state()

            if wait_for_optimal then
                -- OPTIMAL MODE: Wait for ideal conditions

                -- Priority cast if Blessing of Dawn is active
                if player:buff_up(C.BUFFS.BLESSING_OF_DAWN) then
                    should_cast = true
                end

                -- Urgent cast if buff expires soon (<2s remaining)
                local hammer_remaining = player:buff_remains_sec(C.BUFFS.HAMMER_OF_LIGHT_READY)
                if hammer_remaining < C.HAMMER_OF_LIGHT.URGENT_CAST_THRESHOLD then
                    should_cast = true
                end

                -- Cast if Eye of Tyr CD < 3s (about to come up, use the proc)
                local eye_cd = S.EYE_OF_TYR:cooldown_remains()
                if eye_cd < C.HAMMER_OF_LIGHT.EYE_OF_TYR_SYNC_WINDOW then
                    should_cast = true
                end
            else
                -- IMMEDIATE MODE (default): Always cast when ready
                should_cast = true
            end

            if should_cast then
                -- Hammer of Light is a transformation spell (like Holy Armaments)
                -- Cast Hammer of Light using IZI SDK spell object
                if S.HAMMER_OF_LIGHT:cast_safe(target, "Hammer of Light (Templar)", {skip_facing = true}) then
                    return true
                end
            end
        end
    end

    -- ========================================================================
    -- COOLDOWNS (Gated by Weighted Targeting System)
    -- ========================================================================

    -- Check if we should use offensive cooldowns (checkbox AND keybind if set)
    local use_offensive_cds = is_feature_enabled(menu, menu.elements.prot_use_offensive_cds, menu.elements.prot_use_offensive_cds_keybind)
    local allow_cds_by_weight = true

    if use_offensive_cds and menu.elements.prot_cd_use_weighted_targeting:get_state() then
        allow_cds_by_weight = target_priority.should_use_cds(player, menu)
    end

    -- ========================================================================
    -- WEIGHTED COOLDOWNS (requires weight check to pass)
    -- ========================================================================
    
    -- Only execute CD logic if weight check passes
    if use_offensive_cds and allow_cds_by_weight then
        -- Avenging Wrath (20 casts/log)
        if menu.elements.prot_enable_avenging_wrath:get_state() then
            -- TTD Check: Skip if enemies die too soon
            local use_ttd_check = menu.elements.prot_avenging_wrath_use_ttd and menu.elements.prot_avenging_wrath_use_ttd:get_state()
            local ttd_threshold = use_ttd_check and menu.elements.prot_avenging_wrath_ttd_threshold:get() or 0
            local ttd_ok = not use_ttd_check or ttd_global >= ttd_threshold

            if ttd_ok then
                if S.AVENGING_WRATH:cast_safe(player, "Avenging Wrath") then
                    return true
                end
            end
        end

        -- ========================================================================
        -- HIGH PRIORITY COOLDOWNS (bypass weight system, checked immediately after AW)
        -- ========================================================================
        
        -- Divine Toll (22 casts/log)
        -- Short cooldown AoE ability - use on cooldown with highest priority
        -- Respects TTD settings if weighted targeting is enabled, but bypasses weight system
        if menu.elements.prot_enable_divine_toll:get_state() then
            -- Check TTD if weighted targeting is enabled and has a minimum TTD requirement
            local ttd_ok = true
            if menu.elements.prot_cd_use_weighted_targeting and menu.elements.prot_cd_use_weighted_targeting:get_state() then
                local min_ttd = menu.elements.prot_cd_min_ttd:get()
                if min_ttd > 0 and ttd_global > 0 and ttd_global < min_ttd then
                    ttd_ok = false  -- TTD too low, skip
                end
            end
            
            if ttd_ok then
                -- Divine Toll can be cast on target or self (AoE around player)
                -- Try casting on target first, fallback to player if no target
                local cast_target = target
                if not cast_target or not cast_target:is_valid() or not cast_target:is_alive() then
                    cast_target = player  -- Fallback to self if no valid target
                end
                
                if cast_target and cast_target:is_valid() then
                    if S.DIVINE_TOLL:cast_safe(cast_target, "Divine Toll", {skip_facing = true, skip_gcd = true}) then
                        return true
                    end
                end
            end
        end

        -- ========================================================================
        -- LEGION REMIX: ENHANCED LOGIC
        -- ========================================================================
        -- Remix Time: Refreshes major cooldowns when they have significant remaining time
        -- Twisted Crusade: Summons Infernal Dreadlord for 30s (1.5m CD)
        -- Felspike: Transforms Dreadlord into AoE damage
        --
        -- Logic based on Death Knight Remix implementation:
        -- - Remix Time only when major CDs are inactive and have 30+ seconds remaining
        -- - Felspike timing based on GCD + ping for precise execution
        -- - Movement validation for casting while moving
        if menu.elements.prot_legion_remix_enable and menu.elements.prot_legion_remix_enable:get_state() then
            
            -- ========================================================================
            -- REMIX TIME LOGIC (Refresh Major Cooldowns)
            -- ========================================================================
            -- Check if we should use Remix Time to refresh our major cooldowns
            -- Only use when big cooldowns are inactive and have significant remaining time
            if menu.elements.prot_remix_time_enable and menu.elements.prot_remix_time_enable:get_state() then
                
                -- Movement validation: Check if player can cast while moving or has been stationary
                local can_cast_while_moving = false -- TODO: Check for movement casting traits
                local remix_time_valid = can_cast_while_moving or (time_since_last_movement_sec >= 1.0) -- 1 second stationary
                
                if remix_time_valid then
                    -- Check if our major cooldowns are inactive
                    local has_avenging_wrath = player:buff_up(C.BUFFS.AVENGING_WRATH)
                    local has_divine_toll_active = false -- TODO: Track Divine Toll duration
                    local has_eye_of_tyr_active = false -- TODO: Track Eye of Tyr duration  
                    local has_twisted_crusade = player:buff_up(C.BUFFS.TWISTED_CRUSADE)
                    local has_bastion_of_light = player:buff_up(C.BUFFS.BASTION_OF_LIGHT)
                    
                    -- Make sure no major cooldowns are active
                    local cooldowns_inactive = not has_avenging_wrath and not has_divine_toll_active
                        and not has_eye_of_tyr_active and not has_twisted_crusade and not has_bastion_of_light
                    
                    if cooldowns_inactive then
                        -- Get cooldown remaining times for major abilities
                        local avenging_wrath_cd = S.AVENGING_WRATH:cooldown_remains()
                        local divine_toll_cd = S.DIVINE_TOLL:cooldown_remains()
                        local eye_of_tyr_cd = S.EYE_OF_TYR:cooldown_remains()
                        local twisted_crusade_cd = S.TWISTED_CRUSADE:cooldown_remains()
                        local bastion_of_light_cd = S.BASTION_OF_LIGHT:cooldown_remains()
                        
                        -- Find the longest remaining cooldown (minimum 30 seconds to be worthwhile)
                        local max_cooldown_sec = math.max(
                            avenging_wrath_cd,
                            divine_toll_cd, 
                            eye_of_tyr_cd,
                            twisted_crusade_cd,
                            bastion_of_light_cd
                        )
                        
                        -- Only use Remix Time if the longest cooldown is 30+ seconds
                        local should_remix_time = max_cooldown_sec >= 30.0
                        
                        if should_remix_time then
                            if S.REMIX_TIME:cast_safe(player, "Remix Time (Refresh Cooldowns)", {skip_facing = true, skip_range = true}) then
                                return true
                            end
                        end
                    end
                end
            end
            
            -- ========================================================================
            -- TWISTED CRUSADE + FELSPIKE LOGIC (Dynamic Spell System)
            -- ========================================================================
            -- Twisted Crusade (1237711) transforms into Felspike when used
            -- Felspike aura (1242997) appears when Felspike is available
            -- Logic: Track Twisted Crusade duration, use Felspike at 4s remaining
            
            if menu.elements.prot_twisted_crusade_enable and menu.elements.prot_twisted_crusade_enable:get_state() then
                
                local twisted_crusade_buff_active = player:buff_up(C.BUFFS.TWISTED_CRUSADE)
                local felspike_spell_available = false
                
                -- Check if we have Felspike aura OR if Twisted Crusade has transformed
                local felspike_aura_active = player:buff_up(C.TWISTED_CRUSADE.FELSPIKE_BUFF_ID)
                local felspike_spell_learned = S.FELSPIKE:is_learned()
                local twisted_spell_learned = S.TWISTED_CRUSADE:is_learned()
                
                -- State tracking for Felspike aura changes (no logging)
                M.last_felspike_state = M.last_felspike_state or felspike_aura_active
                if M.last_felspike_state ~= felspike_aura_active then
                    M.last_felspike_state = felspike_aura_active
                end
                
                -- Determine if Felspike spell is available
                if twisted_crusade_buff_active then
                    if felspike_aura_active then
                        felspike_spell_available = true
                    elseif felspike_spell_learned then
                        felspike_spell_available = true
                    else
                        felspike_spell_available = true
                    end
                end
                
                if twisted_crusade_buff_active and felspike_spell_available then
                    -- Felspike is available: Use main.lua timing logic
                    local twisted_crusade_remaining_sec = player:buff_remains_sec(C.BUFFS.TWISTED_CRUSADE) or 0
                    local nearby_enemies = target:get_enemies_in_splash_range_count(8)
                    
                    -- Use main.lua timing: GCD + ping for last possible GCD
                    local gcd = player:gcd() or 1.5
                    local ping_sec = 0.1  -- Approximate ping
                    local minimum_twisted_crusade_remaining_sec = gcd + ping_sec
                    
                    local should_cast_felspike = false
                    local cast_reason = ""
                    
                    if nearby_enemies >= 3 then
                        -- 3+ enemies: Use Felspike immediately
                        should_cast_felspike = true
                        cast_reason = "AoE"
                    elseif twisted_crusade_remaining_sec < minimum_twisted_crusade_remaining_sec then
                        -- Single target: Use main.lua timing logic (last possible GCD)
                        should_cast_felspike = true
                        cast_reason = "last GCD"
                    end
                    
                    if should_cast_felspike then
                        -- Replicate main.lua logic: Try Felspike with cast() not cast_safe()
                        local felspike_cast_result = false
                        local cast_method = ""
                        
                        -- Method 1: Try Felspike spell directly using cast() (like main.lua)
                        if felspike_spell_learned then
                            felspike_cast_result = S.FELSPIKE:cast()  -- Use cast() not cast_safe()
                            cast_method = "Felspike direct"
                        else
                            cast_method = "TC fallback"
                        end
                        
                        -- Method 2: Fallback to Twisted Crusade ID using cast()
                        if not felspike_cast_result and twisted_spell_learned then
                            felspike_cast_result = S.TWISTED_CRUSADE:cast()  -- Use cast() not cast_safe()
                            cast_method = "TC fallback"
                        end
                        
                        if felspike_cast_result then
                            return true
                        end
                    end
                else
                    -- Felspike not available: Cast Twisted Crusade with TTD validation
                    local ttd_ok = true
                    if menu.elements.prot_cd_use_weighted_targeting and menu.elements.prot_cd_use_weighted_targeting:get_state() then
                        local min_ttd = menu.elements.prot_cd_min_ttd:get()
                        if min_ttd > 0 and ttd_global > 0 and ttd_global < min_ttd then
                            ttd_ok = false
                        end
                    end
                    
                    if ttd_ok then
                        if S.TWISTED_CRUSADE:cast_safe(player, "Twisted Crusade", {skip_facing = true, skip_range = true, skip_gcd = true}) then
                            return true
                        end
                    end
                end
            end
        end

        -- Bastion of Light (Talent 378974)
        -- Next 5 Judgments generate +2 extra Holy Power
        -- Provides increased CDR when active
        -- Priority: Use on cooldown (don't hold it)
        if menu.elements.prot_enable_bastion_of_light:get_state() and S.HasTalent(378974) then
            -- Don't cast if buff is already active (still have charges left)
            if player:buff_down(C.BUFFS.BASTION_OF_LIGHT) then
                if S.BASTION_OF_LIGHT:cast_safe(player, "Bastion of Light", {skip_facing = true, skip_range = true}) then
                    return true
                end
            end
        end

        -- Eye of Tyr (42 casts/log)
        -- NOTE: This transforms into Hammer of Light when ready (handled above)
        -- SimC: eye_of_tyr,if=talent.lights_guidance.enabled (high priority)
        -- SimC: eye_of_tyr,if=(talent.inmost_light.enabled&raid_event.adds.in>=45|spell_targets>=3)&!talent.lights_deliverance.enabled
        if menu.elements.prot_enable_eye_of_tyr:get_state() and S.HasTalent(387174) then
            -- High priority if have Light's Guidance talent
            local has_lights_guidance = S.HasTalent(427445)

            -- Also boost priority at 3+ targets
            local boost_for_aoe = nearby_enemies >= C.AOE_THRESHOLDS.MEDIUM_AOE_THRESHOLD

            if has_lights_guidance or boost_for_aoe then
                if S.EYE_OF_TYR:cast_safe(player, "Eye of Tyr", {skip_facing = true}) then
                    return true
                end
            end
        end
    end

    -- ========================================================================
    -- HOLY ARMAMENTS (High Priority - Cast on CD)
    -- ========================================================================

    -- LIGHTSMITH: Sacred Weapon (22 casts/log)
    -- NOTE: Holy Armaments (432459) is a dynamic spell that alternates between Sacred Weapon and Holy Bulwark
    --
    -- HOW IT WORKS:
    -- - Holy Armament Override (432478) is a HIDDEN AURA that indicates which spell is NEXT
    -- - Override present = Sacred Weapon is the NEXT spell
    -- - Override absent = Holy Bulwark is the NEXT spell
    --
    -- CRITICAL: Check override BEFORE casting to know which spell will actually cast!
    -- API BUG: Sacred Weapon buff is reported as both Sacred Weapon AND Holy Bulwark
    -- Therefore, we MUST rely on the hidden aura, not the buff states
    --
    -- RULE: Block Sacred Weapon during Avenging Wrath (check override + AW state)
    if use_offensive_cds and allow_cds_by_weight and menu.elements.prot_enable_sacred_weapon:get_state() then
        -- CRITICAL: Check hidden aura FIRST to determine which spell will cast
        local has_override = player:has_aura(C.BUFFS.HOLY_ARMAMENT_OVERRIDE)  -- Use has_aura for hidden override
        
        -- If override is present, Sacred Weapon is next - check if we should block it
        if has_override then
            -- CRITICAL: Check if Sacred Weapon buff is already active - don't cast if buff is present
            -- (buff can be granted for free from other spells and tier set bonuses)
            local sw_active = player:buff_up(C.BUFFS.SACRED_WEAPON)
            if sw_active then
                -- Sacred Weapon buff already active, do NOT cast
            else
                local aw_active = player:buff_up(C.BUFFS.AVENGING_WRATH)
                local aw_cooldown = S.AVENGING_WRATH:cooldown_remains()
                
                -- Block Sacred Weapon if:
                -- 1. Avenging Wrath is active (BLOCK during AW)
                -- 2. Avenging Wrath cooldown <= 20s (don't cast right before AW)
                if aw_active then
                    -- AW is active, do NOT cast Sacred Weapon
                elseif aw_cooldown <= 20.0 then
                    -- AW coming up soon, do NOT cast Sacred Weapon
                else
                    -- Safe to cast Sacred Weapon (override present, buff not active, AW not active, AW not coming soon)
                    -- Also check Holy Bulwark buff as secondary validation (can be unreliable due to API bug)
                    local hb_active = player:buff_up(C.BUFFS.HOLY_BULWARK_ACTIVE)
                    
                    if not hb_active then
                        -- FINAL CHECK: Double-check AW is still not active right before casting
                        local aw_check_final = player:buff_up(C.BUFFS.AVENGING_WRATH)
                        if not aw_check_final then
                            if S.HOLY_ARMAMENTS:cast(player, "Sacred Weapon") then  -- Use cast() for dynamic spell
                                return true
                            end
                        end
                    end
                end
            end
        end
    end

    -- LIGHTSMITH: Holy Bulwark (14 casts/log)
    -- NOTE: Holy Armaments (432459) is a dynamic spell that alternates between Sacred Weapon and Holy Bulwark
    --
    -- HOW IT WORKS:
    -- - Holy Armament Override (432478) is a HIDDEN AURA that indicates which spell is NEXT
    -- - Override present = Sacred Weapon is the NEXT spell
    -- - Override absent = Holy Bulwark is the NEXT spell
    --
    -- CRITICAL: Check override BEFORE casting to know which spell will actually cast!
    -- API BUG: Sacred Weapon buff is reported as both Sacred Weapon AND Holy Bulwark
    -- Therefore, we MUST rely on the hidden aura, not the buff states
    --
    -- RULE: Allow Holy Bulwark during Avenging Wrath (check override only, no AW check)
    if use_offensive_cds and allow_cds_by_weight and menu.elements.prot_enable_holy_bulwark:get_state() then
        -- CRITICAL: Check hidden aura FIRST to determine which spell will cast
        local has_override = player:has_aura(C.BUFFS.HOLY_ARMAMENT_OVERRIDE)  -- Use has_aura for hidden override
        
        -- If override is absent, Holy Bulwark is next - can cast even during AW
        if not has_override then
            -- CRITICAL: Check if Holy Bulwark buff is already active - don't cast if buff is present
            -- (buff can be granted for free from other spells and tier set bonuses)
            local hb_active = player:buff_up(C.BUFFS.HOLY_BULWARK_ACTIVE)
            
            if not hb_active then
                local masterwork_stacks = player:get_buff_stacks(C.BUFFS.MASTERWORK)
                local charges = S.HOLY_ARMAMENTS:charges()
                local max_charges = S.HOLY_ARMAMENTS:max_charges()
                local priority_cast = false

                -- Priority if Masterwork at 5 stacks (4pc tier bonus)
                if tier_status.has_4pc and masterwork_stacks >= C.MASTERWORK.MAX_STACKS then
                    priority_cast = true
                end

                -- Priority if at 2 charges (would waste a charge)
                if charges and max_charges and charges >= max_charges then
                    priority_cast = true
                end

                if priority_cast then
                    -- Try to cast Holy Armaments - will cast Holy Bulwark
                    if S.HOLY_ARMAMENTS:cast(player, "Holy Bulwark (Priority)") then  -- Use cast() for dynamic spell
                        return true
                    end
                end

                -- Normal cast (ALLOWED during Avenging Wrath)
                if S.HOLY_ARMAMENTS:cast(player, "Holy Bulwark") then  -- Use cast() for dynamic spell
                    return true
                end
            end
        end
    end

    -- ========================================================================
    -- HOLY POWER GENERATORS (Priority Order with Buff Checks)
    -- ========================================================================

    -- Check for buff-based priority boosts using IZI SDK
    -- Blessed Assurance (433019): Boosts HP generator priority at <3 targets
    -- Shake the Heavens (431536): Boosts HP generator priority (Templar)
    local blessed_assurance_active = player:buff_up(C.BUFFS.BLESSED_ASSURANCE)
    local shake_heavens_active = player:buff_up(C.BUFFS.SHAKE_THE_HEAVENS)

    local has_generator_boost = blessed_assurance_active or shake_heavens_active
    local boost_active_st = has_generator_boost and nearby_enemies < C.AOE_THRESHOLDS.MEDIUM_AOE_THRESHOLD

    -- Judgment (911 casts/log) - HIGHEST PRIORITY GENERATOR
    -- SimC: judgment,target_if=min:debuff.judgment.remains,if=charges>=2|full_recharge_time<=gcd.max
    -- SimC: judgment,target_if=min:debuff.judgment.remains,if=spell_targets>3&buff.bulwark_of_righteous_fury.stack>=3&holy_power<3
    local urgent_judgment = RT.ShouldCastJudgmentUrgent()

    -- Boost Judgment priority at >3 targets with Bulwark stacks
    local bulwark_stacks = player:get_buff_stacks(C.BUFFS.BULWARK_OF_RIGHTEOUS_FURY)
    local boost_for_bulwark = nearby_enemies > C.AOE_THRESHOLDS.MEDIUM_AOE_THRESHOLD and
                                bulwark_stacks >= 3 and
                                hp_current < 3

    if urgent_judgment or boost_for_bulwark then
        -- Judgment is ranged (30 yards), use IZI SDK range check
        if target and target:is_valid() and target:is_in_range(30) then
            if S.JUDGMENT:cast_safe(target, "Judgment (Urgent/Bulwark)") then
                return true
            end
        end
    end

    -- Hammer of Wrath (94 casts/log) - GENERATOR (generates 1 HP)
    -- SimC APL priority: hammer_of_wrath (comes BEFORE normal Judgment)
    -- Baseline ability in TWW - no talent required
    -- Works on targets <20% HP OR during Avenging Wrath on ANY target
    -- IMPORTANT: This has higher priority than normal Judgment because it's big damage + HP generation
    if menu.elements.prot_enable_hammer_of_wrath:get_state() then
        local avenging_wrath_active = player:buff_up(C.BUFFS.AVENGING_WRATH)
        local target_hp = target:get_health_percentage()
        local can_use_how = target_hp < 20 or avenging_wrath_active

        if can_use_how then
            if S.HAMMER_OF_WRATH:cast_safe(target, "Hammer of Wrath") then
                return true
            end
        end
    end

    -- Normal Judgment cast (after Hammer of Wrath check)
    -- Judgment is ranged (30 yards), use IZI SDK range check
    if target and target:is_valid() and target:is_in_range(30) then
        if S.JUDGMENT:cast_safe(target, "Judgment") then
            return true
        end
    end

    -- Blessed Hammer (427 casts/log)
    -- SimC: blessed_hammer,if=buff.blessed_assurance.up&spell_targets<3
    -- Boosted priority when Blessed Assurance OR Shake the Heavens active at <3 targets
    --
    -- TIER SET BONUS (Lightsmith 2pc): Blessed Hammer activates Hammer and Anvil at 40% effectiveness
    --                                   More frequent procs = consistent DPS increase
    if S.HasTalent(204019) then
        if boost_active_st then
            if S.BLESSED_HAMMER:cast_safe(player, "Blessed Hammer (Buffed)", {skip_facing = true, skip_range = true}) then
                return true
            end
        end

        -- Normal priority
        if S.BLESSED_HAMMER:cast_safe(player, "Blessed Hammer", {skip_facing = true, skip_range = true}) then
            return true
        end
    end

    -- ========================================================================
    -- SHIELD OF THE RIGHTEOUS (Primary Holy Power Spender)
    -- ========================================================================
    -- Cast SoTr aggressively to maintain mitigation uptime
    -- Priority: Use at 3+ Holy Power, or 2+ if SoTr buff is about to expire, or FREE with Divine Purpose
    
    local holy_power = player:get_power(enums.power_type.HOLYPOWER)
    local has_sotr = player:buff_up(C.BUFFS.SHIELD_OF_THE_RIGHTEOUS)
    local sotr_remains = player:buff_remains_sec(C.BUFFS.SHIELD_OF_THE_RIGHTEOUS) or 0
    local has_divine_purpose = player:buff_up(C.BUFFS.DIVINE_PURPOSE)
    
    local should_cast_sotr = false
    local sotr_reason = ""
    
    -- Divine Purpose makes SoTr FREE - highest priority
    if has_divine_purpose then
        should_cast_sotr = true
        sotr_reason = "Divine Purpose FREE"
    elseif holy_power >= 3 then
        should_cast_sotr = true
        sotr_reason = "3+ Holy Power"
    elseif holy_power >= 2 and sotr_remains <= 2.0 then
        should_cast_sotr = true
        sotr_reason = "Refresh SoTr (2s remaining)"
    elseif holy_power >= 2 and hp_current <= 3 then
        should_cast_sotr = true
        sotr_reason = "Low health priority"
    end
    
    if should_cast_sotr then
        local cast_options = {skip_facing = true, skip_range = true}
        if has_divine_purpose then
            cast_options.skip_resources = true
        end
        
        if S.SHIELD_OF_THE_RIGHTEOUS:cast_safe(player, "Shield of the Righteous (" .. sotr_reason .. ")", cast_options) then
            return true
        end
    end

    -- Hammer of Wrath as filler when both Judgment and Blessed Hammer are on cooldown
    -- This ensures we use HoW more frequently for damage + HP generation
    if menu.elements.prot_enable_hammer_of_wrath:get_state() then
        local judgment_cd = S.JUDGMENT:cooldown_remains()
        local blessed_hammer_cd = S.HasTalent(204019) and S.BLESSED_HAMMER:cooldown_remains() or 999
        
        -- If both are on cooldown (>0.5s), use Hammer of Wrath as filler
        if judgment_cd > 0.5 and blessed_hammer_cd > 0.5 then
            if S.HAMMER_OF_WRATH:cast_safe(target, "Hammer of Wrath (Filler CD)") then
                return true
            end
        end
    end

    -- Empyrean Hammer (Templar, 704 casts/log)
    -- TIER SET BONUS (2pc): +20% crit damage, 50% chance for +1 Light's Deliverance stack
    --                       Easier to maintain Shake the Heavens and Sacrosanct Crusade
    if S.HasTalent(432616) then
        if S.EMPYREAN_HAMMER:cast_safe(target, "Empyrean Hammer") then
            return true
        end
    end

    -- Avenger's Shield (142 casts/log)
    -- SimC: avengers_shield,if=!buff.bulwark_of_righteous_fury.up&talent.bulwark_of_righteous_fury.enabled&spell_targets>=3
    -- SimC: avengers_shield,if=!talent.lights_guidance.enabled

    -- Priority cast to build Bulwark stacks at 3+ targets
    local bulwark_active = player:buff_up(C.BUFFS.BULWARK_OF_RIGHTEOUS_FURY)
    local build_bulwark = nearby_enemies >= C.AOE_THRESHOLDS.MEDIUM_AOE_THRESHOLD and
                          S.HasTalent(386653) and  -- Bulwark talent
                          not bulwark_active

    if build_bulwark then
        if S.AVENGERS_SHIELD:cast_safe(target, "Avenger's Shield (Build Bulwark)", {skip_facing = true}) then
            return true
        end
    end

    -- Normal cast with charges
    if S.HasCharges(31935) then
        if S.AVENGERS_SHIELD:cast_safe(target, "Avenger's Shield") then
            return true
        end
    end

    -- Eye of Tyr (lower priority if not boosted above)
    if use_offensive_cds and menu.elements.prot_enable_eye_of_tyr:get_state() and S.HasTalent(387174) then
        if S.EYE_OF_TYR:cast_safe(player, "Eye of Tyr", {skip_facing = true}) then
            return true
        end
    end

    -- ========================================================================
    -- TRUE FILLER (Only when Shield of the Righteous is active = 100% uptime)
    -- ========================================================================
    -- These abilities are normally restricted to specific conditions (execute range, procs, etc.)
    -- but can be used as filler when we have nothing else to cast and mitigation is covered
    
    local has_sotr_active = player:buff_up(C.BUFFS.SHIELD_OF_THE_RIGHTEOUS)
    
    if has_sotr_active then
        -- Hammer of Wrath as filler (even outside execute range/AW)
        if menu.elements.prot_enable_hammer_of_wrath:get_state() then
            if S.HAMMER_OF_WRATH:cast_safe(target, "Hammer of Wrath (Filler)") then
                return true
            end
        end
        
        -- Avenger's Shield as filler (even without charges, will cast if off CD)
        if S.AVENGERS_SHIELD:cast_safe(target, "Avenger's Shield (Filler)", {skip_facing = true}) then
            return true
        end
    end

    return false
end

return M

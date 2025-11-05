-- Protection Paladin Rotation V2
-- Main entry point and callback registration

local core = _G.core
local izi = require("common/izi_sdk")
izi.apply()  -- CRITICAL: Must call this immediately to patch game_object methods
local spell_queue = require("common/modules/spell_queue")
local plugin_helper = require("common/utility/plugin_helper")
local control_panel_helper = require("common/utility/control_panel_helper")
local auto_attack_helper = require("common/utility/auto_attack_helper")
local unit_helper = require("common/utility/unit_helper")
local enums = require("common/enums")
local buff_manager = require("common/modules/buff_manager")
local health_prediction = require("common/modules/health_prediction")

local S = require("spells")
local defensives = require("defensives")
local rotation = require("rotation")
local blessings = require("blessings")
local utility_spells = require("utility_spells")
local interrupts = require("interrupts")
local auto_loot = require("auto_loot")
local potions = require("potions")
local anti_afk = require("anti_afk")
local legion_remix_esp = require("legion_remix_esp")
local menu = require("menu")

-- ============================================================================
-- THROTTLING
-- ============================================================================

local last_cast_time = 0.0
local CAST_THROTTLE = 250  -- Minimum delay between cast attempts (milliseconds)

-- ============================================================================
-- HELPER: Check if checkbox AND keybind (if set) are both enabled
-- ============================================================================
---@param checkbox_element any The checkbox menu element
---@param keybind_element any|nil The keybind menu element (optional)
---@return boolean True if feature is enabled (checkbox on AND keybind toggled on if exists)
local function is_feature_enabled(checkbox_element, keybind_element)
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
-- MAIN ROTATION CALLBACK
-- ============================================================================

local function on_update()
    -- ========================================================================
    -- LEGION REMIX ESP: Runs independently of rotation state
    -- ========================================================================
    if menu and menu.elements and menu.elements.prot_legion_remix_esp_enable then
        local esp_enabled = false
        pcall(function()
            esp_enabled = menu.elements.prot_legion_remix_esp_enable:get_state()
        end)

        if esp_enabled then
            legion_remix_esp.on_update()
        end
    end

    -- Check menu elements exist
    if not menu.elements or not menu.elements.prot_enable_keybind or not menu.elements.prot_enable_checkbox then
        return
    end

    -- Get keybind toggle state
    local is_keybind_enabled = false
    local keybind_success, keybind_result = pcall(function()
        return menu.elements.prot_enable_keybind:get_toggle_state()
    end)
    if keybind_success then
        is_keybind_enabled = keybind_result
    end

    -- Get master checkbox state
    local is_checkbox_enabled = false
    local checkbox_success, checkbox_result = pcall(function()
        return menu.elements.prot_enable_checkbox:get_state()
    end)
    if checkbox_success then
        is_checkbox_enabled = checkbox_result
    end

    -- Master checkbox AND keybind must both be enabled
    if not is_checkbox_enabled or not is_keybind_enabled then
        return  -- Exit if either master checkbox OR keybind is toggled OFF
    end

    local player = izi.me()
    if not player or not player:is_alive() or player:is_dead() or player:is_ghost() then
        return
    end

    -- ========================================================================
    -- UTILITY SPELLS: Aura switching, taunt, cleanse (runs even when mounted)
    -- ========================================================================
    if utility_spells.Run(player, menu) then
        return
    end

    -- Draw visual helpers (works in and out of combat, even when mounted)
    utility_spells.draw_visual_helpers(player, menu)

    -- Exit if mounted (after utility spells and visual helpers have run)
    if player:is_mounted() then
        return
    end

    -- Line of Sight Glow (works in and out of combat)
    if menu.elements.prot_glow_los_enable:get_state() then
        local player_pos = player:get_position()
        if player_pos then
            local glow_range = menu.elements.prot_glow_los_range:get()
            local enemies = unit_helper:get_enemy_list_around(player_pos, glow_range, true)

            for _, enemy in ipairs(enemies) do
                local enemy_pos = enemy:get_position()
                if enemy_pos then
                    -- trace_line returns true if in line of sight
                    local is_in_los = core.graphics.trace_line(player_pos, enemy_pos, enums.collision_flags.LineOfSight)
                    local is_glowing_already = enemy:is_glow()

                    if not is_in_los then
                        -- Enemy NOT in LOS - make it glow
                        if not is_glowing_already then
                            enemy:set_glow(true)
                        end
                    else
                        -- Enemy IS in LOS - remove glow if it was glowing
                        if is_glowing_already then
                            enemy:set_glow(false)
                        end
                    end
                end
            end
        end
    end
    -- ========================================================================
    -- AUTO-LOOT: Runs out of combat, before combat checks
    -- ========================================================================
    auto_loot.update(player, menu)

    -- ========================================================================
    -- ANTI-AFK: Runs always, independent of combat state
    -- ========================================================================
    anti_afk.Update(player, menu)

    -- ========================================================================
    -- OUT-OF-COMBAT BLESSED HAMMER: Generate Holy Power before pulls
    -- ========================================================================
    if not player:is_in_combat() then
        -- Get checkbox state
        local ooc_hammer_checkbox_enabled = false
        local ooc_checkbox_success, ooc_checkbox_result = pcall(function()
            return menu.elements.prot_ooc_blessed_hammer_enable:get_state()
        end)
        if ooc_checkbox_success then
            ooc_hammer_checkbox_enabled = ooc_checkbox_result
        end

        -- Check if keybind has a key assigned and if toggle is enabled
        local ooc_hammer_keybind_enabled = false
        local has_keybind = false
        local keybind_check_success, _ = pcall(function()
            local key_code = menu.elements.prot_ooc_blessed_hammer_keybind:get_key_code()
            if key_code and key_code ~= 0 then
                has_keybind = true
                ooc_hammer_keybind_enabled = menu.elements.prot_ooc_blessed_hammer_keybind:get_toggle_state()
            end
        end)

        -- If checkbox is enabled AND (no keybind OR keybind is toggled on)
        if ooc_hammer_checkbox_enabled and (not has_keybind or ooc_hammer_keybind_enabled) then
            local RT = require("resource_tracker")
            local current_hp = RT.GetCurrentHolyPower(player)
            local max_hp = RT.GetMaxHolyPower(player)

            -- Only cast if not at max Holy Power and Blessed Hammer is ready
            if current_hp < max_hp and S.IsReady(204019) then
                -- Use TryQueueTargetFast with skip_facing and skip_range since Blessed Hammer has no target requirement
                if S.TryQueueTargetFast(204019, player, 1, "Blessed Hammer (OOC HP Gen)", false, {skip_facing = true, skip_range = true}) then
                    return  -- Exit to allow the cast to go through
                end
            end
        end
    end

    -- Throttle to avoid spamming cast requests
    local current_time = core.game_time()
    if current_time - last_cast_time < CAST_THROTTLE then
        return
    end

    -- Check if we're in combat
    if not player:is_in_combat() then
        return
    end

    -- Avoid casting while already casting (with latency compensation)
    local network_latency = plugin_helper:get_latency()
    local cast_end_time = player:get_active_spell_cast_end_time()
    local cast_delta = math.max(cast_end_time - current_time, 0.0)
    if cast_delta > network_latency then
        return
    end

    -- ========================================================================
    -- AUTO-ATTACK: Ensure melee auto-attack is always on in combat
    -- ========================================================================
    local target = player:get_target()
    if target and target:is_valid() and target:is_alive() and player:can_attack(target) then
        if not auto_attack_helper:is_auto_attacking(player) then
            auto_attack_helper:start_attack(target, auto_attack_helper.ATTACK_TYPE.MELEE)
        end
    end

    -- ========================================================================
    -- PRIORITY ORDER: Potions > Interrupts > Blessings > Defensives > DPS
    -- ========================================================================
    -- Note: Utility spells (auras, taunt, cleanse, rez) already ran above

    -- 1. Potions - Health potion (emergency) and DPS potion (burst)
    -- NOTE: Potions don't trigger GCD, so we don't return after using them
    potions.Run(player, menu)

    -- 3. Interrupts - High priority to stop enemy casts
    if interrupts.Run(player, menu) then
        last_cast_time = current_time
        return
    end

    -- 4. Blessings - Party support
    if blessings.Run(player, menu) then
        last_cast_time = current_time
        return
    end

    -- 5. Defensives - Self-preservation (but skip if rez is pending to preserve resources)
    local use_defensives = is_feature_enabled(menu.elements.prot_use_defensives, menu.elements.prot_use_defensives_keybind)

    -- Skip defensives if rez is pending (preserve HP)
    if use_defensives and not utility_spells.is_rez_pending then
        if defensives.Run(player, menu) then
            last_cast_time = current_time
            return
        end
    end

    -- 6. DPS rotation - Lowest priority
    -- Rotation will internally skip HP spenders if mousing over dead or rez pending
    -- But will still cast HP generators (Judgment, Blessed Hammer, etc.)
    if rotation.Run(player, menu) then
        last_cast_time = current_time
    end

    -- ========================================================================
end

-- ============================================================================
-- MENU CALLBACK
-- ============================================================================

local function on_render_menu()
    -- Always render menu so user can access master enable checkbox
    local render_success, render_error = pcall(menu.render_menu)
    if not render_success then
        return
    end
end

-- ============================================================================
-- CONTROL PANEL CALLBACK
-- ============================================================================

local function on_render_control_panel()
    -- Only render control panel if master checkbox is enabled
    local is_enabled_checkbox = false
    if menu and menu.elements and menu.elements.prot_enable_checkbox then
        local checkbox_success, checkbox_result = pcall(function()
            return menu.elements.prot_enable_checkbox:get_state()
        end)
        if checkbox_success then
            is_enabled_checkbox = checkbox_result
        end
    end

    if not is_enabled_checkbox then
        return  -- Don't show control panel if rotation is disabled
    end

    -- Get keybind elements from menu
    local control_panel_elements = menu.get_control_panel_elements()
    if control_panel_elements then
        return control_panel_elements
    end

    return {}
end

-- ============================================================================
-- TALENT CHANGE CALLBACK
-- ============================================================================

local function on_talent_change()
    S.ClearTalentCache()
end

-- ============================================================================
-- RENDER CALLBACK (ESP)
-- ============================================================================

local function on_render()
    -- Check if Legion Remix ESP is enabled
    if menu and menu.elements and menu.elements.prot_legion_remix_esp_enable then
        local esp_enabled = false
        pcall(function()
            esp_enabled = menu.elements.prot_legion_remix_esp_enable:get_state()
        end)

        if esp_enabled then
            legion_remix_esp.on_render()
        end
    end
end

-- ============================================================================
-- INITIALIZATION
-- ============================================================================

core.register_on_update_callback(on_update)
core.register_on_render_callback(on_render)
core.register_on_render_menu_callback(on_render_menu)
core.register_on_render_control_panel_callback(on_render_control_panel)

-- Initialize Legion Remix ESP
legion_remix_esp.Initialize()
-- Initialize Anti-AFK
anti_afk.Initialize()

core.log("========================================")
core.log("Protection Paladin Rotation V2 - LOADED")
core.log("========================================")
core.log("Data Source: 400 M+15+ Combat Logs")
core.log("Features:")
core.log("  - Master Enable/Disable + Keybind")
core.log("  - Smoothing/Emergency Defensive Modes")
core.log("  - Automatic Blessings (Party Support)")
core.log("  - Utility: Aura/Taunt/Cleanse/Rez")
core.log("  - Interrupts: Custom OR Core Kicks")
core.log("  - Save/Load Settings")
core.log("  - TWW Season 3 Tier Set Detection")
core.log("========================================")
core.log("Enable rotation in menu to begin!")

-- ============================================================================
-- TIER SET DEBUG COMMAND
-- ============================================================================
local tier_checker = require("tier_set_checker")

_G.prot_paladin_check_tier = function()
    local player = izi.me()
    if not player then
        core.log("[Tier Check] Player not found!")
        return
    end
    
    local tier_status = tier_checker.GetTierStatus(player)
    local hero_spec = tier_checker.DetectHeroSpec(player)
    
    core.log("========================================")
    core.log("TIER SET STATUS - TWW Season 3")
    core.log("========================================")
    core.log(string.format("Hero Spec: %s", hero_spec:upper()))
    core.log(string.format("Equipped Pieces: %d/5", tier_status.equipped))
    core.log(string.format("2-Piece Bonus: %s", tier_status.has_2pc and "ACTIVE" or "inactive"))
    core.log(string.format("4-Piece Bonus: %s", tier_status.has_4pc and "ACTIVE" or "inactive"))
    core.log("========================================")
    
    if hero_spec == "templar" then
        if tier_status.has_2pc then
            core.log("2pc: Empyrean Hammer +20% crit dmg")
            core.log("     50% chance +1 Light's Deliverance")
        end
        if tier_status.has_4pc then
            core.log("4pc: Hammer of Light +35% dmg")
            core.log("     +3 additional targets")
            core.log("     +1 cast after Eye of Tyr")
        end
    elseif hero_spec == "lightsmith" then
        if tier_status.has_2pc then
            core.log("2pc: Hammer and Anvil +15% dmg")
            core.log("     Activates from BH/HotR at 40%")
        end
        if tier_status.has_4pc then
            core.log("4pc: Masterwork stacks to 5")
            core.log("     Lesser Weapon on allies")
        end
    end
    
    core.log("========================================")
end

core.log("Tier check: _G.prot_paladin_check_tier()")

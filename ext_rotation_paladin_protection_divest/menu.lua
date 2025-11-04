-- ============================================================================
-- Protection Paladin – Menu (Data-Driven Rotation)
-- ============================================================================

local core  = _G.core                                            ---@type core
local C     = require("constants")                                -- project constants
local color = require("common/color")                            ---@type color
local key_helper            = require("common/utility/key_helper")
local control_panel_helper  = require("common/utility/control_panel_helper")

-- Optional dependency: settings_manager (gracefully degrades)
local settings_manager = (function()
    local ok, sm = pcall(require, "settings_manager")
    if ok then return sm end
    return {
        register_defaults = function() end,
        load_local        = function() end,
        save_local        = function() end,
        reset             = function() end,
    }
end)()

-- ---------------------------------------------------------------------------
-- Public table
-- ---------------------------------------------------------------------------
local M = {
    elements = {},  -- every core.menu element lives here
    defaults = {},  -- mirrors initial values for settings_manager
}

-- Helper to sanitize strings for use as IDs
local function sanitize_id(str)
    return str:gsub("[^%w]+", "_"):lower()
end

-- ---------------------------------------------------------------------------
-- Create menu elements
-- ---------------------------------------------------------------------------
local function init()
    if next(M.elements) ~= nil then return end -- already initialised

    -- ========== Root & sub‑trees ==========
    M.elements.main_tree = core.menu.tree_node()
    M.elements.offensive_tree = core.menu.tree_node()
    M.elements.defensive_tree = core.menu.tree_node()
    M.elements.blessings_tree = core.menu.tree_node()
    M.elements.utility_tree = core.menu.tree_node()
    M.elements.interrupts_tree = core.menu.tree_node()
    M.elements.keybind_tree = core.menu.tree_node()
    M.elements.settings_tree = core.menu.tree_node()

    -- Offensive sub-trees
    M.elements.major_cds_tree = core.menu.tree_node()
    M.elements.hero_talents_tree = core.menu.tree_node()
    M.elements.weighted_targeting_tree = core.menu.tree_node()

    -- Defensive sub-trees
    M.elements.ardent_tree = core.menu.tree_node()
    M.elements.guardian_tree = core.menu.tree_node()
    M.elements.wog_tree = core.menu.tree_node()
    M.elements.loh_tree = core.menu.tree_node()
    M.elements.divine_shield_tree = core.menu.tree_node()

    -- Blessings sub-trees
    M.elements.sacrifice_tree = core.menu.tree_node()
    M.elements.protection_tree = core.menu.tree_node()
    M.elements.spellwarding_tree = core.menu.tree_node()
    M.elements.freedom_tree = core.menu.tree_node()

    -- Legion Remix sub-tree
    M.elements.legion_remix_tree = core.menu.tree_node()

    -- ========== Master enable ==========
    M.elements.prot_enable_checkbox = core.menu.checkbox(false, "prot_enable_checkbox")
    M.defaults.prot_enable_checkbox = false

    M.elements.prot_enable_keybind = core.menu.keybind(0, true, "prot_enable_keybind")
    M.defaults.prot_enable_keybind = { key = 0, toggle = true }

    -- ========== Offensive Settings ==========
    M.elements.prot_use_offensive_cds = core.menu.checkbox(true, "prot_use_offensive_cds")
    M.defaults.prot_use_offensive_cds = true

    M.elements.prot_use_offensive_cds_keybind = core.menu.keybind(0, true, "prot_use_offensive_cds_keybind")
    M.defaults.prot_use_offensive_cds_keybind = { key = 0, toggle = true }

    -- Individual CD toggles
    M.elements.prot_enable_avenging_wrath = core.menu.checkbox(true, "prot_enable_avenging_wrath")
    M.defaults.prot_enable_avenging_wrath = true

    M.elements.prot_enable_divine_toll = core.menu.checkbox(true, "prot_enable_divine_toll")
    M.defaults.prot_enable_divine_toll = true

    M.elements.prot_enable_eye_of_tyr = core.menu.checkbox(true, "prot_enable_eye_of_tyr")
    M.defaults.prot_enable_eye_of_tyr = true

    M.elements.prot_enable_bastion_of_light = core.menu.checkbox(true, "prot_enable_bastion_of_light")
    M.defaults.prot_enable_bastion_of_light = true

    M.elements.prot_enable_hammer_of_wrath = core.menu.checkbox(true, "prot_enable_hammer_of_wrath")
    M.defaults.prot_enable_hammer_of_wrath = true

    -- Hero Talents (Templar)
    M.elements.prot_enable_hammer_of_light = core.menu.checkbox(true, "prot_enable_hammer_of_light")
    M.defaults.prot_enable_hammer_of_light = true

    M.elements.prot_hammer_of_light_mode = core.menu.checkbox(false, "prot_hammer_of_light_mode")
    M.defaults.prot_hammer_of_light_mode = false

    -- Hero Talents (Lightsmith)
    M.elements.prot_enable_sacred_weapon = core.menu.checkbox(true, "prot_enable_sacred_weapon")
    M.defaults.prot_enable_sacred_weapon = true

    M.elements.prot_enable_holy_bulwark = core.menu.checkbox(true, "prot_enable_holy_bulwark")
    M.defaults.prot_enable_holy_bulwark = true

    -- Consecration Settings
    M.elements.prot_consecration_only_stationary = core.menu.checkbox(false, "prot_consecration_only_stationary")
    M.defaults.prot_consecration_only_stationary = false

    -- Out-of-Combat Blessed Hammer (HP Generation)
    M.elements.prot_ooc_blessed_hammer_enable = core.menu.checkbox(false, "prot_ooc_blessed_hammer_enable")
    M.defaults.prot_ooc_blessed_hammer_enable = false

    M.elements.prot_ooc_blessed_hammer_keybind = core.menu.keybind(0, true, "prot_ooc_blessed_hammer_keybind")
    M.defaults.prot_ooc_blessed_hammer_keybind = { key = 0, toggle = true }

    -- Weighted Targeting System (Offensive CD Gating)
    M.elements.prot_cd_use_weighted_targeting = core.menu.checkbox(true, "prot_cd_use_weighted_targeting")
    M.defaults.prot_cd_use_weighted_targeting = true

    M.elements.prot_cd_weight_threshold = core.menu.slider_int(40, 150, 80, "prot_cd_weight_threshold")
    M.defaults.prot_cd_weight_threshold = 80

    M.elements.prot_cd_min_ttd = core.menu.slider_float(0, 60, 10, "prot_cd_min_ttd")
    M.defaults.prot_cd_min_ttd = 10

    M.elements.prot_cd_always_use_on_bosses = core.menu.checkbox(true, "prot_cd_always_use_on_bosses")
    M.defaults.prot_cd_always_use_on_bosses = true

    -- ========== Legion Remix Settings ==========
    M.elements.prot_legion_remix_enable = core.menu.checkbox(true, "prot_legion_remix_enable")
    M.defaults.prot_legion_remix_enable = true

    M.elements.prot_twisted_crusade_enable = core.menu.checkbox(true, "prot_twisted_crusade_enable")
    M.defaults.prot_twisted_crusade_enable = true

    M.elements.prot_twisted_crusade_felspike_threshold = core.menu.slider_int(1, 10, 3, "prot_twisted_crusade_felspike_threshold")
    M.defaults.prot_twisted_crusade_felspike_threshold = 3

    M.elements.prot_remix_time_enable = core.menu.checkbox(true, "prot_remix_time_enable")
    M.defaults.prot_remix_time_enable = true

    -- Legion Remix ESP
    M.elements.prot_legion_remix_esp_enable = core.menu.checkbox(true, "prot_legion_remix_esp_enable")
    M.defaults.prot_legion_remix_esp_enable = true

    -- ========== Time to Die (TTD) Settings ==========
    -- Avenging Wrath
    M.elements.prot_avenging_wrath_use_ttd = core.menu.checkbox(true, "prot_avenging_wrath_use_ttd")
    M.defaults.prot_avenging_wrath_use_ttd = true
    M.elements.prot_avenging_wrath_ttd_threshold = core.menu.slider_int(5, 60, 20, "prot_avenging_wrath_ttd_threshold")
    M.defaults.prot_avenging_wrath_ttd_threshold = 20

    -- Ardent Defender
    M.elements.prot_ardent_defender_use_ttd = core.menu.checkbox(true, "prot_ardent_defender_use_ttd")
    M.defaults.prot_ardent_defender_use_ttd = true
    M.elements.prot_ardent_defender_ttd_threshold = core.menu.slider_int(5, 60, 15, "prot_ardent_defender_ttd_threshold")
    M.defaults.prot_ardent_defender_ttd_threshold = 15

    -- Guardian of Ancient Kings
    M.elements.prot_guardian_kings_use_ttd = core.menu.checkbox(true, "prot_guardian_kings_use_ttd")
    M.defaults.prot_guardian_kings_use_ttd = true
    M.elements.prot_guardian_kings_ttd_threshold = core.menu.slider_int(5, 60, 12, "prot_guardian_kings_ttd_threshold")
    M.defaults.prot_guardian_kings_ttd_threshold = 12

    -- Divine Shield
    M.elements.prot_divine_shield_use_ttd = core.menu.checkbox(true, "prot_divine_shield_use_ttd")
    M.defaults.prot_divine_shield_use_ttd = true
    M.elements.prot_divine_shield_ttd_threshold = core.menu.slider_int(5, 60, 10, "prot_divine_shield_ttd_threshold")
    M.defaults.prot_divine_shield_ttd_threshold = 10

    -- ========== Danger Awareness Settings ==========
    -- ========== Defensive Settings ==========
    M.elements.prot_use_defensives = core.menu.checkbox(true, "prot_use_defensives")
    M.defaults.prot_use_defensives = true

    M.elements.prot_use_defensives_keybind = core.menu.keybind(0, true, "prot_use_defensives_keybind")
    M.defaults.prot_use_defensives_keybind = { key = 0, toggle = true }

    -- ========== NEW DEFENSIVE SYSTEM (Mode-Based with Comboboxes) ==========

    -- Defensive Mode Constants (for comboboxes - 1-indexed)
    -- 1 = Disabled, 2 = Proactive (prediction), 3 = Reactive (current HP)

    -- Divine Shield (Emergency + Proactive)
    M.elements.prot_divine_shield_mode = core.menu.combobox(2, "prot_divine_shield_mode")  -- Default: Proactive (2)
    M.defaults.prot_divine_shield_mode = 2

    M.elements.prot_divine_shield_hp = core.menu.slider_int(10, 100, 60, "prot_divine_shield_hp")
    M.defaults.prot_divine_shield_hp = 60

    M.elements.prot_divine_shield_predicted_hp = core.menu.slider_int(10, 100, 50, "prot_divine_shield_predicted_hp")
    M.defaults.prot_divine_shield_predicted_hp = 50

    -- Guardian of Ancient Kings
    M.elements.prot_goak_mode = core.menu.combobox(2, "prot_goak_mode")  -- Default: Proactive (2)
    M.defaults.prot_goak_mode = 2

    M.elements.prot_goak_hp = core.menu.slider_int(10, 100, 60, "prot_goak_hp")
    M.defaults.prot_goak_hp = 60

    M.elements.prot_goak_predicted_hp = core.menu.slider_int(10, 100, 50, "prot_goak_predicted_hp")
    M.defaults.prot_goak_predicted_hp = 50

    -- Ardent Defender
    M.elements.prot_ardent_mode = core.menu.combobox(2, "prot_ardent_mode")  -- Default: Proactive (2)
    M.defaults.prot_ardent_mode = 2

    M.elements.prot_ardent_hp = core.menu.slider_int(10, 100, 65, "prot_ardent_hp")
    M.defaults.prot_ardent_hp = 65

    M.elements.prot_ardent_predicted_hp = core.menu.slider_int(10, 100, 55, "prot_ardent_predicted_hp")
    M.defaults.prot_ardent_predicted_hp = 55

    -- Lay on Hands (Self) - Special 3-option mode (no Proactive)
    M.elements.prot_loh_mode = core.menu.combobox(2, "prot_loh_mode")  -- Default: Reactive (2 in 3-option array)
    M.defaults.prot_loh_mode = 2

    M.elements.prot_loh_hp = core.menu.slider_int(10, 100, 20, "prot_loh_hp")
    M.defaults.prot_loh_hp = 20

    -- Holy Bulwark
    M.elements.prot_holy_bulwark_mode = core.menu.combobox(2, "prot_holy_bulwark_mode")  -- Default: Proactive (2)
    M.defaults.prot_holy_bulwark_mode = 2

    M.elements.prot_holy_bulwark_hp = core.menu.slider_int(10, 100, 90, "prot_holy_bulwark_hp")
    M.defaults.prot_holy_bulwark_hp = 90
    M.elements.prot_holy_bulwark_predicted_hp = core.menu.slider_int(10, 100, 80, "prot_holy_bulwark_predicted_hp")
    M.defaults.prot_holy_bulwark_predicted_hp = 80

    -- Blessing of Spellwarding (Self)
    M.elements.prot_spellwarding_self_mode = core.menu.combobox(2, "prot_spellwarding_self_mode")  -- Default: Proactive (2)
    M.defaults.prot_spellwarding_self_mode = 2

    M.elements.prot_spellwarding_self_hp = core.menu.slider_int(10, 100, 70, "prot_spellwarding_self_hp")
    M.defaults.prot_spellwarding_self_hp = 70

    M.elements.prot_spellwarding_self_predicted_hp = core.menu.slider_int(10, 100, 60, "prot_spellwarding_self_predicted_hp")
    M.defaults.prot_spellwarding_self_predicted_hp = 60

    -- Word of Glory (Shining Light stacks)
    M.elements.prot_wog_two_stack_hp = core.menu.slider_int(10, 100, 70, "prot_wog_two_stack_hp")
    M.defaults.prot_wog_two_stack_hp = 70

    M.elements.prot_wog_one_stack_hp = core.menu.slider_int(10, 100, 50, "prot_wog_one_stack_hp")
    M.defaults.prot_wog_one_stack_hp = 50

    -- ========== PARTY SUPPORT ==========
    M.elements.prot_enable_party_healing = core.menu.checkbox(true, "prot_enable_party_healing")
    M.defaults.prot_enable_party_healing = true

    -- Party Lay on Hands
    M.elements.prot_party_loh_hp = core.menu.slider_int(5, 50, 15, "prot_party_loh_hp")
    M.defaults.prot_party_loh_hp = 15

    -- Party Word of Glory
    M.elements.prot_party_wog_hp = core.menu.slider_int(5, 50, 15, "prot_party_wog_hp")
    M.defaults.prot_party_wog_hp = 15

    -- Party Blessing of Protection
    M.elements.prot_party_bop_mode = core.menu.combobox(2, "prot_party_bop_mode")  -- Default: Proactive (2)
    M.defaults.prot_party_bop_mode = 2

    M.elements.prot_party_bop_hp = core.menu.slider_int(5, 50, 25, "prot_party_bop_hp")
    M.defaults.prot_party_bop_hp = 25

    -- Party Blessing of Sacrifice
    M.elements.prot_party_sacrifice_mode = core.menu.combobox(2, "prot_party_sacrifice_mode")  -- Default: Proactive (2)
    M.defaults.prot_party_sacrifice_mode = 2

    M.elements.prot_party_sacrifice_hp = core.menu.slider_int(5, 50, 30, "prot_party_sacrifice_hp")
    M.defaults.prot_party_sacrifice_hp = 30

    M.elements.prot_party_sacrifice_self_hp_min = core.menu.slider_int(30, 100, 60, "prot_party_sacrifice_self_hp_min")
    M.defaults.prot_party_sacrifice_self_hp_min = 60

    -- Blessing of Freedom (Utility - not a defensive)
    M.elements.prot_freedom_enable = core.menu.checkbox(true, "prot_freedom_enable")
    M.defaults.prot_freedom_enable = true

    M.elements.prot_freedom_self_only = core.menu.checkbox(false, "prot_freedom_self_only")
    M.defaults.prot_freedom_self_only = false

    -- ========== BLESSING SYSTEM (OLD - For blessings.lua compatibility) ==========
    M.elements.prot_blessings_enable = core.menu.checkbox(true, "prot_blessings_enable")
    M.defaults.prot_blessings_enable = true

    -- Blessing of Sacrifice
    M.elements.prot_sacrifice_enable = core.menu.checkbox(true, "prot_sacrifice_enable")
    M.defaults.prot_sacrifice_enable = true

    M.elements.prot_sacrifice_raids = core.menu.checkbox(false, "prot_sacrifice_raids")
    M.defaults.prot_sacrifice_raids = false

    M.elements.prot_sacrifice_self_hp = core.menu.slider_int(30, 100, 60, "prot_sacrifice_self_hp")
    M.defaults.prot_sacrifice_self_hp = 60

    M.elements.prot_sacrifice_target_hp = core.menu.slider_int(10, 90, 50, "prot_sacrifice_target_hp")
    M.defaults.prot_sacrifice_target_hp = 50

    -- Blessing of Protection
    M.elements.prot_bop_enable = core.menu.checkbox(true, "prot_bop_enable")
    M.defaults.prot_bop_enable = true

    M.elements.prot_bop_predict_window = core.menu.slider_int(1, 10, 3, "prot_bop_predict_window")
    M.defaults.prot_bop_predict_window = 3

    M.elements.prot_bop_lethal_threshold = core.menu.slider_int(10, 90, 50, "prot_bop_lethal_threshold")
    M.defaults.prot_bop_lethal_threshold = 50

    -- Blessing of Spellwarding
    M.elements.prot_spellwarding_enable = core.menu.checkbox(true, "prot_spellwarding_enable")
    M.defaults.prot_spellwarding_enable = true

    M.elements.prot_spellwarding_raids = core.menu.checkbox(false, "prot_spellwarding_raids")
    M.defaults.prot_spellwarding_raids = false

    M.elements.prot_spellwarding_predict_window = core.menu.slider_int(1, 10, 3, "prot_spellwarding_predict_window")
    M.defaults.prot_spellwarding_predict_window = 3

    M.elements.prot_spellwarding_lethal_threshold = core.menu.slider_int(10, 90, 50, "prot_spellwarding_lethal_threshold")
    M.defaults.prot_spellwarding_lethal_threshold = 50

    -- ========== Utility Settings ==========
    -- Hand of Reckoning (Taunt)
    M.elements.prot_auto_taunt = core.menu.checkbox(true, "prot_auto_taunt")
    M.defaults.prot_auto_taunt = true

    M.elements.prot_taunt_raids = core.menu.checkbox(false, "prot_taunt_raids")
    M.defaults.prot_taunt_raids = false

    -- Cleanse Toxins
    M.elements.prot_auto_cleanse = core.menu.checkbox(true, "prot_auto_cleanse")
    M.defaults.prot_auto_cleanse = true

    -- Auto Aura Switching
    M.elements.prot_auto_aura = core.menu.checkbox(true, "prot_auto_aura")
    M.defaults.prot_auto_aura = true

    -- Auto-Potion Settings
    M.elements.prot_auto_dps_potion = core.menu.checkbox(true, "prot_auto_dps_potion")
    M.defaults.prot_auto_dps_potion = true

    M.elements.prot_auto_health_potion = core.menu.checkbox(true, "prot_auto_health_potion")
    M.defaults.prot_auto_health_potion = true

    M.elements.prot_health_potion_hp = core.menu.slider_int(10, 100, 40, "prot_health_potion_hp")
    M.defaults.prot_health_potion_hp = 40

    -- Auto-Loot (Combat Only)
    M.elements.auto_loot_tree = core.menu.tree_node()

    M.elements.prot_auto_loot_enable = core.menu.checkbox(true, "prot_auto_loot_enable")
    M.defaults.prot_auto_loot_enable = true

    M.elements.prot_auto_loot_range = core.menu.slider_float(1, 20, 8, "prot_auto_loot_range")
    M.defaults.prot_auto_loot_range = 8.0

    M.elements.prot_auto_loot_mode = core.menu.combobox(1, "prot_auto_loot_mode")  -- 1 = "All Items", 2 = "Gold Only"
    M.defaults.prot_auto_loot_mode = 1

    M.elements.prot_auto_loot_throttle = core.menu.slider_int(100, 2000, 500, "prot_auto_loot_throttle")
    M.defaults.prot_auto_loot_throttle = 500

    -- Anti-AFK
    M.elements.prot_anti_afk_enable = core.menu.checkbox(false, "prot_anti_afk_enable")
    M.defaults.prot_anti_afk_enable = false

    -- Intercession (Combat Rez)
    M.elements.prot_use_core_rez = core.menu.checkbox(false, "prot_use_core_rez")
    M.defaults.prot_use_core_rez = false

    M.elements.prot_auto_rez = core.menu.checkbox(true, "prot_auto_rez")
    M.defaults.prot_auto_rez = true

    -- ========== Visual Helpers ==========
    M.elements.prot_draw_dead_lines = core.menu.checkbox(true, "prot_draw_dead_lines")
    M.defaults.prot_draw_dead_lines = true

    M.elements.prot_draw_healer_line = core.menu.checkbox(true, "prot_draw_healer_line")
    M.defaults.prot_draw_healer_line = true

    M.elements.prot_show_rez_notifications = core.menu.checkbox(true, "prot_show_rez_notifications")
    M.defaults.prot_show_rez_notifications = true

    -- Line of Sight Glow
    M.elements.prot_glow_los_enable = core.menu.checkbox(false, "prot_glow_los_enable")
    M.defaults.prot_glow_los_enable = false

    M.elements.prot_glow_los_range = core.menu.slider_float(5, 60, 40, "prot_glow_los_range")
    M.defaults.prot_glow_los_range = 40.0

    -- ========== Interrupts ==========
    M.elements.prot_use_core_kicks = core.menu.checkbox(false, "prot_use_core_kicks")
    M.defaults.prot_use_core_kicks = false

    M.elements.prot_auto_interrupts = core.menu.checkbox(true, "prot_auto_interrupts")
    M.defaults.prot_auto_interrupts = true

    M.elements.prot_rebuke_enable = core.menu.checkbox(true, "prot_rebuke_enable")
    M.defaults.prot_rebuke_enable = true

    M.elements.prot_blinding_light_enable = core.menu.checkbox(true, "prot_blinding_light_enable")
    M.defaults.prot_blinding_light_enable = true

    M.elements.prot_hoj_enable = core.menu.checkbox(true, "prot_hoj_enable")
    M.defaults.prot_hoj_enable = true

    M.elements.prot_avengers_shield_interrupt_enable = core.menu.checkbox(true, "prot_avengers_shield_interrupt_enable")
    M.defaults.prot_avengers_shield_interrupt_enable = true

    M.elements.prot_interrupt_delay_percent = core.menu.slider_int(0, 95, 20, "prot_interrupt_delay_percent")
    M.defaults.prot_interrupt_delay_percent = 20

    -- ========== Settings ==========
    M.elements.prot_save_settings = core.menu.button("prot_save_settings")
    M.elements.prot_load_settings = core.menu.button("prot_load_settings")
    M.elements.prot_reset_settings = core.menu.button("prot_reset_settings")

    -- Register defaults with settings_manager
    pcall(function() settings_manager:register_defaults(M.defaults) end)
    pcall(function() settings_manager:load_local(M.elements) end)
end

-- ---------------------------------------------------------------------------
-- Render functions
-- ---------------------------------------------------------------------------

local function render_offensive()
    M.elements.offensive_tree:render("Offensive Settings", function()
        M.elements.prot_use_offensive_cds:render("Use Offensive Cooldowns", "Allows rotation to use major DPS cooldowns automatically.\nCan be toggled with keybind during combat.")

        if M.elements.prot_use_offensive_cds:get_state() then
            -- Major Cooldowns Sub-Tree
            M.elements.major_cds_tree:render("Major Cooldowns", function()
                M.elements.prot_enable_avenging_wrath:render("Enable Avenging Wrath", "20% damage and healing buff for 20 seconds.\nUse on cooldown for maximum DPS.")

                -- Avenging Wrath TTD Controls
                if M.elements.prot_enable_avenging_wrath:get_state() then
                    M.elements.prot_avenging_wrath_use_ttd:render("  Use TTD Gating", "Prevents wasting Avenging Wrath on enemies about to die.\nOnly casts if target has enough time remaining.")
                    if M.elements.prot_avenging_wrath_use_ttd:get_state() then
                        M.elements.prot_avenging_wrath_ttd_threshold:render("    TTD Threshold (seconds)", "Minimum target time to die before casting Avenging Wrath.\nDefault: 20 seconds (matches cooldown)")
                    end
                end

                M.elements.prot_enable_divine_toll:render("Enable Divine Toll", "Instant AoE damage + 5 targets hit.\nGreat for burst AoE and Holy Power generation.")
                M.elements.prot_enable_eye_of_tyr:render("Enable Eye of Tyr", "Ground AoE with damage reduction.\nOptional talent - only shows if talented.")
                M.elements.prot_enable_bastion_of_light:render("Enable Bastion of Light", "Talent: Next 5 Judgments generate +2 Holy Power.\nStrong Holy Power generation cooldown.\nUse during Avenging Wrath for maximum value.")
                M.elements.prot_enable_hammer_of_wrath:render("Enable Hammer of Wrath", "Execute ability (<20% HP) that generates Holy Power.\nHigh priority in execute range.")
            end)

            -- Hero Talents Sub-Tree
            M.elements.hero_talents_tree:render("Hero Talents", function()
                -- Check for Templar spec (Hammer of Light talent or Light's Guidance)
                local S = require("spells")
                if S.HasTalent(427453) or S.HasTalent(427445) then  -- Hammer of Light or Light's Guidance
                    M.elements.prot_enable_hammer_of_light:render("Enable Hammer of Light (Templar)", "Templar hero tree ability.\nStrong single-target damage proc.\nCasts automatically when buff is ready.")

                    if M.elements.prot_enable_hammer_of_light:get_state() then
                        M.elements.prot_hammer_of_light_mode:render("Wait for Optimal Conditions", "UNCHECKED (Default): Cast immediately when ready (prevents wasting proc)\nCHECKED: Wait for optimal conditions before casting:\n  - Blessing of Dawn active, OR\n  - Buff expiring soon (<2s), OR\n  - Eye of Tyr cooldown ready soon (<3s)\n\nRecommended: UNCHECKED (use immediately)")
                    end
                end

                -- Check for Lightsmith spec (Holy Armaments talent)
                if S.HasTalent(432472) or S.HasTalent(432459) then  -- Sacred Weapon or Holy Bulwark
                    M.elements.prot_enable_sacred_weapon:render("Enable Sacred Weapon (Lightsmith)", "Lightsmith hero tree ability.\nBuffs your next Divine Toll/WoG/LoH.")
                    M.elements.prot_enable_holy_bulwark:render("Enable Holy Bulwark (Lightsmith)", "Lightsmith hero tree ability.\nProvides damage reduction stacking buff.")
                end
            end)

            -- Consecration (single option, stays outside sub-tree)
            M.elements.prot_consecration_only_stationary:render("Consecration: Cast Only When Stationary", "When enabled, Consecration will only be cast when you are not moving.\nDisabled = Cast while moving (default)\nEnabled = Only cast when stationary")

            -- Out-of-Combat Blessed Hammer
            M.elements.prot_ooc_blessed_hammer_enable:render("Out-of-Combat Blessed Hammer", "Generates Holy Power before pulls using Blessed Hammer.\nWhen enabled, will spam Blessed Hammer while out of combat to build up to 5 Holy Power.\nAllows you to enter combat with mitigation (SotR) already available.\n\nUse keybind to toggle on/off quickly.")

            -- Weighted Targeting Sub-Tree
            M.elements.weighted_targeting_tree:render("Weighted Targeting (CD Protection)", function()
                M.elements.prot_cd_use_weighted_targeting:render("Enable Weighted Targeting", "Prevents wasting offensive CDs on low-value trash.\nAnalyzes pack composition (elites, rares, bosses) before using major cooldowns.\nAffected CDs: Avenging Wrath, Divine Toll, Bastion of Light, Eye of Tyr,\nHammer of Light, Sacred Weapon, Holy Bulwark")

                if M.elements.prot_cd_use_weighted_targeting:get_state() then
                    M.elements.prot_cd_weight_threshold:render("Pack Weight Threshold", "Minimum pack score required to use offensive CDs.\nLower = More lenient (use CDs more often)\nHigher = Stricter (save CDs for better packs)\n\nDefault: 80\n\nExample Scores:\n- 1 normal mob (15s TTD): ~15-30 (BLOCKED)\n- 5 normal mobs (25s TTD): ~120-140 (ALLOWED)\n- 1 elite (30s TTD): ~90-110 (ALLOWED)\n- 3 elites (30s TTD): ~130-160 (ALLOWED)\n- Boss: Always allowed (bypass)")
                    M.elements.prot_cd_min_ttd:render("Minimum Time-to-Die \n(seconds)", "Don't use CDs if pack will die within this many seconds.\nPrevents wasting CDs on packs that are already dying.\n\nDefault: 10 seconds\nSet to 0 to disable TTD checking")
                    M.elements.prot_cd_always_use_on_bosses:render("Always Use on Bosses", "Bypass weight system for boss units.\nRecommended: ENABLED\n\nWhen enabled, CDs will always be used on bosses\nregardless of weight threshold or TTD settings")
                end
            end)
        end
    end)
end

local function render_legion_remix()
    M.elements.legion_remix_tree:render("Legion Remix", function()
        M.elements.prot_legion_remix_enable:render("Enable Legion Remix",
            "Master toggle for all Legion Remix features.\nDisable this to turn off all Legion Remix abilities.")

        if M.elements.prot_legion_remix_enable:get_state() then
            core.menu.header():render("--- ESP (Collectibles Tracker) ---", color.cyan())
            M.elements.prot_legion_remix_esp_enable:render("Enable Legion Remix ESP",
                "Displays 3D text labels on Legion Remix collectible objects.\nHelps find Bronze Caches, Artifacts, and other collectibles.\nRuns independently of rotation state - works even when rotation is OFF.")

            core.menu.header():render("--- Twisted Crusade ---", color.purple())

            M.elements.prot_twisted_crusade_enable:render("Enable Twisted Crusade",
                "Summons an Infernal Dreadlord for 30 seconds (1.5m cooldown).\nTransforms into Felspike which can sacrifice the Dreadlord for AoE damage.\n\nLogic:\n- 1-3 enemies: Wait until 5s left on Dreadlord, then use Felspike\n- 4+ enemies: Use Felspike immediately")

            if M.elements.prot_twisted_crusade_enable:get_state() then
                M.elements.prot_twisted_crusade_felspike_threshold:render("Felspike Enemy Threshold",
                    "Number of enemies to trigger immediate Felspike usage.\nDefault: 3\n\n- At or below this number: Wait 5s before Felspike\n- Above this number: Use Felspike immediately\n\nExample:\n- Threshold = 3: On 1-3 enemies wait, on 4+ enemies use immediately\n- Threshold = 5: On 1-5 enemies wait, on 6+ enemies use immediately")
            end
            
            core.menu.header():render("--- Remix Time ---", color.orange())
            M.elements.prot_remix_time_enable:render("Enable Remix Time",
                "Automatically refreshes major cooldowns when they have 30+ seconds remaining.\nOnly casts when stationary for 1+ second and no major cooldowns are active.\n\nCooldowns tracked:\n- Avenging Wrath\n- Divine Toll\n- Eye of Tyr\n- Twisted Crusade\n- Bastion of Light\n\nThis maximizes the value of Remix Time by ensuring it always refreshes significant cooldown time.")
        end
    end)
end

local function render_defensive()
    M.elements.defensive_tree:render("Defensive Settings", function()
        M.elements.prot_use_defensives:render("Enable Automatic Defensives",
            "Uses IZI SDK's cast_defensive for intelligent health prediction.\nMode-based system with Proactive (prediction) and Reactive (current HP) options.")

        if M.elements.prot_use_defensives:get_state() then
            -- Defensive mode options for all comboboxes (3 options)
            local mode_options = {"Disabled", "Proactive", "Reactive"}

            core.menu.header():render("--- Major Defensives ---", color.yellow())

            -- Divine Shield
            M.elements.prot_divine_shield_mode:render("Divine Shield", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Uses health prediction (recommended)\nReactive = Only current HP\n\nDefault: Proactive\n8s immunity + Forbearance")
            local divine_shield_mode = M.elements.prot_divine_shield_mode:get()
            if divine_shield_mode == 2 then -- Proactive
                M.elements.prot_divine_shield_predicted_hp:render("  Predicted HP Threshold %", "Cast if predicted HP (after incoming damage) <= this. Default: 50%")
            elseif divine_shield_mode == 3 then -- Reactive
                M.elements.prot_divine_shield_hp:render("  Current HP Threshold %", "Cast if current HP <= this. Default: 60%")
            end

            -- Guardian of Ancient Kings
            M.elements.prot_goak_mode:render("Guardian of Ancient Kings", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Uses health prediction (recommended)\nReactive = Only current HP\n\nDefault: Proactive\n50% damage reduction for 8s")
            local goak_mode = M.elements.prot_goak_mode:get()
            if goak_mode == 2 then -- Proactive
                M.elements.prot_goak_predicted_hp:render("  Predicted HP Threshold %", "Cast if predicted HP <= this. Default: 50%")
            elseif goak_mode == 3 then -- Reactive
                M.elements.prot_goak_hp:render("  Current HP Threshold %", "Cast if current HP <= this. Default: 60%")
            end

            -- Ardent Defender
            M.elements.prot_ardent_mode:render("Ardent Defender", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Uses health prediction (recommended)\nReactive = Only current HP\n\nDefault: Proactive\n20% DR + cheat death (<=20% HP auto-activates)")
            local ardent_mode = M.elements.prot_ardent_mode:get()
            if ardent_mode == 2 then -- Proactive
                M.elements.prot_ardent_predicted_hp:render("  Predicted HP Threshold %", "Cast if predicted HP <= this. Default: 55%")
            elseif ardent_mode == 3 then -- Reactive
                M.elements.prot_ardent_hp:render("  Current HP Threshold %", "Cast if current HP <= this (only if >20%). Default: 65%")
            end

            -- Lay on Hands (Reactive only - it's a heal, doesn't use prediction)
            local loh_mode_options = {"Disabled", "Reactive"}
            M.elements.prot_loh_mode:render("Lay on Hands (Self)", loh_mode_options, "Select defensive mode:\n\nDisabled = Don't use\nReactive = Only current HP (recommended for heals)\n\nDefault: Reactive (it's a heal)\nFull heal + Forbearance")
            local loh_mode = M.elements.prot_loh_mode:get()
            if loh_mode == 2 then -- Reactive (index 2 in the 2-option array)
                M.elements.prot_loh_hp:render("  HP Threshold %", "Cast when HP <= this. Default: 20%")
            end

            -- Holy Bulwark
            M.elements.prot_holy_bulwark_mode:render("Holy Bulwark", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Use on CD (recommended)\nReactive = Only current HP\n\nDefault: Proactive\nLightsmith absorb shield")
            local holy_bulwark_mode = M.elements.prot_holy_bulwark_mode:get()
            if holy_bulwark_mode == 2 then -- Proactive
                M.elements.prot_holy_bulwark_predicted_hp:render("  Predicted HP Threshold %", "Cast if predicted HP <= this. Default: 80%")
            elseif holy_bulwark_mode == 3 then -- Reactive
                M.elements.prot_holy_bulwark_hp:render("  HP Threshold %", "Cast if HP <= this. Default: 90%")
            end

            -- Blessing of Spellwarding (Self)
            M.elements.prot_spellwarding_self_mode:render("Blessing of Spellwarding (Self)", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Uses health prediction (recommended)\nReactive = Only current HP\n\nDefault: Proactive\n10s magic immunity")
            local spellwarding_mode = M.elements.prot_spellwarding_self_mode:get()
            if spellwarding_mode == 2 then -- Proactive
                M.elements.prot_spellwarding_self_predicted_hp:render("  Predicted HP Threshold %", "Cast if predicted HP <= this. Default: 60%")
            elseif spellwarding_mode == 3 then -- Reactive
                M.elements.prot_spellwarding_self_hp:render("  Current HP Threshold %", "Cast if current HP <= this. Default: 70%")
            end

            core.menu.header():render("--- Reactive Healing (Word of Glory) ---", color.green())

            M.elements.prot_wog_two_stack_hp:render("WoG: 2 Shining Light Stacks HP %",
                "Use Word of Glory when you have 2 Shining Light stacks and HP <= this.\nDefault: 70% (Aggressive - don't waste free casts!)")
            M.elements.prot_wog_one_stack_hp:render("WoG: 1 Shining Light Stack HP %",
                "Use Word of Glory when you have 1 Shining Light stack and HP <= this.\nDefault: 50% (Conservative - save second stack)")

            core.menu.header():render("--- Party Support (Dungeons/Raids) ---", color.cyan())

            M.elements.prot_enable_party_healing:render("Enable Party Healing",
                "Automatically heal and protect party members in dungeons/raids.\nDisable for solo content.")

            if M.elements.prot_enable_party_healing:get_state() then
                M.elements.prot_party_loh_hp:render("Party Lay on Hands HP %",
                    "Cast LoH on party member when their HP <= this (requires your HP >= 70%). Default: 15%")
                M.elements.prot_party_wog_hp:render("Party Word of Glory HP %",
                    "Cast WoG on party member when their HP <= this (requires Shining Light + your HP >= 70%). Default: 15%")

                M.elements.prot_party_bop_mode:render("Party Blessing of Protection", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Uses health prediction\nReactive = Only current HP\n\nDefault: Proactive")
                local party_bop_mode = M.elements.prot_party_bop_mode:get()
                if party_bop_mode == 2 or party_bop_mode == 3 then -- Proactive or Reactive
                    M.elements.prot_party_bop_hp:render("  Party BoP HP %", "Cast on party member when HP <= this. Default: 25%")
                end

                M.elements.prot_party_sacrifice_mode:render("Party Blessing of Sacrifice", mode_options, "Select defensive mode:\n\nDisabled = Don't use\nProactive = Uses health prediction\nReactive = Only current HP\n\nDefault: Proactive")
                local party_sacrifice_mode = M.elements.prot_party_sacrifice_mode:get()
                if party_sacrifice_mode == 2 or party_sacrifice_mode == 3 then -- Proactive or Reactive
                    M.elements.prot_party_sacrifice_hp:render("  Party Sacrifice Target HP %", "Cast when party member HP <= this. Default: 30%")
                    M.elements.prot_party_sacrifice_self_hp_min:render("  Your Min HP Required %", "Only cast if your HP >= this. Default: 60%")
                end
            end
        end
    end)
end

local function render_blessings()
    M.elements.blessings_tree:render("Blessings (Party Support)", function()
        M.elements.prot_blessings_enable:render("Enable Automatic Blessings",
            "Automatically cast support blessings on party members.\nPrioritizes healers, then DPS.")

        if M.elements.prot_blessings_enable:get_state() then
            -- Blessing of Sacrifice Sub-Tree
            M.elements.sacrifice_tree:render("Blessing of Sacrifice", function()
                M.elements.prot_sacrifice_enable:render("Enable Blessing of Sacrifice",
                    "Transfers 30% of target's damage to you for 12 seconds.\nPriority: Healer > DPS.\nOnly if your HP is high enough.")

                if M.elements.prot_sacrifice_enable:get_state() then
                    M.elements.prot_sacrifice_raids:render("Use in Raids",
                        "Enable in raids. Default: M+ only.")
                    M.elements.prot_sacrifice_self_hp:render("Self HP Required %",
                        string.format("Only cast if your HP is above this threshold.\nDefault: %d%% (ensure you can survive transferred damage)", C.BLESSINGS.SACRIFICE_SELF_HP))
                    M.elements.prot_sacrifice_target_hp:render("Target HP Threshold %",
                        string.format("Cast on party member when their HP falls below this.\nDefault: %d%%", C.BLESSINGS.SACRIFICE_TARGET_HP))
                end
            end)

            -- Blessing of Protection Sub-Tree
            M.elements.protection_tree:render("Blessing of Protection", function()
                M.elements.prot_bop_enable:render("Enable Blessing of Protection",
                    "10 second immunity to physical damage.\nUses damage prediction to prevent lethal physical hits.\nPriority: Healer > DPS.")

                if M.elements.prot_bop_enable:get_state() then
                    M.elements.prot_bop_predict_window:render("Prediction Window (s)",
                        string.format("How far ahead to predict incoming physical damage.\nDefault: %.1f seconds", C.BLESSINGS.BOP_PREDICT_WINDOW))
                    M.elements.prot_bop_lethal_threshold:render("HP Threshold %",
                        "Cast if predicted damage would drop target below this HP%.\nExample: 30% = cast if they'd drop below 30% HP.\nHigher = more protective. Default: 30%")
                end
            end)

            -- Blessing of Spellwarding Sub-Tree
            M.elements.spellwarding_tree:render("Blessing of Spellwarding", function()
                M.elements.prot_spellwarding_enable:render("Enable Blessing of Spellwarding",
                    "10 second immunity to magical damage.\nUses damage prediction to prevent lethal magic hits.\nPriority: Self > Healer > DPS (M+ only).")

                if M.elements.prot_spellwarding_enable:get_state() then
                    M.elements.prot_spellwarding_raids:render("Use in Raids",
                        "Enable in raids. Default: M+ only.")
                    M.elements.prot_spellwarding_predict_window:render("Prediction Window (s)",
                        string.format("How far ahead to predict incoming magical damage.\nDefault: %.1f seconds", C.BLESSINGS.SPELLWARDING_PREDICT_WINDOW))
                    M.elements.prot_spellwarding_lethal_threshold:render("HP Threshold %",
                        "Cast if predicted damage would drop target below this HP%.\nExample: 30% = cast if they'd drop below 30% HP.\nHigher = more protective. Default: 30%")
                end
            end)

            -- Blessing of Freedom Sub-Tree
            M.elements.freedom_tree:render("Blessing of Freedom", function()
                M.elements.prot_freedom_enable:render("Enable Blessing of Freedom",
                    "Removes and prevents movement impairing effects for 8 seconds.\nPriority: Self > Healer (M+ only) > DPS (M+ only).")

                if M.elements.prot_freedom_enable:get_state() then
                    M.elements.prot_freedom_self_only:render("Self Only",
                        "Only cast on yourself. Disable party support.\nUseful in raids where you don't want to waste CDs on others.")
                end
            end)
        end
    end)
end

local function render_utility()
    M.elements.utility_tree:render("Utility Settings", function()

        core.menu.header():render("--- Rotation Essentials ---", color.yellow())
        -- Shield of the Righteous: Core mitigation maintained at 100% uptime (3+ HP)
        -- Only blocked during resurrection priority or Hammer of Light Ready proc
        -- Critical health fallback: Uses Word of Glory at ≤25% HP instead of SotR

        core.menu.header():render("--- Threat Management ---", color.red())
        M.elements.prot_auto_taunt:render("Auto Hand of Reckoning (Taunt)",
            "Automatically taunts enemies you've lost threat on.\nOnly targets actively in combat.\nDefault: M+ only (disable in raids).")

        if M.elements.prot_auto_taunt:get_state() then
            M.elements.prot_taunt_raids:render("Use in Raids",
                "Enable in raids. Default: OFF (M+ only).\nBe careful - can interfere with tank swaps!")
        end

        core.menu.header():render("--- Cleansing ---", color.green())
        M.elements.prot_auto_cleanse:render("Auto Cleanse Toxins",
            "Automatically dispels poisons and diseases.\nPriority: Self > Healer (M+) > DPS (M+).")

        core.menu.header():render("--- Aura Switching ---", color.cyan())
        M.elements.prot_auto_aura:render("Auto Aura Switching",
            "Automatically switches between Devotion Aura and Crusader Aura.\n\nDevotion Aura: Default (increased healing + damage reduction)\nCrusader Aura: When mounted or using Divine Steed (increased speed)\n\nDisable if you want to manually control your aura.")

        core.menu.header():render("--- Auto-Potion ---", color.purple())
        M.elements.prot_auto_dps_potion:render("Auto DPS Potion (Not Implemented)",
            "DPS potion functionality is not yet available.\nizi_sdk only supports health and mana potions.\nThis option is disabled and has no effect.")

        M.elements.prot_auto_health_potion:render("Auto Health Potion",
            "Automatically uses best available health potion when HP falls below threshold.\nEmergency health recovery during combat.\nUses izi_sdk to automatically select highest quality potion in bags.")

        if M.elements.prot_auto_health_potion:get_state() then
            M.elements.prot_health_potion_hp:render("Health Potion HP %",
                "Use health potion when HP falls below this percentage.\nDefault: 40% (emergency use)\nRecommended: 30-50% for tank survivability")
        end

        core.menu.header():render("--- Auto-Loot (Out of Combat) ---", color.cyan())
        M.elements.auto_loot_tree:render("Auto-Loot Settings", function()
            M.elements.prot_auto_loot_enable:render("Enable Auto-Loot",
                "Automatically loots dead enemies after combat.\nONLY works OUT OF COMBAT to prevent rotation interference.\nScans for lootable corpses within range and loots them.")

            if M.elements.prot_auto_loot_enable:get_state() then
                M.elements.prot_auto_loot_range:render("Loot Range (yards)",
                    "Maximum distance to loot corpses.\nDefault: 8 yards\nRecommended: 5-10 yards for M+ (closer = safer)")
                M.elements.prot_auto_loot_mode:render("Loot Mode", {"All Items", "Gold Only"},
                    "What to loot from corpses:\n- All Items: Loot everything (gold + items)\n- Gold Only: Only loot gold (skip items)")
                M.elements.prot_auto_loot_throttle:render("Loot Throttle (milliseconds)",
                    "Delay between loot attempts to prevent spam.\nDefault: 500ms (0.5 seconds)\nLower = faster looting, Higher = safer/less spam")
            end
        end)

        core.menu.header():render("", color.white())
        core.menu.header():render("--- Anti-AFK ---", color.yellow())
        M.elements.prot_anti_afk_enable:render("Enable Anti-AFK",
            "Prevents AFK kick by performing tiny movement every 60 seconds.\nUse responsibly - only when actively present.")

        core.menu.header():render("--- Combat Resurrection ---", color.purple())
        core.menu.header():render("Choose ONE combat rez mode:", color.yellow())

        -- Core Rez Module Option
        M.elements.prot_use_core_rez:render("Use Core Rez Module",
            "Use the universal core.rez module for automatic combat resurrection.\nDisables custom Protection Paladin rez logic.\nCore rez handles ALL specs automatically.\nRECOMMENDED for most users.")

        local using_core_rez = M.elements.prot_use_core_rez:get_state()

        if using_core_rez then
            core.menu.header():render("Core Rez Module is ACTIVE", color.green())
            core.menu.header():render("Custom rez logic is DISABLED", color.gray())
            core.menu.header():render("The core.rez module will handle all combat rez automatically.", color.white())
        else
            -- Custom Rez
            local C = require("constants")
            core.menu.header():render("--- Custom Protection Paladin Resurrection ---", color.orange())
            M.elements.prot_auto_rez:render("Enable Auto Resurrection (Custom)",
                string.format("HOW IT WORKS:\n" ..
                "1. Mouseover a dead party member's nameplate/frame\n" ..
                "2. Rotation pauses HP spenders (SoTR, WoG) to save resources\n" ..
                "3. Continue DPS rotation to generate Holy Power\n" ..
                "4. At 3 HP: Intercession auto-casts (no keybind needed!)\n" ..
                "5. Visual notifications guide you through the process\n\n" ..
                "Out of Combat: Redemption (%d) - no HP required\n" ..
                "In Combat: Intercession (%d) - requires 3 Holy Power\n\n" ..
                "Works on NPCs in follower dungeons!",
                C.UTILITY.REDEMPTION, C.UTILITY.INTERCESSION))
        end

        core.menu.header():render("", color.white())
        core.menu.header():render("--- Visual Helpers ---", color.cyan())

        M.elements.prot_draw_dead_lines:render("Draw Lines to Dead Party Members",
            "Draws RED lines from you to dead party members.\nHelps you quickly locate who needs resurrection.")

        M.elements.prot_draw_healer_line:render("Draw Line to Healer",
            "Draws a GREEN line from you to your party's healer.\nHelps you keep track of healer position for protective abilities.")

        M.elements.prot_show_rez_notifications:render("Show Rez Notifications",
            "Display on-screen text notifications when mousing over dead party members.\nShows HP generation status, rez availability, and casting progress.\nDisable if you find the notifications distracting.")

        core.menu.header():render("", color.white())
        M.elements.prot_glow_los_enable:render("Glow Enemies Not in Line of Sight",
            "Highlights enemies that are not in direct line of sight.\nUseful for identifying targets behind obstacles or around corners.\nDefault: OFF (performance impact)")

        if M.elements.prot_glow_los_enable:get_state() then
            M.elements.prot_glow_los_range:render("LOS Glow Range (yards)",
                "Maximum distance to check for enemies.\nDefault: 40 yards\nLower = better performance, Higher = see more distant enemies")
        end
    end)
end

local function render_interrupts()
    M.elements.interrupts_tree:render("Interrupt Settings", function()
        core.menu.header():render("Choose ONE interrupt mode:", color.yellow())

        -- Core Kicks Module Option
        M.elements.prot_use_core_kicks:render("Use Core Kicks Module",
            "Use the universal core.kicks module for automatic interrupts.\nDisables custom Protection Paladin interrupt logic.\nCore kicks handles ALL specs automatically.\nRECOMMENDED for most users.")

        local using_core_kicks = M.elements.prot_use_core_kicks:get_state()

        if using_core_kicks then
            core.menu.header():render("Core Kicks Module is ACTIVE", color.green())
            core.menu.header():render("Custom interrupt logic is DISABLED", color.gray())
            core.menu.header():render("The core.kicks module will handle all interrupts automatically.", color.white())
        else
            -- Custom Interrupts
            core.menu.header():render("--- Custom Protection Paladin Interrupts ---", color.yellow())
            M.elements.prot_auto_interrupts:render("Enable Custom Interrupts",
                "Automatically interrupts enemy casts using Paladin-specific abilities.\nPriority: Rebuke > Hammer of Justice > Avenger's Shield > Blinding Light.\nDisable this if you want full manual control.")

            if M.elements.prot_auto_interrupts:get_state() then
                core.menu.header():render("--- Interrupt Abilities ---", color.orange())

                M.elements.prot_rebuke_enable:render("Use Rebuke",
                    "Primary interrupt. 15 second cooldown.\nMelee range, instant cast.\nHighest priority interrupt.")

                M.elements.prot_hoj_enable:render("Use Hammer of Justice",
                    "6 second stun that interrupts casts.\n1 minute cooldown.\n10 yard range.\nUse when Rebuke is on cooldown.")

                M.elements.prot_avengers_shield_interrupt_enable:render("Use Avenger's Shield",
                    "Ranged interrupt/silence (30 yards).\n15 second cooldown.\nGreat for pulling or ranged interrupts.")

                M.elements.prot_blinding_light_enable:render("Use Blinding Light",
                    "AoE disorient that interrupts all nearby enemies.\n90 second cooldown, 10 yard radius.\nUse as last resort for emergency AoE interrupts.")

                core.menu.header():render("--- Interrupt Timing (Humanizer) ---", color.cyan())
                M.elements.prot_interrupt_delay_percent:render("Cast % Before Interrupt",
                    "HUMANIZER - Wait until enemy cast reaches this % completion before interrupting.\n0% = Interrupt immediately (robotic)\n20% = Wait until 80% of cast is done (default, balanced)\n50% = Wait until halfway through cast (risky)\n95% = Last possible moment (very risky, maximum human-like delay)\nLower values = faster interrupts, higher values = more human-like timing.\nHelps avoid interrupting before other group members.")
            end
        end
    end)
end

local function render_keybinds()
    M.elements.keybind_tree:render("Action Keybinds", function()
        M.elements.prot_enable_keybind:render("Enable Rotation",
            "Master keybind to toggle entire rotation on/off.\nUseful for manual control phases or special mechanics.", true)

        M.elements.prot_use_offensive_cds_keybind:render("Use Offensive CDs",
            "Toggle offensive cooldowns on/off during combat.\nUseful for burn phases or saving CDs.", true)

        M.elements.prot_use_defensives_keybind:render("Use Defensives",
            "Toggle automatic defensive usage on/off.\nUseful when you want full manual control.", true)

        M.elements.prot_ooc_blessed_hammer_keybind:render("Out-of-Combat Blessed Hammer",
            "Toggle Blessed Hammer spam while out of combat.\nBuilds Holy Power before pulls for instant mitigation.\nQuick toggle for when you want to prep before a pull.", true)
    end)
end

local function render_settings()
    M.elements.settings_tree:render("Settings", function()
        M.elements.prot_save_settings:render("Save Settings", "Save current settings to local profile.\nSettings are stored per character.")
        if M.elements.prot_save_settings:is_clicked() then
            pcall(function() settings_manager:save_local(M.elements) end)
            core.log("Protection Paladin settings saved!")
        end

        M.elements.prot_load_settings:render("Load Settings", "Load previously saved settings.\nRestores all options to saved values.")
        if M.elements.prot_load_settings:is_clicked() then
            pcall(function() settings_manager:load_local(M.elements) end)
            core.log("Protection Paladin settings loaded!")
        end

        M.elements.prot_reset_settings:render("Reset to Defaults", "Reset all settings to default values.\nCannot be undone - save first if unsure!")
        if M.elements.prot_reset_settings:is_clicked() then
            pcall(function() settings_manager:reset(M.elements) end)
            core.log("Protection Paladin settings reset to defaults!")
        end
    end)
end


-- ---------------------------------------------------------------------------
-- Public: menu render callback
-- ---------------------------------------------------------------------------
function M.render_menu()
    init()
    M.elements.main_tree:render("Protection Paladin - Data-Driven Rotation", function()
        -- Always render the master enable checkbox so users can turn it back on
        if M.elements.prot_enable_checkbox then
            M.elements.prot_enable_checkbox:render("Enable Rotation",
                "Master enable/disable for the rotation script.\nWhen OFF, no abilities will be cast automatically.\nCan also be controlled with keybind.")
        end

        -- Check if the master checkbox is enabled before rendering other elements
        local is_master_enabled = false
        if M.elements.prot_enable_checkbox then
            is_master_enabled = M.elements.prot_enable_checkbox:get_state()
        end

        -- Show status regardless of enable state for clarity
        if is_master_enabled then
            local is_keybind_enabled = M.elements.prot_enable_keybind:get_toggle_state()
            if is_keybind_enabled then
                core.menu.header():render("Rotation Status: ENABLED", color.green())
            else
                core.menu.header():render("Rotation Status: DISABLED via Keybind", color.red())
            end
        else
            core.menu.header():render("Rotation Status: DISABLED via Checkbox", color.red())
        end

        -- Only render the rest of the menu if master checkbox is enabled
        if is_master_enabled then
            core.menu.header():render("--- Data-Driven from M+15+ Logs ---", color.yellow())
            core.menu.header():render("Based on top Protection Paladin performance", color.white())

            render_offensive()
            render_legion_remix()
            render_defensive()
            -- render_blessings()  -- REMOVED: Duplicate of party support in defensives
            render_utility()
            render_interrupts()
            render_keybinds()
            render_settings()
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Public: Control‑panel callback (shows bound keybinds)
-- ---------------------------------------------------------------------------
function M.get_control_panel_elements()
    local out = {}
    local function maybe_add(name, elt, master_checkbox)
        if elt:get_key_code() ~= 0 then            -- only if user bound a key
            -- Only add if master checkbox is enabled (or no master checkbox specified)
            local should_add = not master_checkbox
            if master_checkbox then
                local success, state = pcall(function()
                    return master_checkbox:get_state()
                end)
                if success and state then
                    should_add = true
                end
            end

            if should_add then
                -- Append the bound key name to the display name
                local display_name = name .. " (" .. key_helper:get_key_name(elt:get_key_code()) .. ")"
                control_panel_helper:insert_toggle(out, { name = display_name, keybind = elt })
            end
        end
    end
    maybe_add("[Prot] Rotation",      M.elements.prot_enable_keybind, M.elements.prot_enable_checkbox)
    maybe_add("[Prot] OOC Blessed Hammer", M.elements.prot_ooc_blessed_hammer_keybind, M.elements.prot_ooc_blessed_hammer_enable)
    maybe_add("[Prot] Cooldowns",     M.elements.prot_use_offensive_cds_keybind, M.elements.prot_use_offensive_cds)
    maybe_add("[Prot] Defensives",    M.elements.prot_use_defensives_keybind, M.elements.prot_use_defensives)
    return out
end

-- ---------------------------------------------------------------------------
-- Expose module
-- ---------------------------------------------------------------------------
init() -- ensure we're ready even if user forgets to call render first
return M

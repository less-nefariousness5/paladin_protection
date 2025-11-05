-- Utility Spells Module
-- Auras, Taunt, Cleanse, Combat Rez, Remix Time

local izi = require("common/izi_sdk")
local buff_manager = require("common/modules/buff_manager")
local enums = require("common/enums")
local dungeons_helper = require("common/utility/dungeons_helper")
local unit_helper = require("common/utility/unit_helper")

local S = require("spells")
local C = require("constants")

-- Module-level cached spell objects for utility spells
local CRUSADER_AURA = izi.spell(32223)
local DEVOTION_AURA = izi.spell(465)
local HAND_OF_RECKONING = izi.spell(62124)
local CLEANSE_TOXINS = izi.spell(213644)
local REDEMPTION = izi.spell(7328)
local INTERCESSION = izi.spell(391054)

local M = {}

-- Remix Time constants
local REMIX_CASTING_MOVE_BUFF_IDS = {
    1242563,  -- Storm Surger
    12343774, -- Storm Surger
    1258589   -- Brewing storm
}
local MINIMUM_COOLDOWN_SEC = 30  -- Minimum cooldown time to consider remix time

-- Flag to indicate rez is pending (blocks HP spenders, allows HP generators)
M.is_rez_pending = false
M.is_mousing_over_dead = false  -- Actively mousing over dead party member
local rez_pending_time = 0
local REZ_PENDING_DURATION = 3000  -- Block HP spenders for 3 seconds after queuing rez

-- Helper: Check if in M+ dungeon
local function is_mythic_plus()
    return dungeons_helper:is_mythic_plus_dungeon()
end

-- Helper: Check if in raid (instance type is "raid")
local function is_in_raid()
    local instance_type = core.get_instance_type()
    return instance_type == "raid"
end

-- Helper: Get party members sorted by role priority using unit_helper
local function get_party_members_by_priority(player, range)
    if not player then return {} end

    range = range or 40  -- Default 40 yard range
    local members = {}

    -- Include self first (highest priority for cleanse)
    table.insert(members, {
        unit = player,
        priority = 0,  -- Self highest priority
        is_self = true
    })

    -- Use unit_helper to get allies (includes NPCs!)
    -- players_only = false, party_only = true, include_dead = false
    local party_members = unit_helper:get_ally_list_around(player:get_position(), range, false, true, false)
    if party_members then
        for _, member in ipairs(party_members) do
            if member and member:is_valid() and member ~= player then
                local priority = 999  -- Default low priority

                -- Use unit_helper role detection
                if unit_helper:is_healer(member) then
                    priority = 1  -- Healer second priority (after self)
                elseif unit_helper:is_damage_dealer(member) then
                    priority = 2  -- DPS third priority
                elseif unit_helper:is_tank(member) then
                    priority = 3  -- Tank lowest priority
                end

                table.insert(members, {
                    unit = member,
                    priority = priority,
                    is_self = false
                })
            end
        end
    end

    -- Sort by priority (lower number = higher priority)
    table.sort(members, function(a, b) return a.priority < b.priority end)

    return members
end

-- ============================================================================
-- AURA SWAPPING (Devotion ↔ Crusader)
-- ============================================================================

function M.auto_aura(player, menu)
    if not menu.elements.prot_auto_aura:get_state() then return false end

    local is_mounted = player:is_mounted()
    local should_use_crusader = is_mounted  -- Removed Divine Steed check

    -- Check current aura
    local has_devotion = buff_manager:get_buff_data(player, {C.UTILITY.AURA_DEVOTION})
    local has_crusader = buff_manager:get_buff_data(player, {C.UTILITY.AURA_CRUSADER})

    if should_use_crusader then
        -- Need Crusader Aura (only when mounted)
        if not (has_crusader and has_crusader.is_active) then
            if CRUSADER_AURA:cast_safe(player, "Crusader Aura", {skip_facing = true, skip_range = true}) then
                return true
            end
        end
    else
        -- Need Devotion Aura (default)
        if not (has_devotion and has_devotion.is_active) then
            if DEVOTION_AURA:cast_safe(player, "Devotion Aura", {skip_facing = true, skip_range = true}) then
                return true
            end
        end
    end

    return false
end

-- ============================================================================
-- HAND OF RECKONING (Taunt)
-- ============================================================================

function M.auto_taunt(player, menu)
    if not menu.elements.prot_auto_taunt:get_state() then return false end

    -- Check if in appropriate content
    local in_raid = is_in_raid()
    local use_in_raids = menu.elements.prot_taunt_raids:get_state()

    if in_raid and not use_in_raids then
        return false  -- Disabled in raids
    end

    -- Only taunt in dungeons/raids
    if not is_mythic_plus() and not in_raid then
        return false
    end

    -- Get all enemies in combat
    local enemies = izi.enemies(40)  -- 40 yard range
    if not enemies then return false end

    for _, enemy in ipairs(enemies) do
        if enemy:is_valid() and enemy:is_alive() and enemy:is_in_combat() then
            -- Check threat status using get_threat_situation
            local threat_data = enemy:get_threat_situation(player)

            -- If we're not tanking this target (status != 3 for secure aggro)
            if threat_data and not threat_data.is_tanking then
                -- Lost threat - taunt it back
                if HAND_OF_RECKONING:cast_safe(enemy, "Hand of Reckoning (Taunt)") then
                    return true
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- CLEANSE TOXINS (Poison/Disease)
-- ============================================================================

function M.auto_cleanse(player, menu)
    if not menu.elements.prot_auto_cleanse:get_state() then return false end

    -- Helper: Check if unit has poison or disease
    local function has_dispellable_debuff(unit)
        if not unit then return false end

        local debuffs = unit:get_debuffs()
        if not debuffs then return false end

        for _, debuff in ipairs(debuffs) do
            -- Check if debuff has a type field
            if debuff and debuff.type then
                -- Check for poison or disease using buff_type enums
                if debuff.type == enums.buff_type.POISON or debuff.type == enums.buff_type.DISEASE then
                    return true
                end
            end
        end

        return false
    end

    -- Get party members by priority (Self > Healer > DPS)
    local party_members = get_party_members_by_priority(player, 40)

    for _, member_data in ipairs(party_members) do
        local member = member_data.unit

        -- In M+ only: cleanse healer and DPS
        -- In raids: cleanse self only (unless configured otherwise)
        local should_cleanse = false

        if member_data.priority == 0 then
            -- Always cleanse self
            should_cleanse = true
        elseif is_mythic_plus() then
            -- In M+, cleanse healer (priority 1) and DPS (priority 2)
            should_cleanse = (member_data.priority <= 2)
        end

        if should_cleanse and has_dispellable_debuff(member) then
            -- For party member spells, check if castable then cast directly (supports NPCs)
            if CLEANSE_TOXINS:is_castable_to_unit(member) then
                if CLEANSE_TOXINS:cast_safe(member, "Cleanse Toxins") then
                    return true
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- RESURRECTION (Redemption / Intercession)
-- ============================================================================

-- Visual notification helper
local plugin_helper = require("common/utility/plugin_helper")
local color = require("common/color")

local function draw_rez_notification(message, color_obj, menu)
    -- Check if notifications are enabled
    if menu and menu.elements.prot_show_rez_notifications and
       not menu.elements.prot_show_rez_notifications:get_state() then
        return  -- Notifications disabled by user
    end

    -- Draw centered text at top of screen
    -- y_offset: negative moves up, positive moves down (from center)
    plugin_helper:draw_text_character_center(
        message,           -- text
        color_obj,         -- color
        -200,              -- y_offset (200 pixels above center)
        false,             -- is_static
        "rez_notification" -- unique_id
    )
end

function M.auto_rez_mouseover(player, menu)
    if not menu.elements.prot_auto_rez:get_state() then return false end

    -- Check if using Core Rez module instead
    if menu.elements.prot_use_core_rez and menu.elements.prot_use_core_rez:get_state() then
        return false  -- Core Rez module handles this
    end

    local in_combat = player:is_in_combat()
    local current_time = core.game_time()

    -- Update rez pending flag (clear after duration or if not casting)
    if M.is_rez_pending then
        -- Clear flag if duration expired or player finished casting
        if (current_time - rez_pending_time > REZ_PENDING_DURATION) or
           (not player:is_casting() and not player:is_channeling() and
            current_time - rez_pending_time > 1000) then  -- Give 1 second grace period
            M.is_rez_pending = false
        else
            -- Show notification that HP spenders are blocked
            draw_rez_notification("Generating HP...", color.purple(), menu)
        end
    end

    -- Check for dead party members to show notification
    local unit_helper = require("common/utility/unit_helper")
    local party_members = unit_helper:get_ally_list_around(player:get_position(), 40, false, true, false)
    local has_dead_party_member = false

    if party_members then
        for _, member in ipairs(party_members) do
            if member:is_dead() and not member:is_ghost() and member:get_name() ~= player:get_name() then
                has_dead_party_member = true
                break
            end
        end
    end

    -- Show "Dead Party Member" notification if anyone is dead
    if has_dead_party_member and in_combat then
        draw_rez_notification("Dead Party Member", color.red(), menu)
    end

    -- Don't attempt rez if already casting or channeling
    if player:is_casting() or player:is_channeling() then
        -- Check if we're casting a rez spell
        local casting_spell_id = player:get_active_spell_id()
        if casting_spell_id == INTERCESSION:id() or casting_spell_id == REDEMPTION:id() then
            draw_rez_notification("Rezzing...", color.green(), menu)
        end
        return false
    end

    -- Get mouseover target using correct API
    local mouseover = core.object_manager.get_mouse_over_object()

    -- Reset mouseover flag if no valid mouseover
    if not mouseover or not mouseover:is_valid() then
        M.is_mousing_over_dead = false
        return false
    end

    -- Check if mouseover is a dead party/raid member
    if mouseover:is_dead() and not mouseover:is_ghost() then
        -- Check if it's a party member using is_party_member() API
        if mouseover:is_party_member() then
            local target_name = mouseover:get_name()

            -- Set flag to indicate we're actively mousing over a dead party member
            M.is_mousing_over_dead = true

            -- Get current time for tracking
            local current_time = core.game_time()

            -- Choose spell based on combat status
            local rez_spell, spell_name

            if in_combat then
                -- In combat: Use Intercession (combat rez)
                rez_spell = INTERCESSION
                spell_name = "Intercession (Combat Rez)"

                -- Intercession requires 3 Holy Power - check resource availability
                local resource_tracker = require("resource_tracker")
                local holy_power = resource_tracker.GetCurrentHolyPower(player)
                if holy_power < 3 then
                    draw_rez_notification(string.format("Need HP (%d/3)", holy_power), color.orange(), menu)
                    -- Keep mouseover flag active to allow HP generation
                    return false  -- Not enough Holy Power for Intercession
                end
            else
                -- Out of combat: Use Redemption (normal rez)
                rez_spell = REDEMPTION
                spell_name = "Redemption"
            end

            -- Check if spell has actual cooldown (not just GCD)
            -- For resurrection spells, we need to check the actual cooldown, not GCD
            local cd_remaining = rez_spell:cooldown_remains()
            local is_learned = core.spell_book.is_spell_learned(rez_spell:id())

            if not is_learned then
                draw_rez_notification("Rez Spell Not Learned", color.red(), menu)
                return false
            end

            -- GCD is typically 1.5 seconds or less, actual Intercession CD is much longer
            -- If CD > 2 seconds, it's the real cooldown, not GCD
            if cd_remaining and cd_remaining > 2.0 then
                draw_rez_notification(string.format("Rez On Cooldown (%.0fs)", cd_remaining), color.red(), menu)
                return false
            end

            -- Spell is ready (either off cooldown or just on GCD which is fine for queueing)

            -- Show "Rez Available" when mousing over dead party member with resources
            draw_rez_notification("Rez Available - Queueing...", color.cyan(), menu)

            -- Cast the spell directly, bypassing normal validation
            -- (Dead units may fail spell_helper checks, so use cast_safe directly)
            if rez_spell:cast_safe(mouseover, spell_name) then
                -- Set flag to block rotation for 3 seconds
                M.is_rez_pending = true
                rez_pending_time = current_time

                return true
            end
        else
            M.is_mousing_over_dead = false
        end
    else
        M.is_mousing_over_dead = false
    end

    return false
end

-- ============================================================================
-- VISUAL HELPERS (Lines to Dead Party Members and Healer)
-- ============================================================================

function M.draw_visual_helpers(player, menu)
    if not player then return end

    local unit_helper = require("common/utility/unit_helper")
    local party_members = unit_helper:get_ally_list_around(player:get_position(), 40, false, true, false)

    if not party_members then return end

    local player_pos = player:get_position()

    for _, member in ipairs(party_members) do
        if member and member:is_valid() and member:get_name() ~= player:get_name() then
            local member_pos = member:get_position()

            -- Draw line to dead party members (RED)
            local draw_dead_enabled = false
            pcall(function()
                draw_dead_enabled = menu.elements.prot_draw_dead_lines:get_state()
            end)
            if draw_dead_enabled then
                if member:is_dead() and not member:is_ghost() then
                    core.graphics.line_3d(player_pos, member_pos, color.red())
                end
            end

            -- Draw line to healer (GREEN)
            local draw_healer_enabled = false
            pcall(function()
                draw_healer_enabled = menu.elements.prot_draw_healer_line:get_state()
            end)
            if draw_healer_enabled then
                if unit_helper:is_healer(member) then
                    core.graphics.line_3d(player_pos, member_pos, color.green())
                end
            end
        end
    end
end

-- ============================================================================
-- REMIX TIME
-- ============================================================================

---Automatically refresh cooldowns when they're on CD using Remix Time
---@param player game_object
---@return boolean success
local function remix_time(player)
    if not player:affecting_combat() then
        return false
    end

    -- Check if player has artifact trait that allows casting while moving
    local can_cast_while_moving = player:has_aura(REMIX_CASTING_MOVE_BUFF_IDS)
    
    -- Check if we should remix time (simplified - always true for paladins)
    local remix_time_valid = can_cast_while_moving or true
    
    if remix_time_valid then
        -- Check cooldowns are active
        local has_avenging_wrath = player:has_buff(S.AVENGING_WRATH:id())
        local has_bastion_of_light = player:has_buff(S.BASTION_OF_LIGHT:id())
        local has_ardent_defender = player:has_buff(S.ARDENT_DEFENDER:id())
        local has_twisted_crusade = player:has_buff(S.TWISTED_CRUSADE:id())
        
        -- Make sure no cooldowns are active
        local cooldowns_inactive = not has_avenging_wrath and not has_bastion_of_light 
            and not has_ardent_defender and not has_twisted_crusade
        
        -- If cooldowns are inactive we can check if we should remix time
        if cooldowns_inactive then
            -- Get the cooldown remaining time for each CD
            local avenging_wrath_cooldown_sec = S.AVENGING_WRATH:cooldown_remains()
            local bastion_of_light_cooldown_sec = S.BASTION_OF_LIGHT:cooldown_remains()
            local ardent_defender_cooldown_sec = S.ARDENT_DEFENDER:cooldown_remains()
            local twisted_crusade_cooldown_sec = S.TWISTED_CRUSADE:cooldown_remains()
            
            -- Get the highest cooldown remaining time
            local max_cooldown_sec = math.max(
                avenging_wrath_cooldown_sec,
                bastion_of_light_cooldown_sec,
                ardent_defender_cooldown_sec,
                twisted_crusade_cooldown_sec
            )
            
            -- Check if the highest cooldown remaining time is greater than or equal to the minimum cooldown time
            local should_remix_time = max_cooldown_sec >= MINIMUM_COOLDOWN_SEC
            
            -- If the highest cooldown remaining time is greater than or equal to the minimum cooldown time, cast Remix Time
            if should_remix_time then
                if S.REMIX_TIME:cast_safe(nil, "Remix Time (Refresh Cooldowns)") then
                    return true
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- MAIN EXECUTION
-- ============================================================================

function M.Run(player, menu)
    -- Remix Time - automatically refresh cooldowns when they're on CD
    if remix_time(player) then return true end

    -- Auto Aura (Devotion ↔ Crusader switching)
    if M.auto_aura(player, menu) then return true end

    -- Auto Resurrection (Redemption out of combat, Intercession in combat)
    if M.auto_rez_mouseover(player, menu) then return true end

    -- Auto Taunt (threat recovery)
    if M.auto_taunt(player, menu) then return true end

    -- Auto Cleanse
    if M.auto_cleanse(player, menu) then return true end

    return false
end

return M

-- ============================================================================
-- Target Priority & Weighted Targeting System
-- ============================================================================
-- Analyzes combat packs to determine if offensive cooldowns should be used
-- Prevents wasting CDs on low-value trash mobs
--
-- Design Philosophy:
-- - Analyze the PACK, not individual targets
-- - Gate CD usage based on pack composition
-- - Use CDs on current target if pack meets threshold
-- - Cache analysis for performance (500ms refresh)

local core = _G.core
local enums = require("common/enums")
local izi = require("common/izi_sdk")

---@class prot_target_priority_module
---@field should_use_cds fun(player: game_object, menu: table): boolean
local M = {}

-- ============================================================================
-- CACHE SYSTEM
-- ============================================================================

M.cached_pack_data = nil
M.cache_timestamp = 0
M.CACHE_DURATION = 0.5  -- Refresh every 500ms

-- ============================================================================
-- PACK ANALYSIS
-- ============================================================================

-- Default pack data structure for empty results
local function get_default_pack_data()
    return {
        total_enemies = 0,
        boss_count = 0,
        rare_elite_count = 0,
        elite_count = 0,
        rare_count = 0,
        normal_count = 0,
        trivial_count = 0,

        highest_classification = -1,
        total_max_health = 0,
        total_current_health = 0,
        average_hp_per_mob = 0,
        pack_hp_percent = 100,
        average_ttd = 0,
        highest_ttd = 0,
        lowest_ttd = 999,

        has_skull_marker = false,
        has_star_marker = false,
        has_any_marker = false,
        player_target_in_pack = false,

        pack_weight = 0
    }
end

-- Analyze all enemies in combat range and return pack composition
function M.analyze_combat_pack(player, range)
    if not player then
        return nil
    end

    range = range or 40

    -- Use IZI SDK for cleaner enemy gathering with built-in validation
    local enemies = izi.enemies_if(range, function(u)
        return u:is_valid_enemy() and u:is_alive()
    end)

    if not enemies or #enemies == 0 then
        return get_default_pack_data()
    end

    -- Initialize pack data
    local pack_data = get_default_pack_data()
    pack_data.total_enemies = #enemies

    local player_target = izi.target()
    local total_ttd = 0
    local ttd_count = 0

    -- Analyze each enemy using IZI SDK methods
    for _, enemy in ipairs(enemies) do
        -- Classification analysis (using IZI SDK extended methods)
        local classification = enemy:get_classification()
        local is_boss = enemy:is_boss()

        if is_boss or classification == 3 then  -- World Boss
            pack_data.boss_count = pack_data.boss_count + 1
            classification = 3  -- Ensure boss classification
        elseif classification == 2 then  -- Rare Elite
            pack_data.rare_elite_count = pack_data.rare_elite_count + 1
        elseif classification == 1 then  -- Elite
            pack_data.elite_count = pack_data.elite_count + 1
        elseif classification == 4 then  -- Rare
            pack_data.rare_count = pack_data.rare_count + 1
        elseif classification == 5 then  -- Trivial
            pack_data.trivial_count = pack_data.trivial_count + 1
        else  -- Normal (0) or Unknown (-1)
            pack_data.normal_count = pack_data.normal_count + 1
            if classification == -1 then
                classification = 0  -- Treat unknown as normal
            end
        end

        -- Track highest classification in pack
        if classification > pack_data.highest_classification then
            pack_data.highest_classification = classification
        end

        -- Health analysis using IZI SDK's percentage methods
        local max_health = enemy:max_health()
        local hp_pct = enemy:get_health_percentage()

        if max_health and max_health > 0 then
            pack_data.total_max_health = pack_data.total_max_health + max_health
            
            -- Use percentage for more reliable current health calculation
            if hp_pct and hp_pct > 0 then
                pack_data.total_current_health = pack_data.total_current_health + (max_health * hp_pct / 100)
            else
                -- If can't get health percentage, assume full HP
                pack_data.total_current_health = pack_data.total_current_health + max_health
            end
        end

        -- Time-to-die analysis using IZI SDK's built-in TTD
        local ttd = enemy:get_time_to_death()
        if ttd and ttd > 0 and ttd < 999 then
            total_ttd = total_ttd + ttd
            ttd_count = ttd_count + 1

            if ttd > pack_data.highest_ttd then
                pack_data.highest_ttd = ttd
            end
            if ttd < pack_data.lowest_ttd then
                pack_data.lowest_ttd = ttd
            end
        end

        -- Marker analysis (unchanged - already efficient)
        local marker = enemy:get_target_marker_index()
        if marker then
            if marker == enums.mark_index.SKULL then
                pack_data.has_skull_marker = true
                pack_data.has_any_marker = true
            elseif marker == enums.mark_index.STAR then
                pack_data.has_star_marker = true
                pack_data.has_any_marker = true
            elseif marker > 0 then
                pack_data.has_any_marker = true
            end
        end

        -- Check if player's target is in this pack using IZI SDK target
        if player_target and enemy == player_target then
            pack_data.player_target_in_pack = true
        end
    end

    -- Calculate average TTD
    if ttd_count > 0 then
        pack_data.average_ttd = total_ttd / ttd_count
    end

    -- If no valid TTD data, use a default value
    if pack_data.average_ttd == 0 and pack_data.total_enemies > 0 then
        pack_data.average_ttd = 30  -- Default assumption for unknown TTD
    end

    -- Calculate relative health metrics
    if pack_data.total_enemies > 0 then
        -- Average HP per mob (for scaling detection)
        if pack_data.total_max_health > 0 then
            pack_data.average_hp_per_mob = pack_data.total_max_health / pack_data.total_enemies
        end

        -- Pack health percentage (how damaged the pack is)
        if pack_data.total_max_health > 0 and pack_data.total_current_health > 0 then
            pack_data.pack_hp_percent = (pack_data.total_current_health / pack_data.total_max_health) * 100
        end
    end

    return pack_data
end

-- ============================================================================
-- WEIGHT CALCULATION
-- ============================================================================

function M.calculate_pack_weight(pack_data, player, menu)
    if not pack_data or pack_data.total_enemies == 0 then
        return 0
    end

    local weight = 0

    -- ========================================================================
    -- 1. CLASSIFICATION SCORING (Base: 40-100 points)
    -- ========================================================================
    -- Use highest classification in pack as base score

    if pack_data.boss_count > 0 then
        weight = weight + 100  -- World Boss / Boss
    elseif pack_data.rare_elite_count > 0 then
        weight = weight + 85   -- Rare Elite
    elseif pack_data.elite_count > 0 then
        weight = weight + 70   -- Elite
    elseif pack_data.rare_count > 0 then
        weight = weight + 60   -- Rare
    elseif pack_data.normal_count > 0 then
        weight = weight + 40   -- Normal
    else
        weight = weight + 20   -- Trivial
    end

    -- ========================================================================
    -- 2. PACK SIZE MODIFIER (Enhanced with per-mob scaling)
    -- ========================================================================
    -- AoE value increases with enemy count
    -- Base bonus for pack size + per-mob additive scaling

    if pack_data.total_enemies >= 5 then
        weight = weight + 30  -- Large pack base bonus
    elseif pack_data.total_enemies >= 3 then
        weight = weight + 20  -- Medium pack base bonus
    elseif pack_data.total_enemies >= 2 then
        weight = weight + 10  -- Small pack base bonus
    end

    -- Per-mob additive weight (makes multiple mobs worth more)
    -- Formula: (total_enemies - 1) * 12 points per additional mob
    -- Examples:
    --   1 mob = 0 bonus
    --   2 mobs = 12 bonus
    --   3 mobs = 24 bonus
    --   5 mobs = 48 bonus
    if pack_data.total_enemies > 1 then
        local per_mob_bonus = (pack_data.total_enemies - 1) * 12
        weight = weight + per_mob_bonus
    end

    -- ========================================================================
    -- 3. PLAYER INTENT (0-60 points)
    -- ========================================================================
    -- Respect player markers and target selection

    if pack_data.has_skull_marker then
        weight = weight + 50  -- Skull = priority kill target
    end

    if pack_data.has_star_marker then
        weight = weight + 40  -- Star = secondary priority
    end

    if pack_data.player_target_in_pack then
        weight = weight + 30  -- Player is actively targeting something in pack
    end

    if pack_data.has_any_marker then
        weight = weight + 10  -- Any marker shows intentional pull
    end

    -- ========================================================================
    -- 4. TIME-TO-DIE MODIFIER (-70 to +40 points)
    -- ========================================================================
    -- Penalize packs that will die soon, reward long fights
    -- Enhanced penalties for single targets with low TTD

    local avg_ttd = pack_data.average_ttd
    local is_single_target = pack_data.total_enemies == 1

    if avg_ttd < 5 then
        if is_single_target then
            weight = weight - 70  -- Single target dying very soon, massive waste
        else
            weight = weight - 50  -- Pack dying very soon, huge waste
        end
    elseif avg_ttd < 10 then
        if is_single_target then
            weight = weight - 50  -- Single target dying soon, huge waste
        else
            weight = weight - 30  -- Pack dying soon, don't waste CDs
        end
    elseif avg_ttd < 15 then
        if is_single_target then
            weight = weight - 30  -- Single target dying fairly soon
        else
            weight = weight - 10  -- Pack dying fairly soon
        end
    elseif avg_ttd < 20 then
        if is_single_target then
            weight = weight - 10  -- Single target medium TTD, slight penalty
        end
        -- No penalty for packs with 15-20s TTD
    elseif avg_ttd > 60 then
        weight = weight + 40  -- Boss-length fight, definitely use CDs
    elseif avg_ttd > 30 then
        weight = weight + 30  -- Long fight, worth CDs
    elseif avg_ttd > 20 then
        weight = weight + 20  -- Medium-length fight
    end

    -- ========================================================================
    -- 5. RELATIVE HEALTH CONSIDERATION (-40 to +30 points)
    -- ========================================================================
    -- Dynamic scaling based on relative health metrics (no static thresholds)

    -- A) Pack Current Health Percentage
    -- Heavily penalize packs that are already heavily damaged
    local hp_percent = pack_data.pack_hp_percent

    if hp_percent < 20 then
        weight = weight - 40  -- Pack almost dead, huge waste
    elseif hp_percent < 40 then
        weight = weight - 25  -- Pack heavily damaged
    elseif hp_percent < 60 then
        weight = weight - 10  -- Pack moderately damaged
    elseif hp_percent >= 90 then
        weight = weight + 10  -- Fresh pack, full HP
    end

    -- B) Average HP Per Mob (Relative scaling indicator)
    -- Use player's max HP as a baseline reference (scales with content)
    local player_max_hp = player:max_health()

    if player_max_hp and player_max_hp > 0 and pack_data.average_hp_per_mob > 0 then
        local hp_ratio = pack_data.average_hp_per_mob / player_max_hp

        -- High HP ratio = tanky mobs worth using CDs on
        if hp_ratio >= 10 then
            weight = weight + 30  -- Mobs have 10x player HP (boss/elite tier)
        elseif hp_ratio >= 5 then
            weight = weight + 20  -- Mobs have 5x player HP (substantial)
        elseif hp_ratio >= 3 then
            weight = weight + 10  -- Mobs have 3x player HP (decent)
        elseif hp_ratio < 1.5 then
            weight = weight - 15  -- Mobs weaker than 1.5x player HP (trivial)
        end
    end

    -- ========================================================================
    -- 6. SINGLE NORMAL MOB PENALTY (-25 points)
    -- ========================================================================
    -- Strongly discourage CD usage on single common trash mobs
    -- This is a hard gate to prevent wasteful CD usage

    if pack_data.total_enemies == 1 and pack_data.normal_count == 1 then
        weight = weight - 25  -- Single normal mob, heavy penalty
    end

    return weight
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================

-- Get cached pack data (refreshes every 500ms)
function M.get_pack_data(player, force_refresh)
    local now = izi.now()

    if force_refresh or not M.cached_pack_data or (now - M.cache_timestamp) > M.CACHE_DURATION then
        M.cached_pack_data = M.analyze_combat_pack(player, 40)
        M.cache_timestamp = now
    end

    return M.cached_pack_data
end

-- Main function: Should we use offensive cooldowns right now?
function M.should_use_cds(player, menu)
    if not player or not menu then
        return true  -- Fail-safe: allow CDs if something is wrong
    end

    -- Check if weighted targeting is enabled
    if not menu.elements.prot_cd_use_weighted_targeting:get_state() then
        return true  -- System disabled, allow all CDs
    end

    -- Get pack data (cached)
    local pack_data = M.get_pack_data(player, false)

    if not pack_data or pack_data.total_enemies == 0 then
        return false  -- No enemies, don't use CDs
    end

    -- Boss override: Always allow CDs on bosses
    if menu.elements.prot_cd_always_use_on_bosses:get_state() then
        if pack_data.boss_count > 0 then
            return true  -- Boss detected, always use CDs
        end
    end

    -- Calculate pack weight
    local pack_weight = M.calculate_pack_weight(pack_data, player, menu)
    local threshold = menu.elements.prot_cd_weight_threshold:get()

    -- Check minimum TTD requirement using SDK's global TTD (more reliable than averaging)
    local min_ttd = menu.elements.prot_cd_min_ttd:get()
    local global_ttd = izi.get_time_to_die_global()
    if min_ttd > 0 and global_ttd > 0 and global_ttd < min_ttd then
        return false  -- Global TTD indicates pack dying too soon
    end

    -- Final decision: Weight vs Threshold
    return pack_weight >= threshold
end

-- Debug: Get readable pack info string
function M.get_pack_info_string(player)
    local pack_data = M.get_pack_data(player, false)

    if not pack_data or pack_data.total_enemies == 0 then
        return "No enemies in range"
    end

    local classification_str = "Normal"
    if pack_data.boss_count > 0 then
        classification_str = string.format("%d Boss(es)", pack_data.boss_count)
    elseif pack_data.rare_elite_count > 0 then
        classification_str = string.format("%d Rare Elite(s)", pack_data.rare_elite_count)
    elseif pack_data.elite_count > 0 then
        classification_str = string.format("%d Elite(s)", pack_data.elite_count)
    elseif pack_data.rare_count > 0 then
        classification_str = string.format("%d Rare(s)", pack_data.rare_count)
    end

    return string.format(
        "Pack: %d enemies | %s | TTD: %.1fs | Weight: %d",
        pack_data.total_enemies,
        classification_str,
        pack_data.average_ttd,
        pack_data.pack_weight or 0
    )
end

return M

-- Constants and Configuration
-- Data-driven thresholds from combat log analysis
-- Enhanced with IZI SDK integration (hardcoded fallbacks to avoid circular dependency)

local izi = require("common/izi_sdk")

local M = {}

-- ============================================================================
-- IZI SDK INTEGRATION
-- ============================================================================
-- Spell objects are centralized in spells.lua to avoid duplication
-- Use hardcoded fallback values here to prevent circular dependencies

-- ============================================================================
-- DYNAMIC CONSTANTS (IZI SDK POWERED)
-- ============================================================================
-- Real-time values that adapt to game changes using hardcoded fallback values

M.DYNAMIC = {
    -- Spell ranges (hardcoded fallback values to avoid circular dependency)
    RANGES = {
        SOTR = function() return 8 end,
        JUDGMENT = function() return 30 end,
        AVENGERS_SHIELD = function() return 30 end,
        HAMMER_OF_WRATH = function() return 30 end,
        EYE_OF_TYR = function() return 8 end,
        CONSECRATION = function() return 8 end,
    },
    
    -- Spell cooldowns (hardcoded fallback values)
    COOLDOWNS = {
        AVENGING_WRATH = function() return 90 end,
        ARDENT_DEFENDER = function() return 120 end,
        GUARDIAN_KINGS = function() return 300 end,
        DIVINE_SHIELD = function() return 300 end,
        JUDGMENT = function() return 6 end,
        DIVINE_TOLL = function() return 60 end,
        EYE_OF_TYR = function() return 45 end,
    },
    
    -- Resource costs (static values - power_cost not available in IZI SDK)
    COSTS = {
        SOTR = 3,                    -- Shield of the Righteous cost
        WORD_OF_GLORY = 3,           -- Word of Glory cost
        DIVINE_TOLL = 1,             -- Divine Toll cost
    },
    
    -- Spell charges (hardcoded fallback values)
    CHARGES = {
        JUDGMENT = function() return 2 end,
        DIVINE_TOLL = function() return 2 end,
    },
}

-- ============================================================================
-- ENHANCED UTILITY FUNCTIONS (IZI SDK POWERED)
-- ============================================================================
-- ⚠️ CRITICAL PERFORMANCE WARNING: These functions create spell objects on EVERY call!
-- ❌ DO NOT USE these functions in hot paths (rotation, defensives, etc.)
-- ✅ RECOMMENDED: Use cached spell objects from spells.lua (e.g., S.JUDGMENT) instead.
--
-- These functions are DEPRECATED and kept only for:
-- - Backward compatibility with existing code
-- - One-time initialization checks
-- - Debug/diagnostic purposes
--
-- MIGRATION GUIDE:
--   BAD:  if C.UTILITIES.is_spell_ready(275779) then
--   GOOD: if S.JUDGMENT:cooldown_up() then

M.UTILITIES = {
    ---@deprecated Use cached spell objects from spells.lua instead
    -- ⚠️ PERFORMANCE WARNING: Creates new spell object on EVERY call
    get_spell_range = function(spell_id)
        local spell = izi.spell(spell_id)
        return spell.maximum_range or 0
    end,

    ---@deprecated Use cached spell objects from spells.lua instead
    -- ⚠️ PERFORMANCE WARNING: Creates new spell object on EVERY call
    is_spell_ready = function(spell_id)
        local spell = izi.spell(spell_id)
        return spell:cooldown_remains() <= 0
    end,

    ---@deprecated Use cached spell objects from spells.lua instead
    -- ⚠️ PERFORMANCE WARNING: Creates new spell object on EVERY call
    get_spell_cooldown = function(spell_id)
        local spell = izi.spell(spell_id)
        return spell:cooldown()
    end,

    ---@deprecated Use cached spell objects from spells.lua instead
    -- ⚠️ PERFORMANCE WARNING: Creates new spell object on EVERY call
    get_max_charges = function(spell_id)
        local spell = izi.spell(spell_id)
        return spell:max_charges()
    end,

    ---@deprecated Use cached spell objects from spells.lua instead
    -- ⚠️ PERFORMANCE WARNING: Creates new spell object on EVERY call
    has_charges = function(spell_id)
        local spell = izi.spell(spell_id)
        local max_charges = spell:max_charges()
        return max_charges and max_charges > 1
    end,

    ---@deprecated Use cached spell objects from spells.lua instead
    -- ⚠️ PERFORMANCE WARNING: Creates new spell object on EVERY call
    get_charges_info = function(spell_id)
        local spell = izi.spell(spell_id)
        return spell:charges_info()  -- Returns (cur, max, startMS, durationMS, modRate)
    end,
}

-- ============================================================================
-- DEFENSIVE THRESHOLDS (from 400 logs)
-- ============================================================================
-- Format: {{ median_hp, emergency_hp, avg_hp }}
-- median_hp: Typical usage threshold (50th percentile)
-- emergency_hp: Emergency threshold (25th percentile)
-- avg_hp: Average usage threshold

M.DEFENSIVE_THRESHOLDS = {
    ARDENT_DEFENDER = { median = 85.6, emergency = 59.9, avg = 75.4 },
    WORD_OF_GLORY_SELF = { median = 51.0, emergency = 40.0, avg = 51.0 },  -- User override from log data
    DIVINE_SHIELD_SELF = { median = 87.7, emergency = 65.4, avg = 77.3 },
    GUARDIAN_OF_ANCIENT_KINGS = { median = 82.1, emergency = 58.4, avg = 73.3 },
    LAY_ON_HANDS_SELF = { median = 35.0, emergency = 25.0, avg = 35.0 },  -- User override from log data
    BLESSING_OF_SPELLWARDING_SELF = { median = 87.7, emergency = 66.8, avg = 80.1 },
}

-- ============================================================================
-- ROTATION PRIORITIES
-- ============================================================================
-- Priority order for DPS rotation (higher = cast first)

M.DPS_PRIORITY = {
    JUDGMENT = 100,
    EMPYREAN_HAMMER = 95,
    BLESSED_HAMMER = 90,
    SHIELD_OF_THE_RIGHTEOUS = 85,
    AVENGERS_SHIELD = 80,
    CONSECRATION = 75,
    HAMMER_OF_WRATH = 70,
    EYE_OF_TYR = 65,
    SACRED_WEAPON = 60,
    DIVINE_TOLL = 55,
    AVENGING_WRATH = 50,
    HOLY_BULWARK = 45,
    MOMENT_OF_GLORY = 40,
}

-- ============================================================================
-- RESOURCE MANAGEMENT
-- ============================================================================

M.HOLY_POWER = {
    SOTR_COST = 3,              -- Shield of the Righteous cost
    DUMP_THRESHOLD = 4,         -- Dump at this HP to avoid capping
    -- REMOVED: MIN_RESERVE = 1 (no point in reserving HP)
}

M.PREDICTION_WINDOW = 1.5       -- Seconds to predict resource generation

-- ============================================================================
-- JUDGMENT CHARGE MANAGEMENT (SimC APL Logic)
-- ============================================================================
-- Prevents charge overcapping by casting when:
-- 1. At max charges - cast immediately
-- 2. Full recharge time <= GCD max - cast to prevent waste
-- Now uses dynamic IZI SDK values

M.JUDGMENT = {
    MAX_CHARGES = function() return M.DYNAMIC.CHARGES.JUDGMENT() end,     -- Dynamic max charges
    CHARGE_OVERCAP_THRESHOLD = function() return M.DYNAMIC.CHARGES.JUDGMENT() end,  -- Cast immediately at max charges
    -- Note: GCD max is typically 1.5s, recharge check handled in rotation
}

-- ============================================================================
-- LEGACY JUDGMENT CONSTANTS (Static fallback values)
-- ============================================================================
-- Preserved for backward compatibility
-- Use M.JUDGMENT.MAX_CHARGES() for dynamic values

M.JUDGMENT_STATIC = {
    MAX_CHARGES = 2,            -- Maximum Judgment charges (with talents)
    CHARGE_OVERCAP_THRESHOLD = 2,   -- Cast immediately at this many charges
}

-- ============================================================================
-- BUFF IDs
-- ============================================================================
-- Important buffs to track for rotation decisions

M.BUFFS = {
    -- ========== Core Buffs ==========
    CONSECRATION = 188370,                  -- Consecration ground effect (primary tracking)
    CONSECRATION_SPELL = 26573,             -- Consecration spell buff (alternate ID)
    SHIELD_OF_THE_RIGHTEOUS = 132403,      -- Active mitigation buff
    AVENGING_WRATH = 31884,                -- Major offensive CD

    -- ========== Defensive Buffs ==========
    ARDENT_DEFENDER = 31850,               -- Major defensive CD
    GUARDIAN_OF_ANCIENT_KINGS = 86659,     -- Major defensive CD
    DIVINE_SHIELD = 642,                   -- Immunity

    -- ========== Proc Buffs (Resource/Priority) ==========
    SHINING_LIGHT_FREE = 327510,           -- Free Word of Glory (stacks to 2)
    SHINING_LIGHT_STACK = 182104,          -- Shining Light stack tracker (3 stacks = 1 free WoG)
    DIVINE_GUIDANCE = 460822,              -- Lightsmith buff (stacks to 5)
    DIVINE_PURPOSE = 223819,               -- Free Holy Power spender proc (15% chance) - CORRECTED ID
    RELENTLESS_INQUISITOR = 383389,        -- Judgment buff (stacks)
    GRAND_CRUSADER = 85416,                -- Avenger's Shield reset proc
    BLESSED_ASSURANCE = 433019,            -- HP generator priority boost (CONFIRMED IN-GAME)
    BASTION_OF_LIGHT = 378974,             -- Next 5 Judgments generate +2 HP (CONFIRMED IN-GAME)

    -- ========== Templar Hero Talent Buffs ==========
    -- Hammer of Light System (Transformation spell like Holy Armaments):
    -- 1. Light's Deliverance (433674) stacks to 60
    -- 2. At 60 stacks, Hammer of Light Ready (427441) activates
    -- 3. Eye of Tyr (387174) transforms into Hammer of Light (427453)
    -- 4. Cast is FREE when ready buff is active
    BLESSING_OF_DAWN = 385127,             -- Templar: Dawn phase buff (CONFIRMED IN-GAME)
    BLESSING_OF_DUSK = 385126,             -- Templar: Dusk phase buff (CONFIRMED IN-GAME)
    SHAKE_THE_HEAVENS = 431536,            -- Templar: Empowered ability buff after Judgment (CONFIRMED IN-GAME)
    HAMMER_OF_LIGHT_READY = 427441,        -- Templar: Hammer of Light ready at 60 Light's Deliverance stacks (CONFIRMED IN-GAME)
    HAMMER_OF_LIGHT_ACTIVE = 1217116,      -- Templar: Short buff after casting Hammer of Light (CONFIRMED IN-GAME)
    LIGHTS_DELIVERANCE = 433674,           -- Templar: Light's Deliverance stacks (max 60) (CONFIRMED IN-GAME)
    UNDISPUTED_RULING = 432629,            -- Templar: Undisputed Ruling buff (CONFIRMED IN-GAME)
    SACROSANCT_CRUSADE = 461867,           -- Templar: Sacrosanct Crusade buff (CONFIRMED IN-GAME)

    -- ========== Lightsmith Hero Talent Buffs ==========
    SACRED_WEAPON = 432502,                -- Lightsmith: Sacred Weapon active buff (CONFIRMED IN-GAME)
    HOLY_BULWARK_ACTIVE = 432496,          -- Lightsmith: Holy Bulwark active buff (CONFIRMED IN-GAME)
    HOLY_BULWARK_ABSORB = 432607,          -- Lightsmith: Holy Bulwark absorb shield (CONFIRMED IN-GAME)
    HOLY_ARMAMENT_OVERRIDE = 432478,       -- Lightsmith: Holy Armament spell override (CONFIRMED IN-GAME)
    INNER_LIGHT = 386556,                  -- Lightsmith: Inner Light buff (CONFIRMED IN-GAME)

    -- ========== Defensive Stacking Buffs ==========
    STRENGTH_IN_ADVERSITY = 393038,        -- Stacking defensive buff
    BULWARK_OF_RIGHTEOUS_FURY = 386652,    -- Bulwark buff (stacks to 5) (CONFIRMED IN-GAME)
    BULWARK_OF_ORDER = 209388,             -- Bulwark buff (stacks)
    DIVINE_BULWARK = 394101,               -- Divine Bulwark absorb shield (CONFIRMED IN-GAME)
    FAITHS_ARMOR = 379017,                 -- Faith's Armor buff (CONFIRMED IN-GAME)

    -- ========== Utility Buffs ==========
    BARRICADE_OF_FAITH = 385724,           -- Barricade of Faith shield

    -- ========== Passive Auras ==========
    DEVOTION_AURA = 465,                   -- Devotion Aura passive
    SACRED_FLAMES_WARD = 1227124,          -- Sacred Flame's Ward
    RITE_OF_SANCTIFICATION = 433550,       -- Rite of Sanctification

    -- ========== Set Bonuses (TWW Season 3) ==========
    -- Vows of the Lucent Battalion
    --
    -- TEMPLAR:
    -- 2pc: Empyrean Hammer +20% crit damage, 50% chance for +1 Light's Deliverance stack
    --      Effect: Easier to maintain Shake the Heavens, more Sacrosanct Crusade procs
    --      Impact: Slightly more Hammer of Light casts through faster stack generation
    -- 4pc: Hammer of Light +35% damage to primary, 3 additional targets, +1 cast after Eye of Tyr
    --      Effect: Significantly more Hammer of Light casts, better AoE cleave damage
    --      Impact: Large survivability increase from extra Sacrosanct Crusade procs
    --
    -- LIGHTSMITH:
    -- 2pc: Hammer and Anvil +15% damage, activates from Blessed Hammer/HotR at 40% effectiveness
    --      Effect: More frequent Hammer and Anvil procs from basic generators
    --      Impact: Consistent DPS increase without rotation changes
    -- 4pc: Hammer and Anvil grants Masterwork stack (max 5)
    --      Next Holy Armament Override casts Lesser Weapon on ally per stack
    --      Effect: Full 5-stack Masterwork on every Holy Armament Override cast
    --      Impact: Large DPS increase in Season 3, no gameplay changes from S2
    --
    MASTERWORK = 1238903,                  -- TWW S3 4pc (Lightsmith): Stacks to 5, triggers Lesser Weapon (UNCONFIRMED - NEED 4PC)
}

-- ============================================================================
-- DAMAGE PREDICTION
-- ============================================================================

M.DAMAGE_PREDICTION = {
    WINDOW_SHORT = 3.0,         -- Short-term damage window (seconds)
    WINDOW_MEDIUM = 5.0,        -- Medium-term damage window
    HEAVY_DAMAGE_THRESHOLD = 0.30,  -- 30% max HP in window = heavy damage
}

-- ============================================================================
-- AOE TARGET COUNTING (SimC APL Logic)
-- ============================================================================
-- Many abilities change priority based on enemy count
-- SimC uses "spell_targets.shield_of_the_righteous" as primary metric
-- Now uses dynamic IZI SDK range values

M.AOE_THRESHOLDS = {
    SCAN_RANGE = function() return M.DYNAMIC.RANGES.SOTR() end,  -- Dynamic SotR range
    SINGLE_TARGET_MAX = 1,      -- 1 target = single target rotation
    SMALL_AOE_THRESHOLD = 2,    -- 2+ targets = small AoE adjustments
    MEDIUM_AOE_THRESHOLD = 3,   -- 3+ targets = medium AoE (Bulwark, AS priority)
    LARGE_AOE_THRESHOLD = 4,    -- 4+ targets = large AoE (full AoE rotation)
}

-- Priority adjustments per SimC APL:
-- - Blessed Assurance logic: Only at <3 targets
-- - Avenger's Shield (Bulwark build): Priority at >=3 targets
-- - Judgment (with Bulwark stacks): Priority at >3 targets
-- - Eye of Tyr: Priority at >=3 targets

-- ============================================================================
-- LEGACY AOE THRESHOLDS (Static fallback values)
-- ============================================================================
-- Preserved for backward compatibility
-- Use M.AOE_THRESHOLDS.SCAN_RANGE() for dynamic values

M.AOE_THRESHOLDS_STATIC = {
    SCAN_RANGE = 8,             -- Range to count enemies (SotR range)
    SINGLE_TARGET_MAX = 1,      -- 1 target = single target rotation
    SMALL_AOE_THRESHOLD = 2,    -- 2+ targets = small AoE adjustments
    MEDIUM_AOE_THRESHOLD = 3,   -- 3+ targets = medium AoE (Bulwark, AS priority)
    LARGE_AOE_THRESHOLD = 4,    -- 4+ targets = large AoE (full AoE rotation)
}

-- ============================================================================
-- LIGHTSMITH SACRED WEAPON TIMING (SimC APL Logic)
-- ============================================================================
-- Sacred Weapon should be coordinated with Avenging Wrath
-- Cast Sacred Weapon when:
-- 1. Buff not active, OR
-- 2. Buff remaining < 6s AND Avenging Wrath not active AND AW CD <= 30s

M.SACRED_WEAPON = {
    REFRESH_THRESHOLD = 6.0,    -- Refresh when buff has <6s remaining
    AW_SYNC_WINDOW = 30.0,      -- Only refresh if AW CD <= 30s (save for AW)
}

-- ============================================================================
-- TEMPLAR HAMMER OF LIGHT TIMING (SimC APL Logic)
-- ============================================================================
-- Hammer of Light is a transformation spell (Eye of Tyr -> Hammer of Light)
-- Cast when Hammer of Light Ready buff is active (at 60 Light's Deliverance stacks)
-- SimC conditions: (buff.blessing_of_dawn.up|fight_remains<2)&(debuff.judgment.up|
--   buff.hammer_of_light_ready.remains<2|buff.hammer_of_light_ready.stack>1|
--   buff.hammer_of_light_free.up|(cooldown.eye_of_tyr.remains<3))

M.HAMMER_OF_LIGHT = {
    LIGHTS_DELIVERANCE_MAX_STACKS = 60,     -- Stacks needed for Hammer of Light
    URGENT_CAST_THRESHOLD = 2.0,            -- Cast if buff expires in <2s
    EYE_OF_TYR_SYNC_WINDOW = 3.0,           -- Cast if Eye of Tyr CD < 3s
}

-- ============================================================================
-- LIGHTSMITH HOLY ARMAMENTS + MASTERWORK (TWW S3 4PC)
-- ============================================================================
-- SimC APL logic for Holy Bulwark priority with Masterwork stacks:
-- holy_armaments,if=next_armament=holy_bulwark&set_bonus.thewarwithin_season_3_4pc
-- holy_armaments,if=next_armament=holy_bulwark&charges=2
-- This prioritizes Holy Bulwark when:
-- 1. Have TWW S3 4pc AND Masterwork stacks = 5, OR
-- 2. At 2 charges (would waste a charge)

M.MASTERWORK = {
    MAX_STACKS = 5,             -- Masterwork stacks to 5
    PRIORITY_THRESHOLD = 5,     -- Cast Holy Bulwark at 5 stacks with 4pc
}

-- ============================================================================
-- BLESSINGS CONFIGURATION
-- ============================================================================

M.BLESSINGS = {
    -- Blessing of Sacrifice
    SACRIFICE_SELF_HP = 60,         -- Only use if self HP > this
    SACRIFICE_TARGET_HP = 40,       -- Use on party member when HP < this

    -- Blessing of Protection
    BOP_PREDICT_WINDOW = 2.0,       -- Predict incoming physical damage (seconds)
    BOP_LETHAL_THRESHOLD = 0.30,    -- Cast if predicted HP would drop below 30%

    -- Blessing of Spellwarding
    SPELLWARDING_PREDICT_WINDOW = 2.0,
    SPELLWARDING_LETHAL_THRESHOLD = 0.30,  -- Cast if predicted HP would drop below 30%

    -- Blessing of Freedom
    FREEDOM_ROOT_DURATION = 1.0,    -- Minimum root duration (seconds)
    FREEDOM_SLOW_THRESHOLD = 50,    -- Slow % threshold
}

-- ============================================================================
-- UTILITY CONFIGURATION
-- ============================================================================

M.UTILITY = {
    -- Hand of Reckoning (Taunt)
    TAUNT_IN_RAIDS = false,         -- Disable taunt in raids by default

    -- Cleanse Toxins
    CLEANSE_PRIORITY_SELF = 1,
    CLEANSE_PRIORITY_HEALER = 2,
    CLEANSE_PRIORITY_DPS = 3,

    -- Resurrection Spells
    REDEMPTION = 7328,              -- Out of combat resurrection
    INTERCESSION = 391054,          -- In combat resurrection (combat rez)

    -- Auras
    AURA_DEVOTION = 465,            -- Devotion Aura
    AURA_CRUSADER = 32223,          -- Crusader Aura
    BUFF_DIVINE_STEED = 221883,     -- Divine Steed buff
}

-- ============================================================================
-- WIGS INTEGRATION (OPTIONAL)
-- ============================================================================

M.WIGS_ENABLED = false          -- Enable proactive Wigs defensives
M.WIGS_WINDOW = 3.0             -- React to mechanics this many seconds before impact

-- ============================================================================
-- LEGION REMIX - TWISTED CRUSADE
-- ============================================================================

M.TWISTED_CRUSADE = {
    BUFF_ID = 1237711,                  -- Buff ID when Dreadlord is active
    FELSPIKE_BUFF_ID = 1242997,          -- Hidden Felspike buff ID
    DREADLORD_DURATION = 30.0,          -- Dreadlord lasts 30 seconds
    FELSPIKE_DELAY_THRESHOLD_MIN = 3.0, -- Use Felspike when 3s left on buff (single target minimum)
    FELSPIKE_DELAY_THRESHOLD_MAX = 5.0, -- Use Felspike when 5s left on buff (single target maximum)
    AOE_ENEMY_THRESHOLD = 5,            -- AoE threshold: 5+ enemies = use immediately
    DEFAULT_ENEMY_THRESHOLD = 3,        -- Default: 1-3 enemies = wait, 4+ = immediate
}

M.BUFFS = M.BUFFS or {}
M.BUFFS.TWISTED_CRUSADE = 1237711       -- Add to buffs table for buff_manager compatibility

-- ============================================================================
-- TIME TO DIE (TTD) THRESHOLDS
-- ============================================================================
-- Minimum time to die (seconds) before using cooldowns
-- Prevents wasting long CDs on enemies that are about to die
-- Now uses dynamic IZI SDK values for accuracy

M.TTD_THRESHOLDS = {
    AVENGING_WRATH = function() 
        return math.max(20, (M.DYNAMIC.COOLDOWNS.AVENGING_WRATH() * 0.22))  -- 22% of cooldown duration, min 20s
    end,
    ARDENT_DEFENDER = function() 
        return math.max(15, (M.DYNAMIC.COOLDOWNS.ARDENT_DEFENDER() * 0.125))  -- 12.5% of cooldown duration, min 15s
    end,
    GUARDIAN_KINGS = function() 
        return math.max(12, (M.DYNAMIC.COOLDOWNS.GUARDIAN_KINGS() * 0.04))   -- 4% of cooldown duration, min 12s
    end,
    DIVINE_SHIELD = function() 
        return math.max(10, (M.DYNAMIC.COOLDOWNS.DIVINE_SHIELD() * 0.033))   -- 3.3% of cooldown duration, min 10s
    end,
}

-- ============================================================================
-- LEGACY TTD THRESHOLDS (Static fallback values)
-- ============================================================================
-- These are preserved for backward compatibility
-- Use M.TTD_THRESHOLDS[spell]() for dynamic values

M.TTD_THRESHOLDS_STATIC = {
    AVENGING_WRATH = 20,       -- Avenging Wrath: 20% damage buff, 90s CD
    ARDENT_DEFENDER = 15,      -- Ardent Defender: 20% DR + guardian, 2min CD
    GUARDIAN_KINGS = 12,       -- Guardian of Ancient Kings: 50% DR, 5min CD
    DIVINE_SHIELD = 10,        -- Divine Shield: Immunity, 5min CD
}

return M

-- Protection Paladin Spell Casting Functions
-- Simplified using IZI SDK for cleaner, more maintainable code

local izi = require("common/izi_sdk")
local C = require("constants")
local resource_tracker = require("resource_tracker")

local M = {}

-- ============================================================================
-- SPELL DEFINITIONS (IZI SDK objects)
-- ============================================================================
-- Usage frequency from 400 logs shown in comments

-- Judgment (911.0 casts/log)
M.JUDGMENT = izi.spell(275779)

-- Shield of the Righteous (0 casts/log)
M.SHIELD_OF_THE_RIGHTEOUS = izi.spell(53600)

-- Blessed Hammer (427.0 casts/log)
M.BLESSED_HAMMER = izi.spell(204019)

-- ============================================================================
-- HOLY ARMAMENTS SPELLS
-- ============================================================================

-- Holy Armaments (dynamic spell - alternates between Sacred Weapon and Holy Bulwark)
M.HOLY_ARMAMENTS = izi.spell(432459)

-- ============================================================================
-- TEMPLAR SPELLS
-- ============================================================================

-- Hammer of Light (Templar transformation)
M.HAMMER_OF_LIGHT = izi.spell(427453)

-- Avenger's Shield (141.6 casts/log)
M.AVENGERS_SHIELD = izi.spell(31935)

-- Consecration (132.7 casts/log)
M.CONSECRATION = izi.spell(26573)

-- Word of Glory (Self) (105.7 casts/log)
M.WORD_OF_GLORY_SELF = izi.spell(85673)

-- Hammer of Wrath (93.5 casts/log)
M.HAMMER_OF_WRATH = izi.spell(24275)

-- Eye of Tyr (42.5 casts/log)
M.EYE_OF_TYR = izi.spell(387174)

-- Sacred Weapon (22.1 casts/log)
M.SACRED_WEAPON = izi.spell(432472)

-- Ardent Defender (21.8 casts/log)
M.ARDENT_DEFENDER = izi.spell(31850)

-- Divine Toll (21.7 casts/log)
M.DIVINE_TOLL = izi.spell(375576)

-- Avenging Wrath (20.1 casts/log)
M.AVENGING_WRATH = izi.spell(31884)

-- Bastion of Light (Talent)
M.BASTION_OF_LIGHT = izi.spell(378974)

-- Holy Bulwark (14.0 casts/log)
M.HOLY_BULWARK = izi.spell(432459)

-- Divine Shield (Self) (5.5 casts/log)
M.DIVINE_SHIELD_SELF = izi.spell(642)

-- Guardian of Ancient Kings (4.0 casts/log)
M.GUARDIAN_OF_ANCIENT_KINGS = izi.spell(86659)

-- Moment of Glory (0.5 casts/log)
M.MOMENT_OF_GLORY = izi.spell(327193)

-- Lay on Hands (Self) (0.1 casts/log)
M.LAY_ON_HANDS_SELF = izi.spell(633)

-- ============================================================================
-- BLESSING SPELLS
-- ============================================================================

-- Blessing of Sacrifice (utility)
M.BLESSING_OF_SACRIFICE = izi.spell(6940)

-- Blessing of Protection (utility)
M.BLESSING_OF_PROTECTION = izi.spell(1022)

-- Blessing of Spellwarding (utility)
M.BLESSING_OF_SPELLWARDING = izi.spell(204018)

-- Blessing of Freedom (utility)
M.BLESSING_OF_FREEDOM = izi.spell(1044)

-- ============================================================================
-- LEGION REMIX SPELLS
-- ============================================================================

-- Remix Time (Artifact Power)
-- Refreshes major cooldowns when they have significant remaining time
M.REMIX_TIME = izi.spell(4598228)

-- Twisted Crusade (1.5m cooldown)
-- Summons Infernal Dreadlord for 30s, transforms into Felspike
M.TWISTED_CRUSADE = izi.spell(1237711)

-- Felspike (Transformation spell)
-- Sacrifices Dreadlord for AoE damage
M.FELSPIKE = izi.spell(1242973)

-- ============================================================================
-- SIMPLIFIED CASTING FUNCTIONS (using IZI SDK)
-- ============================================================================

-- Primary casting function with full validation
M.TryCast = function(spell_obj, target, message, options)
    if not spell_obj then return false end
    
    -- Use IZI SDK's built-in validation and casting
    local opts = options or {}
    return spell_obj:cast_safe(target, message, opts)
end

-- Convenience functions for common spells
M.TryCastJudgment = function(target, message)
    return M.JUDGMENT:cast_safe(target, message or "Judgment")
end

M.TryCastEmpyreanHammer = function(target, message)
    return M.EMPYREAN_HAMMER:cast_safe(target, message or "Empyrean Hammer")
end

M.TryCastShieldOfTheRighteous = function(message)
    return M.SHIELD_OF_THE_RIGHTEOUS:cast_safe(nil, message or "Shield of the Righteous")
end

M.TryCastBlessedHammer = function(target, message)
    return M.BLESSED_HAMMER:cast_safe(target, message or "Blessed Hammer")
end

M.TryCastHolyArmaments = function(target, message)
    return M.HOLY_ARMAMENTS:cast_safe(target, message or "Holy Armaments")
end

M.TryCastHammerOfLight = function(target, message)
    return M.HAMMER_OF_LIGHT:cast_safe(target, message or "Hammer of Light")
end

M.TryCastAvengersShield = function(target, message)
    return M.AVENGERS_SHIELD:cast_safe(target, message or "Avenger's Shield")
end

M.TryCastConsecration = function(target, message)
    return M.CONSECRATION:cast_safe(target, message or "Consecration")
end

M.TryCastWordOfGlory = function(target, message)
    target = target or izi.me()
    return M.WORD_OF_GLORY_SELF:cast_safe(target, message or "Word of Glory")
end

M.TryCastHammerOfWrath = function(target, message)
    return M.HAMMER_OF_WRATH:cast_safe(target, message or "Hammer of Wrath")
end

M.TryCastEyeOfTyr = function(target, message)
    return M.EYE_OF_TYR:cast_safe(target, message or "Eye of Tyr")
end

M.TryCastSacredWeapon = function(message)
    return M.SACRED_WEAPON:cast_safe(nil, message or "Sacred Weapon")
end

M.TryCastArdentDefender = function(message)
    return M.ARDENT_DEFENDER:cast_safe(nil, message or "Ardent Defender")
end

M.TryCastDivineToll = function(target, message)
    return M.DIVINE_TOLL:cast_safe(target, message or "Divine Toll")
end

M.TryCastAvengingWrath = function(message)
    return M.AVENGING_WRATH:cast_safe(nil, message or "Avenging Wrath")
end

M.TryCastBastionOfLight = function(message)
    return M.BASTION_OF_LIGHT:cast_safe(nil, message or "Bastion of Light")
end

M.TryCastHolyBulwark = function(message)
    return M.HOLY_BULWARK:cast_safe(nil, message or "Holy Bulwark")
end

M.TryCastDivineShield = function(message)
    return M.DIVINE_SHIELD_SELF:cast_safe(nil, message or "Divine Shield")
end

M.TryCastGuardianOfAncientKings = function(message)
    return M.GUARDIAN_OF_ANCIENT_KINGS:cast_safe(nil, message or "Guardian of Ancient Kings")
end

M.TryCastMomentOfGlory = function(message)
    return M.MOMENT_OF_GLORY:cast_safe(nil, message or "Moment of Glory")
end

M.TryCastLayOnHands = function(target, message)
    target = target or izi.me()
    return M.LAY_ON_HANDS_SELF:cast_safe(target, message or "Lay on Hands")
end

-- Legion Remix spells
M.TryCastTwistedCrusade = function(message)
    return M.TWISTED_CRUSADE:cast_safe(nil, message or "Twisted Crusade")
end

M.TryCastFelspike = function(target, message)
    return M.FELSPIKE:cast_safe(target, message or "Felspike")
end

-- Blessing spells
M.TryCastBlessingOfSacrifice = function(target, message)
    return M.BLESSING_OF_SACRIFICE:cast_safe(target, message or "Blessing of Sacrifice")
end

M.TryCastBlessingOfProtection = function(target, message)
    return M.BLESSING_OF_PROTECTION:cast_safe(target, message or "Blessing of Protection")
end

M.TryCastBlessingOfSpellwarding = function(target, message)
    return M.BLESSING_OF_SPELLWARDING:cast_safe(target, message or "Blessing of Spellwarding")
end

M.TryCastBlessingOfFreedom = function(target, message)
    return M.BLESSING_OF_FREEDOM:cast_safe(target, message or "Blessing of Freedom")
end

-- ============================================================================
-- UTILITY FUNCTIONS (simplified using IZI SDK)
-- ============================================================================
-- ⚠️ PERFORMANCE NOTE: These functions accept both spell objects and spell IDs.
-- RECOMMENDED: Pass cached spell objects (from M.JUDGMENT, etc.) for best performance.
-- The spell ID variant creates objects on-the-fly and should only be used for:
-- - Dynamic spell ID lookups
-- - One-time checks
-- - Debug/diagnostic purposes

-- Check if spell is ready (off cooldown and has resources)
---@param spell_obj_or_id izi_spell|number Spell object (recommended) or spell ID (creates object on-the-fly)
---@return boolean True if spell is ready to cast
-- NOTE: Passing spell ID creates object on every call - pass cached spell objects when possible
M.IsReady = function(spell_obj_or_id)
    if not spell_obj_or_id then return false end

    -- Preferred: spell object passed directly
    if type(spell_obj_or_id) == "table" and spell_obj_or_id.cooldown_up then
        return spell_obj_or_id:cooldown_up()
    end

    -- Fallback: spell ID (creates object on-the-fly - less efficient)
    if type(spell_obj_or_id) == "number" then
        local spell_obj = izi.spell(spell_obj_or_id)
        return spell_obj:cooldown_up()
    end

    return false
end

-- Check if spell has charges
---@param spell_obj_or_id izi_spell|number Spell object (recommended) or spell ID (creates object on-the-fly)
---@return boolean True if spell has at least one charge available
-- NOTE: Passing spell ID creates object on every call - pass cached spell objects when possible
M.HasCharges = function(spell_obj_or_id)
    if not spell_obj_or_id then return false end

    -- Preferred: spell object passed directly
    if type(spell_obj_or_id) == "table" and spell_obj_or_id.charges then
        return spell_obj_or_id:charges() > 0
    end

    -- Fallback: spell ID (creates object on-the-fly - less efficient)
    if type(spell_obj_or_id) == "number" then
        local spell_obj = izi.spell(spell_obj_or_id)
        return spell_obj:charges() > 0
    end

    return false
end

-- Get current and max charges
M.GetCharges = function(spell_obj)
    if not spell_obj then return 0, 0 end
    return spell_obj:charges(), spell_obj:max_charges()
end

-- Check if talent is learned
---@param spell_obj_or_id izi_spell|number Spell object (recommended) or spell ID (creates object on-the-fly)
---@return boolean True if talent/spell is learned
-- NOTE: Passing spell ID creates object on every call - pass cached spell objects when possible
M.HasTalent = function(spell_obj_or_id)
    if not spell_obj_or_id then return false end

    -- Preferred: spell object passed directly
    if type(spell_obj_or_id) == "table" and spell_obj_or_id.is_learned then
        return spell_obj_or_id:is_learned()
    end

    -- Fallback: spell ID (creates object on-the-fly - less efficient)
    if type(spell_obj_or_id) == "number" then
        local spell_obj = izi.spell(spell_obj_or_id)
        return spell_obj:is_learned()
    end

    return false
end

-- Check if spell is on cooldown
---@param spell_obj_or_id izi_spell|number Spell object (recommended) or spell ID (creates object on-the-fly)
---@return boolean True if spell is ready (cooldown up)
-- NOTE: Passing spell ID creates object on every call - pass cached spell objects when possible
M.IsOnCooldown = function(spell_obj_or_id)
    if not spell_obj_or_id then return true end

    -- Preferred: spell object passed directly
    if type(spell_obj_or_id) == "table" and spell_obj_or_id.cooldown_up then
        return spell_obj_or_id:cooldown_up()
    end

    -- Fallback: spell ID (creates object on-the-fly - less efficient)
    if type(spell_obj_or_id) == "number" then
        local spell_obj = izi.spell(spell_obj_or_id)
        return spell_obj:cooldown_up()
    end

    return true
end

-- Get cooldown remaining
---@param spell_obj_or_id izi_spell|number Spell object (recommended) or spell ID (creates object on-the-fly)
---@return number Cooldown remaining in seconds (999 if invalid)
-- NOTE: Passing spell ID creates object on every call - pass cached spell objects when possible
M.GetCooldownRemaining = function(spell_obj_or_id)
    if not spell_obj_or_id then return 999 end

    -- Preferred: spell object passed directly
    if type(spell_obj_or_id) == "table" and spell_obj_or_id.cooldown_remains then
        return spell_obj_or_id:cooldown_remains()
    end

    -- Fallback: spell ID (creates object on-the-fly - less efficient)
    if type(spell_obj_or_id) == "number" then
        local spell_obj = izi.spell(spell_obj_or_id)
        return spell_obj:cooldown_remains()
    end

    return 999
end

-- Check if spell is in range for target
M.IsSpellInRange = function(spell_obj, target)
    if not spell_obj or not target then return false end
    return target:is_spell_in_range(spell_obj)
end

-- Check if target is in melee range
M.IsInMeleeRange = function(target, meters)
    if not target then return false end
    meters = meters or 5 -- default melee range
    return target:is_in_melee_range(meters)
end

-- ============================================================================
-- LEGACY COMPATIBILITY FUNCTIONS (DEPRECATED - DO NOT USE IN NEW CODE)
-- ============================================================================
-- WARNING: These functions exist only for backward compatibility.
-- NEW CODE: Use M.TryCast() with izi_spell objects directly instead.
-- MIGRATION: Convert spell IDs to izi_spell objects at module level.

---@deprecated Use M.TryCast with izi_spell objects instead
-- Legacy function for backward compatibility - DO NOT USE IN NEW CODE
M.TryQueueTarget = function(spell_id, target, priority, message, allow_movement, options)
    -- Convert spell ID to izi_spell object if needed
    local spell_obj = spell_id
    if type(spell_id) == "number" then
        spell_obj = izi.spell(spell_id)
    end

    return M.TryCast(spell_obj, target, message, options)
end

---@deprecated Use M.TryCast with izi_spell objects instead
-- Legacy function for backward compatibility - DO NOT USE IN NEW CODE
M.TryQueueTargetFast = function(spell_id, target, priority, message, allow_movement, options)
    -- Convert spell ID to izi_spell object if needed
    local spell_obj = spell_id
    if type(spell_id) == "number" then
        spell_obj = izi.spell(spell_id)
    end

    -- For fast casting, skip GCD check
    local opts = options or {}
    opts.skip_gcd = true
    return M.TryCast(spell_obj, target, message, opts)
end

return M

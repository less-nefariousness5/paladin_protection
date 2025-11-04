-- Protection Paladin Rotation V2
-- Generated: 2025-10-18 10:40:08
-- Data Source: 400 Mythic+ logs (Season 3)
-- Author: ML Rotation Generator
--
-- This rotation is generated from high-ranking Protection Paladin gameplay data.
-- All thresholds, priorities, and timings are data-driven from top players.
--
-- Features:
-- - Modern izi_sdk spell objects
-- - Dual targeting (melee/ranged auto-select)
-- - Wigs proactive defensives (optional)
-- - Enhanced resource prediction
-- - Talent caching for performance

local plugin = {}

plugin["name"] = "Protection Paladin - ML Generated V2"
plugin["version"] = "2.0"
plugin["author"] = "ML Rotation Generator"
plugin["load"] = true

-- Check if local player exists before loading
local local_player = core.object_manager.get_local_player()
if not local_player then
    plugin["load"] = false
    return plugin
end

---@type enums
local enums = require("common/enums")
local player_class = local_player:get_class()

-- Check if the player is a Paladin
local is_valid_class = player_class == enums.class_id.PALADIN

if not is_valid_class then
    plugin["load"] = false
    return plugin
end

local player_spec_id = core.spell_book.get_specialization_id()
-- Check if the player is Protection spec (Spec ID 2)
local is_valid_spec_id = player_spec_id == 2

if not is_valid_spec_id then
    plugin["load"] = false
    return plugin
end

core.log(plugin["name"] .. " v" .. plugin["version"] .. " loaded successfully")
return plugin

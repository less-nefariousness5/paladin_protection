# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Project Sylvanas** is a World of Warcraft automation framework for creating combat rotations and plugins. This repository contains:

- **IZI SDK** (`.api/common/izi_sdk.lua`) - High-level, modern API for plugin development (**RECOMMENDED**)
- **Legacy Core API** (`.api/core.lua`, `.api/game_object.lua`) - Low-level engine bindings
- **Example Plugins** (`izi/` directory) - Reference implementations using IZI SDK

### Documentation Links

- [User Documentation](https://docs.project-sylvanas.net/)
- [Developer Documentation](https://docs.project-sylvanas.net/dev)
- [IZI SDK Documentation](https://docs.project-sylvanas.net/dev/libraries/izi)
- [Example Documentation](https://docs.project-sylvanas.net/examples)

## Development Philosophy

**ALWAYS use IZI SDK for new combat rotations.** The IZI SDK is the official recommended approach because it:
- Provides cleaner, more intuitive APIs
- Reduces boilerplate code significantly
- Offers powerful utilities and abstractions
- Follows modern best practices and event-driven patterns
- Is optimized for production plugin development

Only use the Legacy Core API when maintaining existing legacy code or when absolute low-level control is required.

## Primary Development API: izi_sdk

**Location**: `.api/common/izi_sdk.lua`

The izi_sdk is a high-level abstraction layer that provides:
- Patched `game_object` methods for health, buffs, debuffs, combat state
- `izi_spell` class for fluent spell casting with safety checks
- `izi_item` class for item usage
- Convenience functions: `izi.me()`, `izi.target()`, `izi.enemies()`, `izi.friends()`
- Event system for game events
- PvP helpers (CC detection, DR tracking, immunity checks)

### Essential izi_sdk Usage

**CRITICAL: Always initialize once at plugin load (in main.lua, NOT header.lua):**
```lua
local izi = require("common/izi_sdk")
izi.apply()  -- REQUIRED to patch game_object methods - must be called before using any izi features
```

**⚠️ Common Mistake**: Forgetting to call `izi.apply()` will cause all buff/debuff/health methods to fail silently or return incorrect values.

**Get player and targets:**
```lua
local player = izi.me()  -- Local player
local target = izi.target()  -- Current target
local enemies = izi.enemies(40)  -- Enemies within 40 yards
local friends = izi.friends(40)  -- Allies within 40 yards
```

**Create and cast spells:**
```lua
local spell = izi.spell(spell_id)

-- Check if spell can be cast
if spell:is_castable_to_unit(target) then
    -- Cast with safety checks (GCD, cooldown, range, facing, LoS)
    spell:cast_safe(target, "Reason for cast")
end

-- Position-based spells
if spell:is_castable_to_position(nil, position) then
    spell:cast_safe(nil, "Reason", { cast_pos = position })
end
```

**Health and status checks:**
```lua
local hp_pct = player:get_health_percentage()  -- Returns 1..100
if player:is_alive() and player:affecting_combat() then
    -- Player alive and in combat
end
```

**Buff/debuff checking:**
```lua
-- Check if buff exists
if player:buff_up(buff_id) then
    local stacks = player:get_buff_stacks(buff_id)
    local remains_sec = player:buff_remains_sec(buff_id)  -- seconds (preferred method name)
    local remains_ms = player:buff_remains_ms(buff_id)   -- milliseconds
end

-- Alternative: Use has_buff() for simple checks
if player:has_buff(buff_id) then
    -- Buff is present
end

-- Check if debuff exists on target
if target:debuff_up(debuff_id) then
    local stacks = target:get_debuff_stacks(debuff_id)
    local remains_sec = target:debuff_remains_sec(debuff_id)  -- seconds (preferred)
    local remains_ms = target:debuff_remains_ms(debuff_id)    -- milliseconds
end
```

**Resource management:**
```lua
-- IZI SDK convenience methods (if available for your class)
local mana = player:mana_current()
local mana_pct = player:mana_pct()
local rage = player:rage_current()
local energy = player:energy_current()
local combo_points = player:combo_points_current()

-- OR use core power system (more reliable for all power types)
local enums = require("common/enums")
local runic_power = player:get_power(enums.power_type.RUNICPOWER)
local runes = player:get_power(enums.power_type.RUNES)
local mana = player:get_power(enums.power_type.MANA)
```

**PvP helpers:**
```lua
-- Check crowd control
if target:is_stunned() then end
if target:is_rooted() then end

-- Diminishing returns (1.0, 0.5, 0.25, 0.0)
local dr_mult = target:get_dr("stun")

-- Damage immunity
local is_immune = target:is_damage_immune()

-- Burst window detection
if target:has_burst() then end
```

**Target-if pattern (spread DoTs):**
```lua
spell:cast_target_if_safe(
    enemies,
    "max",  -- sort by score descending
    function(u)
        if u:debuff_down(dot_id) then
            return u:time_to_die()  -- Prioritize by TTD
        end
        return nil  -- Skip units that have the DoT
    end,
    true,  -- additional condition
    true,  -- another condition
    3,     -- max attempts
    "Spread DoT"
)
```

## Common game_object Methods Not Shown Above

**Additional utility methods (available after izi.apply()):**
```lua
-- Pet management
local pet = player:get_pet()  -- Returns pet game_object or nil

-- Movement and mounting
local is_moving = player:is_moving()
local is_mounted = player:is_mounted()

-- NPC identification
local npc_id = unit:get_npc_id()  -- Returns NPC ID (0 for players)

-- Minion tracking
local minions = player:get_all_minions(range_yards)  -- Returns table of minions

-- GCD management
local gcd_sec = player:gcd()  -- Current GCD duration in seconds
local gcd_remains = player:gcd_remains()  -- Time remaining on GCD
```

## When to Use Lower-Level APIs

Only use `.api/core.lua` or `.api/game_object.lua` directly when:
- izi_sdk doesn't provide the needed functionality
- You need raw engine bindings
- Implementing new framework features

For combat rotation development, **stick to izi_sdk methods**.

## Type Annotations

The codebase uses LuaDoc annotations extensively. When using izi_sdk:

```lua
---@type game_object
local player = izi.me()

---@type izi_spell
local fireball = izi.spell(133)
```

Refer to `.api/common/izi_sdk.lua` for complete type definitions and available methods.

## Example Plugin Structure

Refer to `celestial_unholy_death_knight/main.lua` for a complete reference implementation showing:

### Plugin Header (`header.lua`)

```lua
local plugin = {}
plugin.name = "Plugin Name"
plugin.version = "1.0.0"
plugin.author = "Author"
plugin.load = true

local local_player = core.object_manager:get_local_player()
if not local_player or not local_player:is_valid() then
    plugin.load = false
    return plugin
end

local enums = require("common/enums")
local player_class = local_player:get_class()
local player_spec_id = local_player:get_specialization_id()

-- Validate class and spec
if player_class ~= enums.class_id.MAGE then
    plugin.load = false
    return plugin
end

return plugin
```

### Main Implementation (`main.lua`)

**Key patterns demonstrated:**

1. **Import IZI SDK and utilities (MUST call izi.apply() early):**
```lua
local izi = require("common/izi_sdk")
local enums = require("common/enums")
local key_helper = require("common/utility/key_helper")
local control_panel_helper = require("common/utility/control_panel_helper")

-- CRITICAL: Apply IZI patches immediately after require
izi.apply()  -- Required to patch game_object methods
```

2. **Define spell table using izi.spell():**
```lua
local SPELLS = {
    FIREBALL = izi.spell(133),
    FLAMESTRIKE = izi.spell(2120)
}
```

3. **Create menu elements:**
```lua
local TAG = "plugin_prefix_"
local menu = {
    root = core.menu.tree_node(),
    enabled = core.menu.checkbox(false, TAG .. "enabled"),
    toggle_key = core.menu.keybind(999, false, TAG .. "toggle"),
}
```

4. **Register callbacks:**
```lua
-- Menu rendering
core.register_on_render_menu_callback(function()
    menu.root:render("Plugin Name", function()
        menu.enabled:render("Enabled Plugin")
        menu.toggle_key:render("Toggle Rotation")
    end)
end)

-- Control panel integration
core.register_on_render_control_panel_callback(function()
    local elements = {}
    if not menu.enabled:get_state() then
        return elements
    end

    control_panel_helper:insert_toggle(elements, {
        name = string.format("[Plugin] Enabled (%s)",
            key_helper:get_key_name(menu.toggle_key:get_key_code())
        ),
        keybind = menu.toggle_key
    })

    return elements
end)

-- Main rotation logic
core.register_on_update_callback(function()
    control_panel_helper:on_update(menu)

    if not (menu.enabled:get_state() and menu.toggle_key:get_toggle_state()) then
        return
    end

    local me = izi.me()
    if not me then return end

    -- IMPORTANT: Check mounted status early to prevent errors
    if me:is_mounted() then
        return
    end

    local targets = izi.get_ts_targets()

    for i = 1, #targets do
        local target = targets[i]

        if not (target and target.is_valid and target:is_valid()) then
            goto continue
        end

        -- Skip immune or CC'd targets (use DMG flags from game_object)
        if target:is_damage_immune(target.DMG.MAGICAL) then
            goto continue
        end

        if target:is_cc_weak() then
            goto continue
        end

        -- AoE detection
        local total_enemies = target:get_enemies_in_splash_range_count(8)

        if total_enemies > 1 then
            -- AoE rotation
            if SPELLS.FLAMESTRIKE:cast_safe(target, "AoE: Flamestrike", {
                use_prediction = true,
                prediction_type = "MOST_HITS",
                geometry = "CIRCLE",
                aoe_radius = 8,
                min_hits = 2,
            }) then
                return
            end
        end

        -- Single target rotation
        if SPELLS.FIREBALL:cast_safe(target, "Single Target: Fireball") then
            return
        end

        ::continue::
    end
end)

-- NOTE: You can register multiple on_update_callback, on_render_callback, etc.
-- Each callback will be called in registration order
```

## Key IZI SDK Patterns from Example

### Target Iteration
```lua
local targets = izi.get_ts_targets()
for i = 1, #targets do
    local target = targets[i]
    -- Always validate
    if not (target and target.is_valid and target:is_valid()) then
        goto continue
    end
    -- Rotation logic here
    ::continue::
end
```

### Defensive Checks
```lua
-- Skip damage immune targets
if target:is_damage_immune(target.DMG.MAGICAL) then
    goto continue
end

-- Skip CC'd targets (breaks on damage)
if target:is_cc_weak() then
    goto continue
end
```

### AoE Detection
```lua
-- Count enemies in splash range (includes bounding radius)
local total_enemies = target:get_enemies_in_splash_range_count(radius)

-- Or get the actual enemy list
local enemies = target:get_enemies_in_splash_range(radius)
```

### Spell Casting with Prediction
```lua
spell:cast_safe(target, "Reason", {
    use_prediction = true,           -- Enable spell prediction
    prediction_type = "MOST_HITS",   -- "MOST_HITS" | "ACCURACY" | "AUTO" | number
    geometry = "CIRCLE",             -- "CIRCLE" | "LINE" | number
    aoe_radius = 8,                  -- Override default radius
    min_hits = 2,                    -- Minimum targets required
    cast_time = 0,                   -- Override cast time (0 = instant)
    skip_moving = true,              -- Allow casting while moving
    check_los = false,               -- Check line of sight
})
```

### Buff Checking with Enums
```lua
local buffs = enums.buff_db

if me:buff_up(buffs.HOT_STREAK) then
    -- Buff is active
    local stacks = me:get_buff_stacks(buffs.HOT_STREAK)
    local remains = me:buff_remains(buffs.HOT_STREAK)
end
```

## Documentation Policy

**NEVER create summary documents, change logs, or documentation files unless explicitly requested by the user.**

This includes:
- README.md files
- CHANGELOG.md files
- Summary documents
- Implementation notes
- Any other markdown documentation

**Only create or update documentation when the user specifically asks for it.**

## Common Mistakes and Corrections

### ❌ CRITICAL MISTAKES TO AVOID

1. **Forgetting to call `izi.apply()`**
   ```lua
   -- ❌ WRONG - will silently fail
   local izi = require("common/izi_sdk")
   -- Missing izi.apply() call

   local me = izi.me()
   if me:buff_up(buff_id) then  -- Will not work!
   ```
   ```lua
   -- ✅ CORRECT
   local izi = require("common/izi_sdk")
   izi.apply()  -- MUST call this immediately

   local me = izi.me()
   if me:buff_up(buff_id) then  -- Now works!
   ```

2. **Using wrong method names**
   ```lua
   -- ❌ WRONG - method doesn't exist or is unreliable
   local remains = target:buff_remains(buff_id)  -- Ambiguous
   local npc = unit:npc_id()                     -- Wrong method name
   ```
   ```lua
   -- ✅ CORRECT
   local remains = target:buff_remains_sec(buff_id)  -- Explicit unit (seconds)
   local npc = unit:get_npc_id()                     -- Correct method name
   ```

3. **Not checking mounted status**
   ```lua
   -- ❌ WRONG - may cause errors when mounted
   core.register_on_update_callback(function()
       local me = izi.me()
       if not me then return end

       -- Rotation logic runs even when mounted
   end)
   ```
   ```lua
   -- ✅ CORRECT
   core.register_on_update_callback(function()
       local me = izi.me()
       if not me then return end

       if me:is_mounted() then
           return  -- Exit early when mounted
       end

       -- Safe rotation logic
   end)
   ```

4. **Using time_to_die() vs time_to_death()**
   ```lua
   -- Both methods exist but have different implementations
   local ttd1 = target:time_to_die()      -- IZI SDK method (recommended)
   local ttd2 = target:get_time_to_death() -- Alias of time_to_die()
   ```

5. **Resource tracking - use get_power() for reliability**
   ```lua
   -- ⚠️ CLASS-SPECIFIC - may not work for all classes
   local rage = player:rage_current()

   -- ✅ UNIVERSAL - works for all power types
   local enums = require("common/enums")
   local rage = player:get_power(enums.power_type.RAGE)
   local runic_power = player:get_power(enums.power_type.RUNICPOWER)
   local mana = player:get_power(enums.power_type.MANA)
   ```

6. **Missing validation checks**
   ```lua
   -- ❌ WRONG - may crash if pet doesn't exist
   local pet = player:get_pet()
   pet:is_alive()  -- Crashes if pet is nil
   ```
   ```lua
   -- ✅ CORRECT
   local pet = player:get_pet()
   if pet and pet:is_valid() then
       if pet:is_alive() then
           -- Safe pet logic
       end
   end
   ```

7. **Using has_aura() with single ID vs array**
   ```lua
   -- Both patterns work
   local has_buff = player:has_aura(buff_id)           -- Single buff ID
   local has_buff = player:has_aura({id1, id2, id3})  -- Any of these IDs
   ```

### Best Practices from Working Examples

1. **Cache frequently-used values per tick**
   ```lua
   -- Reduce repeated calls by caching per game tick
   local gcd = me:gcd()
   local ping_ms = core.get_ping()
   local ping_sec = ping_ms / 1000
   local game_time_ms = izi.now_game_time_ms()
   ```

2. **Track cooldown timings properly**
   ```lua
   local COOLDOWN_READY_SOON_SEC = 7
   local apocalypse_ready_soon = SPELLS.APOCALYPSE:cooldown_remains() <= COOLDOWN_READY_SOON_SEC
   ```

3. **Use pandemic thresholds for DoTs**
   ```lua
   local VIRULENT_PLAGUE_PANDEMIC_THRESHOLD_SEC = 13.5 * 0.30  -- 30% of duration
   if target:debuff_remains_sec(BUFFS.VIRULENT_PLAGUE) < VIRULENT_PLAGUE_PANDEMIC_THRESHOLD_SEC then
       -- Refresh DoT
   end
   ```

## Additional Resources

For comprehensive rotation development patterns (priority systems, defensives, interrupts, etc.), see the global `~/.claude/CLAUDE.md` file which contains detailed guidelines for complex plugin development.

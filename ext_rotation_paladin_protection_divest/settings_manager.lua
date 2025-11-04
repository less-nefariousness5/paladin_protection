-- Settings Manager
-- Handles save/load/reset of menu settings
-- Based on working DH settings_manager pattern

local core = _G.core

local M = {}

-- Storage for default values
local default_settings_map = {}
local current_settings = {}

-- Settings file name
local SETTINGS_FILE_LOCAL = "prot_paladin_v2_settings.txt"

-- Deep copy utility
local function deep_copy(obj)
    if type(obj) ~= "table" then return obj end
    local res = {}
    for k, v in pairs(obj) do
        res[k] = deep_copy(v)
    end
    return res
end

-- Extract current values from menu elements
local function get_current_settings_from_menu(menu_elements)
    local current = {}
    if not menu_elements then return current end

    for id, element in pairs(menu_elements) do
        if default_settings_map[id] ~= nil then
            local value = nil

            -- Keybind elements (have both key and toggle state)
            if element.get_toggle_state and element.get_key_code then
                local key = element:get_key_code()
                local toggle = element:get_toggle_state()
                value = { key = key, toggle = toggle }

            -- Checkbox/Slider elements (have get_state or get)
            elseif element.get_state then
                value = element:get_state()

            elseif element.get then
                value = element:get()
            end

            if value ~= nil then
                current[id] = value
            end
        end
    end

    return current
end

-- Apply settings to menu elements
local function apply_settings_to_menu(settings_table, menu_elements)
    local apply_count = 0
    if not menu_elements or not settings_table then return apply_count end

    for id, value_to_set in pairs(settings_table) do
        local element = menu_elements[id]
        if element and value_to_set ~= nil then
            local set_success = false

            -- Keybind element (table with key and toggle)
            if element.set_toggle_state and element.set_key and type(value_to_set) == "table" then
                if value_to_set.key ~= nil and value_to_set.toggle ~= nil then
                    pcall(element.set_key, element, tonumber(value_to_set.key) or 0)
                    pcall(element.set_toggle_state, element, value_to_set.toggle == true or tostring(value_to_set.toggle) == "true")
                    set_success = true
                end

            -- Other elements (checkbox, slider, etc.)
            elseif element.set then
                -- Type conversion based on default type
                local default_type = type(default_settings_map[id])
                local final_value = value_to_set

                if default_type == "number" and type(value_to_set) ~= "number" then
                    final_value = tonumber(value_to_set)
                elseif default_type == "boolean" and type(value_to_set) ~= "boolean" then
                    final_value = (value_to_set == true or tostring(value_to_set) == "true")
                end

                if final_value ~= nil then
                    local status = pcall(element.set, element, final_value)
                    set_success = status
                end
            end

            if set_success then
                apply_count = apply_count + 1
            end
        end
    end

    return apply_count
end

-- Convert settings table to string format
local function settings_to_string(settings_table)
    local lines = {}
    for id, value in pairs(settings_table) do
        if type(value) == "table" then
            -- Keybind: save as two separate lines
            table.insert(lines, id .. ".key=" .. tostring(value.key or 0))
            table.insert(lines, id .. ".toggle=" .. tostring(value.toggle or false))
        elseif type(value) == "boolean" then
            table.insert(lines, id .. "=" .. tostring(value))
        elseif type(value) == "number" then
            table.insert(lines, id .. "=" .. tostring(value))
        elseif type(value) == "string" then
            table.insert(lines, id .. "=" .. value)
        end
    end
    return table.concat(lines, "\n")
end

-- Parse settings string back into table
local function parse_settings_string(settings_string)
    local parsed_settings = {}
    if not settings_string or settings_string == "" then return parsed_settings end

    for line in settings_string:gmatch("[^\n]+") do
        local key, value_str = line:match("([^=]+)=(.*)")
        if key and value_str then
            -- Check if this is a keybind key
            local base_key, part = key:match("(.+)%.(key)$")
            if base_key and part == "key" then
                parsed_settings[base_key] = parsed_settings[base_key] or {}
                parsed_settings[base_key].key = tonumber(value_str) or 0
            else
                -- Check if this is a keybind toggle
                base_key, part = key:match("(.+)%.(toggle)$")
                if base_key and part == "toggle" then
                    parsed_settings[base_key] = parsed_settings[base_key] or {}
                    parsed_settings[base_key].toggle = (value_str == "true")
                else
                    -- Regular value (checkbox, slider, etc.)
                    local default_value = default_settings_map[key]
                    local final_value = value_str

                    if default_value ~= nil then
                        if type(default_value) == "number" then
                            final_value = tonumber(value_str)
                        elseif type(default_value) == "boolean" then
                            final_value = (value_str == "true")
                        end
                    else
                        -- Fallback type inference
                        if value_str == "true" then
                            final_value = true
                        elseif value_str == "false" then
                            final_value = false
                        else
                            local num = tonumber(value_str)
                            if num then final_value = num end
                        end
                    end

                    if final_value ~= nil then
                        parsed_settings[key] = final_value
                    end
                end
            end
        end
    end

    return parsed_settings
end

-- Register default values for all menu elements
function M:register_defaults(defaults_table)
    if type(defaults_table) ~= "table" then return end
    default_settings_map = deep_copy(defaults_table)

    if next(current_settings) == nil then
        current_settings = deep_copy(default_settings_map)
    end
end

-- Save settings to file
function M:save_local(menu_elements)
    core.log("[Settings] Saving Protection Paladin settings to " .. SETTINGS_FILE_LOCAL .. "...")

    -- Get current values from menu
    current_settings = get_current_settings_from_menu(menu_elements)

    -- Convert to string
    local settings_string = settings_to_string(current_settings)

    -- Write to file using core.lua API
    core.create_data_file(SETTINGS_FILE_LOCAL)
    core.write_data_file(SETTINGS_FILE_LOCAL, settings_string)

    core.log(string.format("[Settings] Settings saved (%d elements)",
        (function()
            local count = 0
            for _ in pairs(current_settings) do count = count + 1 end
            return count
        end)()))
end

-- Load settings from file
function M:load_local(menu_elements)
    core.log("[Settings] Loading Protection Paladin settings from " .. SETTINGS_FILE_LOCAL .. "...")

    -- Read from file
    local file_content = core.read_data_file(SETTINGS_FILE_LOCAL)
    local loaded_settings = nil

    if file_content ~= "" and file_content ~= nil then
        loaded_settings = parse_settings_string(file_content)
        core.log("[Settings] File loaded successfully")
    else
        core.log("[Settings] No saved settings found, using defaults")
    end

    -- Merge with defaults (defaults fill in missing values)
    local final_settings = deep_copy(default_settings_map)
    if loaded_settings and type(loaded_settings) == "table" and next(loaded_settings) ~= nil then
        for id, loaded_value in pairs(loaded_settings) do
            if final_settings[id] ~= nil then
                final_settings[id] = loaded_value
            end
        end
    end

    current_settings = final_settings

    -- Apply to menu
    local count = apply_settings_to_menu(current_settings, menu_elements)
    core.log(string.format("[Settings] Applied %d settings to menu", count))
end

-- Reset all settings to defaults
function M:reset(menu_elements)
    core.log("[Settings] Resetting Protection Paladin settings to defaults...")

    current_settings = deep_copy(default_settings_map)
    local count = apply_settings_to_menu(current_settings, menu_elements)
    self:save_local(menu_elements)

    core.log(string.format("[Settings] Reset %d settings to defaults", count))
end

-- Auto-load on module init
local file_content_init = core.read_data_file(SETTINGS_FILE_LOCAL)
if file_content_init ~= "" and file_content_init ~= nil then
    local preloaded_settings = parse_settings_string(file_content_init)
    if preloaded_settings and next(preloaded_settings) ~= nil then
        current_settings = preloaded_settings
    end
end

return M

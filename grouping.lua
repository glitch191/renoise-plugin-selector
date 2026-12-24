--[[
  grouping.lua

  Pure Lua logic (no Renoise API calls) that turns the list returned by
  renoise.InstrumentPluginProperties.available_plugin_infos into a single
  flat menu:

    Load VST > Vendor - Plugin   (all plugins, VST and VST3)

  Favorites are not listed separately: Renoise already offers them in its
  own "Favorite Plugin Instruments" menu.

  Kept separate from main.lua so it can be tested outside of Renoise.

  Vendor detection: Renoise stores each plugin's display name as
  "Vendor: Plugin" (the same string it caches as DisplayName in its plugin
  database). The vendor is the text before the first ": ". Vendors are
  used by their exact name, without merging variants, as Renoise does.

  Sorting: alphabetical, ignoring letter case ("microKORG" between "M1" and
  "MS-20"). Names that differ only by case keep a stable order. Plugins
  without a vendor are listed as "Unknown", last.
]]

local M = {}

M.UNKNOWN_VENDOR = "Unknown"

-- Vendor names that Renoise uses when a plugin reports no vendor.
local UNKNOWN_VENDOR_NAMES = {
  [""] = true,
  ["-"] = true,
  ["unknown"] = true,
  ["unknown vendor"] = true,
}

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Make a string safe to use as one level of a Renoise menu path.
-- ":" separates menu levels, "/" and "\" may be read as path separators,
-- and leading dashes would turn the entry into a separator.
function M.sanitize(s)
  s = tostring(s or "")
  s = s:gsub("%c", " ")
  s = s:gsub("[:/\\]", "-")
  s = s:gsub("%s+", " ")
  s = trim(s)
  s = s:gsub("^[-%s]+", "")
  if s == "" then
    s = "Unnamed"
  end
  return s
end

-- Plugin format from a plugin path such as "Audio/Generators/VST3/<id>".
-- Only the directory segments are inspected, never the plugin id itself.
-- Returns "VST3", "VST" or nil for any other format.
function M.format_of(path)
  if type(path) ~= "string" then
    return nil
  end
  local segments = {}
  for segment in path:gmatch("[^/]+") do
    segments[#segments + 1] = segment
  end
  for i = 1, #segments - 1 do
    local s = segments[i]:upper()
    if s == "VST3" then
      return "VST3"
    elseif s == "VST" or s == "VST2" then
      return "VST"
    end
  end
  return nil
end

-- Split a Renoise display name "Vendor: Plugin" into its two parts.
-- Names without ": " have an empty vendor.
function M.split_vendor(name)
  name = tostring(name or "")
  local pos = name:find(": ", 1, true)
  if not pos then
    return "", trim(name)
  end
  return trim(name:sub(1, pos - 1)), trim(name:sub(pos + 2))
end

function M.is_unknown_vendor(vendor)
  return UNKNOWN_VENDOR_NAMES[trim(vendor or ""):lower()] == true
end

-- Alphabetical order ignoring case, then exact order as a tie-break.
local function less_ignoring_case(x, y)
  local lx, ly = x:lower(), y:lower()
  if lx ~= ly then
    return lx < ly
  end
  return x < y
end

local function compare_items(a, b)
  if a.label ~= b.label then
    return less_ignoring_case(a.label, b.label)
  end
  if a.format ~= b.format then
    return a.format < b.format
  end
  return a.path < b.path
end

-- Menu entries must have unique names. When two items of one section
-- share a label in different formats (the same plugin in VST and VST3),
-- the format is added, and any remaining clash gets a counter. Comparison
-- ignores case to be safe with menus.
local function make_labels_unique(items)
  local formats = {}
  for _, item in ipairs(items) do
    local key = item.label:lower()
    formats[key] = formats[key] or {}
    formats[key][item.format] = true
  end
  for _, item in ipairs(items) do
    local set = formats[item.label:lower()]
    if set.VST and set.VST3 then
      item.label = item.label .. " (" .. item.format .. ")"
    end
  end
  local seen = {}
  for _, item in ipairs(items) do
    local base = item.label
    local n = 1
    while seen[item.label:lower()] do
      n = n + 1
      item.label = base .. " (" .. n .. ")"
    end
    seen[item.label:lower()] = true
  end
end

--[[
  Build the layout from a list of plugin infos.

  Returns a table:
    {
      sections = {                       -- vendors sorted, Unknown last
        { name = "Vendor", items = { item, ... } }, ...
      },
      skipped = { { info = info, reason = "..." }, ... },
      plugin_count = <number of VST/VST3 instruments listed>,
    }
  Each item is { label = <plugin label>, section = <vendor label>,
  path = <original path>, format = "VST" | "VST3", name = <raw name> }.
]]
function M.build(infos)
  local result = { sections = {}, skipped = {}, plugin_count = 0 }
  local by_vendor = {}
  local unknown = nil

  for _, info in ipairs(infos or {}) do
    local format = M.format_of(info.path)
    if not format then
      result.skipped[#result.skipped + 1] = { info = info, reason = "not a VST or VST3 plugin" }
    else
      local vendor, plugin_name = M.split_vendor(info.name)
      if plugin_name == "" then
        plugin_name = tostring(info.short_name or "")
      end

      local section
      if M.is_unknown_vendor(vendor) then
        if not unknown then
          unknown = { name = M.UNKNOWN_VENDOR, items = {} }
        end
        section = unknown
      else
        local section_name = M.sanitize(vendor)
        section = by_vendor[section_name]
        if not section then
          section = { name = section_name, items = {} }
          by_vendor[section_name] = section
          result.sections[#result.sections + 1] = section
        end
      end

      section.items[#section.items + 1] = {
        label = M.sanitize(plugin_name),
        section = section.name,
        path = info.path,
        format = format,
        name = tostring(info.name or ""),
      }
      result.plugin_count = result.plugin_count + 1
    end
  end

  table.sort(result.sections, function(a, b)
    return less_ignoring_case(a.name, b.name)
  end)
  if unknown then
    result.sections[#result.sections + 1] = unknown
  end

  for _, section in ipairs(result.sections) do
    table.sort(section.items, compare_items)
  end

  return result
end

--[[
  Turn a layout into the ordered list of menu entries, all directly under
  the root:
    { { name = "<root>:Vendor - Plugin", path = "...", label = "..." }, ... }
  Labels are kept unique ignoring case; a plugin present
  in VST and VST3 under the same label shows its format.

  When show_vendor is false, labels hold the plugin name only and the list
  is sorted by plugin name. Plugins of different vendors that share a name
  keep their vendor, since they could not be told apart otherwise.
]]
function M.menu_entries(layout, root, reserved_names, show_vendor)
  local vendor_of = {}
  local ambiguous = {}
  for _, section in ipairs(layout.sections) do
    for _, item in ipairs(section.items) do
      local key = item.label:lower()
      if vendor_of[key] and vendor_of[key] ~= item.section then
        ambiguous[key] = true
      end
      vendor_of[key] = item.section
    end
  end

  local flat = {}
  for _, section in ipairs(layout.sections) do
    for _, item in ipairs(section.items) do
      local label = item.section .. " - " .. item.label
      if show_vendor == false and not ambiguous[item.label:lower()] then
        label = item.label
      end
      flat[#flat + 1] = { label = label, plugin = item.label, format = item.format, path = item.path }
    end
  end

  if show_vendor == false then
    table.sort(flat, function(a, b)
      if a.plugin ~= b.plugin then
        return less_ignoring_case(a.plugin, b.plugin)
      end
      return compare_items(a, b)
    end)
  end

  make_labels_unique(flat)

  local used = {}
  for _, name in ipairs(reserved_names or {}) do
    used[name:lower()] = true
  end

  local entries = {}
  for _, item in ipairs(flat) do
    local label = item.label
    local n = 1
    while used[label:lower()] do
      n = n + 1
      label = item.label .. " (" .. n .. ")"
    end
    used[label:lower()] = true
    entries[#entries + 1] = { name = root .. ":" .. label, path = item.path, label = label }
  end
  return entries
end

return M

-- JSON for data that comes from other mods: anything that has no JSON form is left out instead of raising an error.

local common = require("runtime.common")

local M = {}

local MAX_DEPTH = 8

local function encode_number(value)
  if value ~= value or value == math.huge or value == -math.huge then return nil end
  if value == math.floor(value) and math.abs(value) < 2 ^ 53 then return string.format("%.0f", value) end
  return string.format("%.14g", value)
end

local encode

local function encode_table(value, depth)
  if depth >= MAX_DEPTH then return nil end
  local count = 0
  for _ in pairs(value) do count = count + 1 end

  local parts = {}
  if count > 0 and count == #value then
    for index = 1, count do parts[index] = encode(value[index], depth + 1) or "null" end
    return "[" .. table.concat(parts, ",") .. "]"
  end

  local keys = {}
  for key in pairs(value) do
    if type(key) == "string" or type(key) == "number" then keys[#keys + 1] = key end
  end
  table.sort(keys, function(a, b)
    if type(a) == type(b) then return a < b end
    return type(a) == "number"
  end)
  for _, key in ipairs(keys) do
    local encoded = encode(value[key], depth + 1)
    if encoded then parts[#parts + 1] = '"' .. common.escape_json_string(key) .. '":' .. encoded end
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

encode = function(value, depth)
  local kind = type(value)
  if kind == "string" then return '"' .. common.escape_json_string(value) .. '"' end
  if kind == "number" then return encode_number(value) end
  if kind == "boolean" then return tostring(value) end
  if kind == "table" then return encode_table(value, depth) end
  -- Game objects such as LuaForce or LuaSurface are represented by their name.
  local name = common.text_of(value)
  return name and '"' .. common.escape_json_string(name) .. '"' or nil
end

--- JSON text of a value, or nil when it has none.
function M.encode(value)
  return encode(value, 0)
end

return M

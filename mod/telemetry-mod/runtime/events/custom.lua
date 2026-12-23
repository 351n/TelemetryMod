-- Structured events of other mods (`type:"custom"`): data for programs, not a message for people.

local json = require("runtime.json")
local common = require("runtime.common")

local M = {}

-- Buffered events share telemetry-max-bytes with everything else. Transient ones only have to fit into a datagram.
M.MAX_DATA_BYTES = 4 * 1024
M.MAX_TRANSIENT_DATA_BYTES = 32 * 1024

--- The `data` field as JSON text; nil without data; nil and a reason when it cannot be used.
function M.encode_data(data, transient)
  if data == nil then return nil end
  if type(data) ~= "table" then return nil, "data must be a table" end
  local encoded = json.encode(data)
  local limit = transient and M.MAX_TRANSIENT_DATA_BYTES or M.MAX_DATA_BYTES
  if #encoded > limit then return nil, "data is larger than " .. limit .. " bytes" end
  return encoded
end

function M.new(opts)
  local write_json_line = assert(opts.write_json_line, "write_json_line is required")

  local function emit(payload)
    if type(payload) ~= "table" then return false, "emit payload must be a table" end
    local source, event = common.text_of(payload.source), common.text_of(payload.event)
    if not source then return false, "emit payload requires source" end
    if not event then return false, "emit payload requires event" end
    local transient = payload.transient == true
    local data, err = M.encode_data(payload.data, transient)
    if err then return false, err end

    local head = json.encode({
      source = source,
      event = event,
      message = common.text_of(payload.message),
      player = common.text_of(payload.player),
      force = common.text_of(payload.force),
      surface = common.text_of(payload.surface)
    })
    write_json_line(string.format('{"tick":%d,"type":"custom",%s%s}', game.tick, head:sub(2, -2),
      data and ',"data":' .. data or ""), false, transient)
    return true
  end

  return { emit = emit }
end

return M

-- Runtime helper for normalizing and emitting telemetry notify events.

local common = require("runtime.common")
local encode_data = require("runtime.events.custom").encode_data

local M = {}

local VALID_NOTIFY_LEVELS = { info = true, warning = true, critical = true }

function M.new(opts)
  local write_json_line = assert(opts.write_json_line, "write_json_line is required")
  local escape_json_string = assert(opts.escape_json_string, "escape_json_string is required")
  local localised_fallback = assert(opts.localised_fallback, "localised_fallback is required")
  local safe_log = opts.safe_log or function() end
  local raise_event = opts.raise_event
  -- function(localised, data): true when finish(data, text) will be called later with the translation.
  local request_translation = opts.request_translation or function() return false end

  local function normalize_notify_level(raw_level)
    local level = string.lower(tostring(raw_level or "info"))
    if level == "warn" then level = "warning" end
    if level == "error" or level == "fatal" then level = "critical" end
    if VALID_NOTIFY_LEVELS[level] then
      return level
    end
    return "info"
  end

  local function normalize_notify_payload(payload, origin)
    local p = payload
    if type(p) ~= "table" then
      p = { message = payload }
    end

    local message = nil
    if p.message ~= nil then
      message = tostring(p.message)
    elseif p.text ~= nil then
      message = tostring(p.text)
    elseif p.message_localised then
      message = localised_fallback(p.message_localised)
    end
    if not message or message == "" then
      return nil, "notify payload requires message"
    end

    local function pick_text(...)
      local values = { ... }
      for i = 1, #values do
        local s = common.text_of(values[i])
        if s then return s end
      end
      return nil
    end

    local encoded_data, data_error = encode_data(p.data)
    if data_error then return nil, data_error end

    local data = {
      data = encoded_data and p.data,
      tick = (game and game.tick) or 0,
      source = pick_text(p.source, p.mod, p.producer) or "external",
      severity = normalize_notify_level(p.severity or p.level),
      message = message,
      origin = pick_text(origin, p.origin) or "unknown",
      player = pick_text(p.player, p.player_name),
      force = pick_text(p.force, p.force_name),
      surface = pick_text(p.surface, p.surface_name),
      category = pick_text(p.category),
      code = pick_text(p.code)
    }

    if type(p.tags) == "table" then
      data.tags = {}
      for _, raw_tag in pairs(p.tags) do
        local tag = tostring(raw_tag or "")
        if tag ~= "" then
          data.tags[#data.tags + 1] = tag
        end
      end
    end

    return data, nil
  end

  local function write_notify_telemetry_line(data)
    local parts = {
      string.format(
        '{"tick":%d,"type":"notify","source":"%s","severity":"%s","message":"%s","origin":"%s"',
        data.tick or ((game and game.tick) or 0),
        escape_json_string(data.source or "external"),
        escape_json_string(data.severity or "info"),
        escape_json_string(data.message or ""),
        escape_json_string(data.origin or "unknown")
      )
    }

    if data.player then
      parts[#parts + 1] = string.format(',"player":"%s"', escape_json_string(data.player))
    end
    if data.force then
      parts[#parts + 1] = string.format(',"force":"%s"', escape_json_string(data.force))
    end
    if data.surface then
      parts[#parts + 1] = string.format(',"surface":"%s"', escape_json_string(data.surface))
    end
    if data.category then
      parts[#parts + 1] = string.format(',"category":"%s"', escape_json_string(data.category))
    end
    if data.code then
      parts[#parts + 1] = string.format(',"code":"%s"', escape_json_string(data.code))
    end
    if data.tags and #data.tags > 0 then
      local tags = {}
      for i = 1, #data.tags do
        tags[#tags + 1] = '"' .. escape_json_string(data.tags[i]) .. '"'
      end
      parts[#parts + 1] = string.format(',"tags":[%s]', table.concat(tags, ","))
    end

    if data.data then
      parts[#parts + 1] = ',"data":' .. encode_data(data.data)
    end

    parts[#parts + 1] = "}"
    write_json_line(table.concat(parts, ""))
  end

  -- Second half of emit, for a localised message as soon as its translation is known (or not coming).
  local function finish(data, text)
    if text and text ~= "" then data.message = text end
    write_notify_telemetry_line(data)

    if raise_event then
      pcall(function()
        raise_event(data)
      end)
    end
  end

  local function emit(payload, origin)
    local data, err = normalize_notify_payload(payload, origin)
    if not data then
      safe_log({ "telemetry-mod.notify-invalid", tostring(err) })
      return false, err
    end

    local localised = type(payload) == "table" and payload.message_localised
    if not (localised and request_translation(localised, data)) then finish(data) end
    return true, nil
  end

  return {
    emit = emit,
    finish = finish
  }
end

return M

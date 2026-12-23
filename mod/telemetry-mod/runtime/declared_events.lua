-- Events that other mods declare in the data stage, without any runtime code: a `mod-data` prototype with
-- data_type "telemetry-mod-events" lists custom events and how to report them. See docs/for-mod-authors.md.
-- A declaration must never stop the game, so every report is guarded and an error is logged once.

local common = require("runtime.common")

local M = {}

M.DATA_TYPE = "telemetry-mod-events"

local ENGINE_FIELDS = { name = true, tick = true, mod_name = true }
local TYPES = { notify = true, custom = true }

--- "{field}" becomes the value of that event field.
local function fill(template, event)
  return (template:gsub("{([%w_%-]+)}", function(field) return common.text_of(event[field]) or "?" end))
end

local function owner_of(prototype)
  local ok, history = pcall(function() return prototypes.get_history("mod-data", prototype.name) end)
  return ok and history and history.created or prototype.name
end

local function check(rule)
  if type(rule) ~= "table" then return "must be a table" end
  if type(rule.event) ~= "string" then return "event is required" end
  if rule.type ~= nil and not TYPES[rule.type] then return "type must be notify or custom" end
  if rule.message ~= nil and type(rule.message) ~= "string" then return "message must be a string" end
  if rule.type == "notify" and not rule.message then return "notify requires message" end
  if rule.fields ~= nil and type(rule.fields) ~= "table" then return "fields must be a list" end
  if rule.message_localised ~= nil then
    if type(rule.message_localised) ~= "table" then return "message_localised must be a list" end
    for _, part in ipairs(rule.message_localised) do
      if type(part) ~= "string" then return "message_localised must be a locale key and strings" end
    end
  end
end

local function name_in(list, key)
  local object = key ~= nil and list[key]
  return object and object.name or nil
end

local function context(event)
  local force, surface = event.force, event.surface
  return {
    player = event.player_index and name_in(game.players, event.player_index) or common.text_of(event.player),
    force = type(force) == "number" and name_in(game.forces, force) or common.text_of(force),
    surface = event.surface_index and name_in(game.surfaces, event.surface_index) or common.text_of(surface)
  }
end

function M.new(opts)
  local notify = assert(opts.notify, "notify is required")
  local emit = assert(opts.emit, "emit is required")
  local read_setting = assert(opts.read_setting, "read_setting is required")
  local warning_log = assert(opts.warning_log, "warning_log is required")

  local listeners, warned = {}, {}

  local function report(source, rule, event)
    if read_setting("telemetry-integration-declared", true) ~= true then return end
    local data = {}
    if rule.fields then
      for _, field in ipairs(rule.fields) do data[field] = event[field] end
    else
      for field, value in pairs(event) do
        if not ENGINE_FIELDS[field] then data[field] = value end
      end
    end

    local payload = context(event)
    payload.source = source
    payload.data = next(data) and data or nil
    payload.message = rule.message and fill(rule.message, event)
    local ok, err
    if rule.type == "notify" then
      payload.severity = rule.severity
      payload.code = rule.code or rule.event
      if rule.message_localised then
        payload.message_localised = { rule.message_localised[1] }
        for index = 2, #rule.message_localised do
          payload.message_localised[index] = fill(rule.message_localised[index], event)
        end
      end
      ok, err = notify(payload, "declared")
    else
      payload.event = rule.code or rule.event
      ok, err = emit(payload)
    end
    if not ok then error(rule.event .. ": " .. tostring(err), 0) end
  end

  for name, prototype in pairs(prototypes.mod_data) do
    if prototype.data_type == M.DATA_TYPE then
      local source = type(prototype.data.source) == "string" and prototype.data.source or owner_of(prototype)
      local rules = prototype.data.events
      if type(rules) ~= "table" then
        warning_log("ignored: mod-data " .. name .. " has no list of events")
        rules = {}
      end
      for index, rule in ipairs(rules) do
        local problem = check(rule)
        if not problem and not prototypes.custom_event[rule.event] then problem = "there is no custom event " .. rule.event end
        if not problem then
          listeners[rule.event] = listeners[rule.event] or {}
          table.insert(listeners[rule.event], { source = source, rule = rule })
        else
          warning_log("ignored: mod-data " .. name .. ", event " .. index .. ": " .. problem)
        end
      end
    end
  end

  local function register()
    for name, list in pairs(listeners) do
      script.on_event(name, function(event)
        for _, listener in ipairs(list) do
          local source = listener.source
          local ok, err = pcall(report, source, listener.rule, event)
          if not ok and not warned[source] then
            warned[source] = true
            warning_log("declared event of " .. source .. " failed: " .. tostring(err))
          end
        end
      end)
    end
  end

  return { register = register }
end

return M

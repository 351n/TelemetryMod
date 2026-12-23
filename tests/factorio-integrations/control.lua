-- Drives the public API and the mods that send events; scripts/test_integrations.ps1 checks the telemetry that comes out.
local translation = require("__telemetry-mod__.runtime.translation_runtime")

local function expect(condition, message)
  if not condition then error("TELEMETRY_INTEGRATION failed: " .. message) end
end
local function telemetry(name, ...) return remote.call("telemetry_mod", name, ...) end

local function check_translations()
  local finished = {}
  local api = translation.new({
    is_localised = function(value) return type(value) == "table" end,
    localised_fallback = function() return "fallback" end
  })
  api.set_handlers({ finish_notify = function(data, text) finished[#finished + 1] = data.id .. ":" .. tostring(text) end })
  if #game.connected_players == 0 then
    expect(api.request_notify_translation({ "a.b" }, { id = "nobody" }) == false, "no translation without players")
  end
  storage.pending_notify_translations = {
    [1] = { data = { id = "done" }, request_tick = game.tick },
    [2] = { data = { id = "refused" }, request_tick = game.tick },
    [3] = { data = { id = "late" }, request_tick = game.tick - 601 },
    [4] = { data = { id = "waiting" }, request_tick = game.tick }
  }
  api.on_string_translated({ id = 1, translated = true, result = "Gotowe" })
  api.on_string_translated({ id = 2, translated = false, result = "x" })
  api.flush_stale_notify_translations()
  expect(table.concat(finished, " ") == "done:Gotowe refused:nil late:nil", "translations: " .. table.concat(finished, " "))
  expect(table_size(storage.pending_notify_translations) == 1, "a fresh request keeps waiting")
  storage.pending_notify_translations = nil
end

local function check_api()
  expect(telemetry("version") == 1, "version")
  local sent = telemetry("emit", {
    source = "api", event = "full", message = "tab\tquote\" zażółć", player = "Ala", force = game.forces.player, surface = game.surfaces[1],
    data = { list = { 1, 2.5, "x" }, nested = { ok = true }, empty = {}, nan = 0 / 0, infinite = 1 / 0, force = game.forces.enemy, big = 1e20, int = -3 }
  })
  expect(sent.ok, "emit: " .. tostring(sent.error))
  local bad = {
    "text", {}, { source = "api" }, { event = "x" }, { source = "api", event = "x", data = 5 },
    { source = "api", event = "x", data = { text = string.rep("x", 5000) } }
  }
  for index, payload in ipairs(bad) do
    local result = telemetry("emit", payload)
    expect(result.ok == false and type(result.error) == "string", "bad payload " .. index .. " is refused")
  end
  expect(telemetry("emit", { source = "api", event = "transient", transient = true, data = { text = string.rep("x", 5000) } }).ok, "transient")
  expect(telemetry("notify", { source = "api", message = "with data", code = "n1", data = { a = 1 } }).ok, "notify with data")
  expect(telemetry("notify", { source = "api", message = "plain text", message_localised = { "no.key" }, code = "n2" }).ok, "localised notify")
  expect(telemetry("notify", { source = "api", message_localised = { "only.key" }, code = "n3" }).ok, "localised notify without message")
  expect(not telemetry("notify", { source = "api", message = "x", data = 5 }).ok, "notify refuses bad data")
  script.raise_event("telemetry-example-rocket-launched", { number = 3, silo_surface = "nauvis", force = game.forces.player })
  script.raise_event("telemetry-test-plain", { amount = 7, other = "o", force = 1, surface_index = 1 })
end

local function build_platform(name, stop)
  local platform = game.forces.player.create_space_platform({ name = name, planet = "nauvis", starter_pack = "space-platform-starter-pack" })
  platform.apply_starter_pack()
  local tiles = {}
  for x = -10, 9 do for y = 5, 14 do tiles[#tiles + 1] = { name = "space-platform-foundation", position = { x, y } } end end
  platform.surface.set_tiles(tiles)
  for _, x in pairs({ -4, 4 }) do
    platform.surface.create_entity({ name = "thruster", position = { x, 12.5 }, direction = defines.direction.north, force = "player" })
  end
  platform.get_schedule().add_record({ station = stop, wait_conditions = { { type = "time", compare_type = "or", ticks = 60 } } })
  platform.paused = false
  return platform
end

local function start_kopernik()
  for _, planet in pairs({ "vulcanus", "gleba", "fulgora" }) do game.forces.player.unlock_space_location(planet) end
  storage.ship = build_platform('Ship "A"', "gleba")
  local index = storage.ship.index
  local function raise(name, fields)
    fields.force = 1
    script.raise_event("kopernik-" .. name, fields)
  end
  -- Rare events are raised here with the documented fields. Departure, arrival and windows below are real.
  raise("platforms-traded", { from = index, to = 999, items = { { name = "coal", quality = "normal", count = 40 }, { name = "iron-plate", quality = "normal", count = 2 } } })
  raise("hold-out-of-fuel", { platform = index, x = 0.123456, y = -1 })
  raise("hold-out-of-fuel", { platform = index, x = 0.2, y = -1 })
  raise("point-added", { point = "kopernik-point-1", x = 1, y = 2 })
  script.raise_event("kopernik-season-changed", { season = "winter", previous = "autumn", seconds = 100 })
  script.raise_event("kopernik-window-opened", { watch = "someone-else", from = "foreign", to = "gleba", percent = 25 })
end

local function keep_flying()
  local ship = storage.ship
  if not (ship and ship.valid and ship.hub) then return end
  ship.hub.destructible = false
  for _, thruster in pairs(ship.surface.find_entities_filtered({ name = "thruster" })) do
    thruster.destructible = false
    thruster.insert_fluid({ name = "thruster-fuel", amount = 500 })
    thruster.insert_fluid({ name = "thruster-oxidizer", amount = 500 })
  end
  ship.destroy_asteroid_chunks({})
end

local function start_first_of_his_name()
  local surface = game.surfaces[1]
  surface.request_to_generate_chunks({ 0, 0 }, 2)
  surface.force_generate_chunk_requests()
  for _, entity in pairs(surface.find_entities_filtered({ area = { { -30, -30 }, { 30, 30 } } })) do
    if entity.type ~= "character" then entity.destroy() end
  end
  local tiles = {}
  for x = -30, 29 do for y = -30, 29 do tiles[#tiles + 1] = { name = "grass-1", position = { x, y } } end end
  surface.set_tiles(tiles)
  local port = surface.create_entity({ name = "roboport", position = { 0, 0 }, force = "player" })
  port.energy = 1e9
  port.get_inventory(defines.inventory.roboport_robot).insert({ name = "construction-robot", count = 5 })
  surface.create_entity({ name = "passive-provider-chest", position = { 5, 0 }, force = "player" }).insert({ name = "steel-chest", count = 1 })
  surface.create_entity({ name = "entity-ghost", inner_name = "steel-chest", position = { 10, 0 }, force = "player" })
end

-- As docs/for-mod-authors.md shows it. The test loads a save, so this also proves the call in on_load.
local heard = {}
local function listen()
  script.on_event(telemetry("get_notify_event_id"), function(event)
    if event.source == "api" then heard[#heard + 1] = event.code .. (event.data and event.data.a or "") end
  end)
end
script.on_load(listen)

-- The intro of freeplay pauses a single-player game until somebody closes it.
script.on_init(function()
  listen()
  if remote.interfaces.freeplay then
    remote.call("freeplay", "set_skip_intro", true)
    remote.call("freeplay", "set_disable_crashsite", true)
  end
end)

-- AFK polls and evolution polls in 240 ticks after each change. The game starts with one second for both.
local afk, evolution, enabled = "telemetry-afk-interval-seconds", "telemetry-evolution-interval-seconds", "telemetry-evolution-enabled"
local timer_steps = {
  { expected = "4 4" },
  { set = { [evolution] = 2 }, expected = "4 2" },
  { set = { [evolution] = 1 }, expected = "4 4" },
  { set = { [enabled] = false }, expected = "4 0" },
  { set = { [enabled] = true }, expected = "4 4" },
  { set = { [afk] = 2 }, expected = "2 4" },
  { set = { [evolution] = 2 }, expected = "2 2" }
}
local function check_timers(tick)
  if tick % 240 ~= 30 then return end
  local index = (tick - 30) / 240
  local counts = remote.call("telemetry_test", "take_counts")
  if timer_steps[index] then
    expect(counts == timer_steps[index].expected, "timer step " .. index .. ": " .. counts .. ", expected " .. timer_steps[index].expected)
    if index == #timer_steps then log("TELEMETRY_INTEGRATION timers ok") end
  end
  for name, value in pairs(timer_steps[index + 1] and timer_steps[index + 1].set or {}) do remote.call("telemetry_test", "set", name, value) end
end

script.on_event(defines.events.on_tick, function(event)
  local tick = event.tick
  if tick == 1 then
    game.speed = 20
    check_translations()
    check_api()
    if script.active_mods.kopernik then start_kopernik() end
    if script.active_mods["first-of-his-name"] then start_first_of_his_name() end
    if script.active_mods.fattorio then
      local force = game.forces.player
      force.script_trigger_research(force.technologies["fattorio-awakening"])
    end
    log("TELEMETRY_INTEGRATION api ok")
  end
  if tick == 50 then expect(table.concat(heard, " ") == "n11 n2 n3", "listener: " .. table.concat(heard, " ")) end
  if remote.interfaces["telemetry_test"] then check_timers(tick) end
  if tick % 15 == 0 then keep_flying() end
  if tick == (script.active_mods.kopernik and 12000 or 1800) then log("TELEMETRY_INTEGRATION done") end
  if tick == 1500 and script.active_mods["first-of-his-name"] then
    local chest = game.surfaces[1].find_entities_filtered({ name = "steel-chest", position = { 10, 0 }, radius = 2 })[1]
    expect(chest, "the robots built the chest")
    chest.die("enemy")
  end
end)

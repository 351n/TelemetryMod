-- Way 1: only raise your own event, data.lua describes it for Telemetry Mod.
script.on_event(defines.events.on_rocket_launched, function(event)
  local silo = event.rocket_silo
  if not (silo and silo.valid) then return end
  storage.launched = (storage.launched or 0) + 1
  script.raise_event("telemetry-example-rocket-launched", {
    number = storage.launched,
    silo_surface = silo.surface.name,
    force = silo.force
  })
end)

-- Way 2: call. For values that belong to no event, here a sample every ten minutes.
script.on_nth_tick(10 * 60 * 60, function()
  if not remote.interfaces["telemetry_mod"] then return end
  remote.call("telemetry_mod", "emit", {
    source = script.mod_name,
    event = "rocket-count",
    data = { launched = storage.launched or 0 }
  })
end)

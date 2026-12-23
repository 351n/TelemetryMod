-- Way 1: declare. Your mod raises its own custom event, Telemetry Mod reads this prototype and reports the event.
-- Without Telemetry Mod the prototype has no effect, so no check is needed.
data:extend({
  { type = "custom-event", name = "telemetry-example-rocket-launched" },
  {
    type = "mod-data",
    name = "telemetry-example-telemetry",
    data_type = "telemetry-mod-events",
    data = {
      events = {
        {
          event = "telemetry-example-rocket-launched",
          type = "notify",
          message = "Rocket {number} launched from {silo_surface}",
          message_localised = { "telemetry-example.rocket-launched", "{number}", "{silo_surface}" },
          code = "rocket-launched"
        }
      }
    }
  }
})

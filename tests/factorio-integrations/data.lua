-- Contracts with mistakes: they have to be ignored with a log line, never stop the game.
data:extend({
  { type = "custom-event", name = "telemetry-test-plain" },
  {
    type = "mod-data",
    name = "telemetry-test-contract",
    data_type = "telemetry-mod-events",
    data = {
      source = "contract-test",
      events = {
        { event = "telemetry-test-plain", fields = { "amount", "missing" }, code = "plain" },
        { event = "telemetry-test-plain" },
        { event = "telemetry-test-nowhere" },
        { event = "telemetry-test-plain", type = "notify" },
        { type = "custom" }
      }
    }
  },
  { type = "mod-data", name = "telemetry-test-empty", data_type = "telemetry-mod-events", data = {} }
})

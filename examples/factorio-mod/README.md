# Example: events of your own Factorio mod

A small mod that reports every rocket launch through Telemetry Mod. Copy what you need into your mod.

- `data.lua` declares a custom event for Telemetry Mod. The mod only raises the event, it never calls Telemetry Mod.
- `control.lua` also calls the remote interface, for a sample that belongs to no event.

To try it, copy this folder as `telemetry-example` into the `mods` directory of Factorio, next to Telemetry Mod 0.4.0 or later. All options: [Telemetry Mod for authors of other mods](../../docs/for-mod-authors.md).

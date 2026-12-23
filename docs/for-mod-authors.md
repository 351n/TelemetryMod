# Telemetry Mod for authors of other mods

Telemetry Mod carries events of a running game to files, programs, Discord or OBS. This page shows how your mod can use it. You need version 0.4.0 or later. A ready-to-copy mod is in [examples/factorio-mod](../examples/factorio-mod).

A dependency is not needed. If you want one, use `"(?) telemetry-mod >= 0.4.0"`; Telemetry Mod depends on no other mod, so this cannot become a loop.

| You want | Use |
|---|---|
| to report a custom event your mod already raises | [declare it](#declare-events-without-runtime-code), no runtime code |
| to tell people something | [`notify`](#notify-a-message-for-people) |
| to give data to programs, such as overlays or dashboards | [`emit`](#emit-data-for-programs) |
| to react to messages of any mod inside the game | [`get_notify_event_id`](#listen-inside-the-game) |

## Declare events without runtime code

In `data.lua`, next to your `custom-event`:

```lua
data:extend({
  { type = "custom-event", name = "my-mod-boss-died" },
  {
    type = "mod-data",
    name = "my-mod-telemetry",
    data_type = "telemetry-mod-events",
    data = {
      events = {
        {
          event = "my-mod-boss-died",
          type = "notify",
          severity = "warning",
          message = "Boss {boss} died after {minutes} min",
          message_localised = { "my-mod.boss-died", "{boss}", "{minutes}" },
          code = "boss-died"
        },
        { event = "my-mod-wave-started", fields = { "wave", "size" } }
      }
    }
  }
})
```

Then raise the event as usual: `script.raise_event("my-mod-boss-died", { boss = "Hydra", minutes = 12, force = force })`. Without Telemetry Mod the prototype does nothing.

| Field | Meaning |
|---|---|
| `event` | name of a `custom-event` prototype, required |
| `type` | `custom` (default) or `notify` |
| `message` | English text, `{field}` is replaced by that field of the event. Required for `notify` |
| `message_localised` | locale key and its parameters as strings, also with `{field}`. Only for `notify` |
| `severity` | `info` (default), `warning` or `critical`. Only for `notify` |
| `code` | stable name in the output, by default the name of the event |
| `fields` | the event fields that go into `data`. By default all |

- `source` in the output is the name of your mod. Set `data.source` to change it.
- `player_index` or `player`, `force`, and `surface_index` or `surface` of the event also fill the fields `player`, `force` and `surface`. Indices, names and game objects all work.
- A wrong declaration never stops the game. It is left out, and the log says why: search for `[telemetry-mod] ignored`.
- Players can turn all declared events off with a map setting.

## Remote interface

```lua
if remote.interfaces["telemetry_mod"] then
  remote.call("telemetry_mod", "emit", { source = script.mod_name, event = "wave-started", data = { wave = 5 } })
end
```

`notify` and `emit` return `{ ok = true }`, or `{ ok = false, error = "..." }` for a wrong payload. They raise no error. `version()` returns 1 and is raised only when a function changes in a way that breaks callers. New functions and fields do not change it, so check for them with `remote.interfaces["telemetry_mod"].emit`.

As with every remote call, do not call from the main chunk of `control.lua` or from `on_load`.

### `notify`: a message for people

The Discord examples post it, the OBS example can show it.

| Field | Meaning |
|---|---|
| `message` | text, required unless `message_localised` is given |
| `message_localised` | localised string. A connected player translates it; without players, or after 10 seconds, `message` is used, so give both |
| `source` | name of your mod |
| `severity` | `info`, `warning`, `critical` |
| `code`, `category`, `tags` | stable names that programs can filter by |
| `player`, `force`, `surface` | name or game object |
| `data` | table with structured values, see below |

With `message_localised` and a connected player the event is written a moment later, with the tick of the call.

### `emit`: data for programs

| Field | Meaning |
|---|---|
| `source` | name of your mod, required |
| `event` | stable name of the event, required |
| `data` | table with structured values |
| `message`, `player`, `force`, `surface` | as above, optional |
| `transient` | `true`: only sent over UDP, never kept for JSONL and RCON. For values that are soon outdated, such as positions |

### `data`

- Strings, numbers, booleans and nested tables (up to 8 levels) become JSON. A list has to be without gaps. Game objects become their name. Functions, `nan` and infinity are left out.
- At most 4 KiB, 32 KiB with `transient`. A larger table is refused.
- The buffer is shared by all mods (50 KB by default) and JSONL rewrites its file on every event. Report changes, not every tick, and use `transient` for samples.

## Output

```jsonl
{"tick":1200,"type":"notify","source":"my-mod","severity":"warning","message":"Boss Hydra died after 12 min","origin":"declared","force":"player","code":"boss-died","data":{"boss":"Hydra","force":"player","minutes":12}}
{"tick":1300,"type":"custom","event":"wave-started","source":"my-mod","data":{"size":40,"wave":5}}
```

`origin` of a `notify` event is `remote`, `declared` or `speaker`. The order of the fields is not fixed. Programs should ignore fields and `type` values they do not know.

## Listen inside the game

```lua
local function listen()
  if remote.interfaces["telemetry_mod"] then
    script.on_event(remote.call("telemetry_mod", "get_notify_event_id"), function(event)
      -- event.source, event.severity, event.message, event.code, event.data, ...
    end)
  end
end
script.on_init(listen)
script.on_load(listen)
```

This is the one call that is allowed in `on_load`, because it only returns a number. Do not answer a notification of your own with another one.

## Mods that send events

The integration belongs to the mod that knows the events. These are larger examples of the remote interface:

- **Kopernik**, from 0.23.0 on (`source` `kopernik`): transfer windows, journeys of platforms, trade and seasons, and a live layout for overlays. The events and their fields are in the guide of Kopernik for mod authors, chapter "Telemetry Mod".
- **First of His Name**, from 0.7.0 on (`source` `first-of-his-name`): `notify` with the `code` `first-built`, `first-destroyed` or `first-lost`.
- **FATtorio** needs no integration: its discoveries are technologies, so they arrive as ordinary `research` events with names that start with `fattorio-`. FATtorio 0.8.1 is made for Factorio 2.0; this was checked with a copy marked for 2.1.

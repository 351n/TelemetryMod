# Mod Portal listing — Telemetry Mod 0.4.0

Copy for the Factorio Mod Portal. Keep it outside `telemetry-mod/`, it is not part of the package. Paste the text inside each block.

## Title

Telemetry Mod

## Summary

```text
Sends what happens in your game to Discord, OBS or your own tools: players, deaths, research, evolution, speaker alerts and events of other mods. JSON over file, UDP or RCON.
```

## Description

```markdown
**Let the world outside Factorio know what happens inside it.**

Telemetry Mod reports events of a running game or server as JSON. Use it to post to Discord when a friend joins, switch an OBS scene when you go AFK, or feed your own dashboard. It adds no items, recipes or technologies.

The mod delivers the events. A separate program receives them: take one of the [ready-made examples](https://github.com/351n/TelemetryMod/tree/main/examples) for Discord and OBS, or write your own.

## What it reports

- **Players:** joining, leaving, desyncs, AFK time and deaths with their cause and position.
- **Research:** every finished technology.
- **Evolution:** changes of the evolution factor, and the moments when new enemy types may appear.
- **Programmable speakers:** alerts of the speakers you choose. "Iron buffer low" can reach your phone through Discord.
- **Other mods:** any event a mod wants to share.

## Three ways to receive events

| Output | How it works | Good for |
|---|---|---|
| **File** (on by default) | recent events in `script-output/telemetry.jsonl`, one JSON object per line | hosted servers with file access, logs |
| **UDP** | every event at once, to a program on the same computer | OBS, stream overlays, live dashboards |
| **RCON** | recent events on request, with `/telemetry-export [limit]` | server tools and bots |

Turn each output on or off in the map settings, even during a game. You can use all three together.

## Quick start

1. Install the mod and load your game. The file output works right away.
2. Pick an [example](https://github.com/351n/TelemetryMod/tree/main/examples) and follow its instructions. The examples need Node.js 20 or newer.
3. For UDP, turn on *Send telemetry over localhost UDP* in the map settings and start Factorio with `--enable-lua-udp=34198`. Your program listens on port `34199`.

**To report a speaker:** turn on *Programmable speaker signal telemetry* in the map settings, open the speaker, and tick *Send telemetry from this speaker*. The speaker also needs *Show alert* and a circuit condition.

## For mod authors

Your mod can report its own events with a single `mod-data` prototype. You need no dependency and no runtime check: without Telemetry Mod the prototype does nothing. There is also a remote interface for messages and structured data.

Start with the [guide](https://github.com/351n/TelemetryMod/blob/main/docs/for-mod-authors.md) and the [example mod](https://github.com/351n/TelemetryMod/tree/main/examples/factorio-mod).

[First of His Name](https://mods.factorio.com/mod/first-of-his-name) 0.7.0 and newer already does this: it reports every new First, and the end of one.

## Good to know

- **Privacy:** the mod itself sends nothing over the internet. It writes a local file, sends UDP to the same computer, and answers RCON. The data includes player names and death positions, so take care where your program forwards it.
- **Limits:** by default the file keeps the last 24 hours, up to 50 KB. Older events are removed. UDP does not repeat lost messages.
- **Multiplayer:** the settings apply to the whole map. An administrator changes them.
- **Compatibility:** Factorio 2.1, tested on 2.1.28. Space Age is not required. For Factorio 2.0.76 and later 2.0 versions use Telemetry Mod 0.2.0.
- **Languages:** English and Polish.
- **AI disclosure:** this mod and its documentation were made with the help of AI tools.

Found a problem or have an idea? [Open an issue on GitHub](https://github.com/351n/TelemetryMod/issues).
```

## FAQ

```markdown
### AI slop?

Totally. I probably wrote about three lines of code myself.

### Does it work?

Mostly, yes. Automated tests cover the three outputs, save and load, setting changes, the packaged ZIP, events of other mods, and the Discord and OBS examples against local test services. It is still a personal project and there are likely rough edges.

### What is it for?

Whatever you can build around game events. I started it because I wanted Discord notifications when I joined a server, without messaging friends myself.

### Do I get Discord messages just by installing it?

No. The mod only provides the events. You also need a program that forwards them. The [examples](https://github.com/351n/TelemetryMod/tree/main/examples) contain Discord bridges for all three outputs and a bridge for OBS. The Discord bridges currently write their messages in Polish; the texts are in `discord-shared/relay.js`.

### Why not just use RCON?

You can, it is one of the outputs. The file is the default because some hosts give you access to files but not to RCON. UDP suits programs that must react at once, such as OBS.

### Does it work in single-player?

Yes. UDP in single-player needs version 0.4.0 or newer.

### UDP does not send anything. Why?

Check that Factorio was started with `--enable-lua-udp=34198`, that the UDP output is on in the map settings, and that your program runs on the same computer and listens on port 34199. Only one program can use that port at a time.

### I updated to 0.4.0 and my Discord bridge posts unknown events

Update the bridge together with the mod. Version 0.4.0 added the event type `custom`, which older bridges do not know.
```

## Other fields

- Category: Utilities
- License: The Unlicense
- Source: <https://github.com/351n/TelemetryMod>
- Thumbnail: `telemetry-mod/thumbnail.png`

## Gallery

Upload the images from `portal/` in this order:

1. `1-factory-to-json.jpg`: a factory and the events it sent
2. `2-speaker.jpg`: a programmable speaker with telemetry turned on
3. `3-outputs.jpg`: the three outputs
4. `4-for-mod-authors.jpg`: a declared event and its result

The game pictures are real screenshots of Factorio 2.1.28 and the JSON is real output of the mod, from a scene built for this purpose.

## Before publishing

- Push the repository first. The links to the guide and the example mod do not work until then.
- Publish First of His Name 0.7.0 together with this version, or remove its paragraph.
- Kopernik and FATtorio are not on the portal yet. When they are, add them to "For mod authors": Kopernik 0.23.0 and newer reports transfer windows, arrivals, trade and platforms out of fuel; FATtorio discoveries arrive as research.
- Upload `dist/telemetry-mod_<version>.zip` created by `mod/pack-mod.ps1` and check that its version matches `telemetry-mod/info.json`.
- Follow [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md).

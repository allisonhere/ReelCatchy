# Reel Catchy

A fishing assistant for World of Warcraft, built for WoW Forever (interface 16001).

## Features

- Double-click casting, with optional lures, quest-fish opening and auto loot.
- A fishing mode that boosts sound if you like and restores your settings afterwards.
- A catch database by zone and subzone, with a locations browser and an on-screen watcher.
- Fishing pools remembered and shown on the world map and minimap.
- Session statistics, a dashboard, a journal with a catch map, and four cast timers.
- Gear sets with a paperdoll editor, and a single-outfit editor with a 3D preview; game
  equipment sets and Outfitter also work.
- Pages hosted in Tempus UI when it is installed, following its accent colour.
- One-time import of the previous version's records, statistics and settings.
- A fishing macro with a key binding, a contest helper and quest-fish alerts.

## Commands

`/catchy` or `/ca` opens the window. `/ca help` lists every command.

## Layout

| Folder | Contents |
|---|---|
| `Core` | events, messages, commands, options |
| `Game` | client API access, maps, skill, tackle |
| `Fishing` | fishing mode, casting, planner, macro, loot |
| `Records` | catches, catch spots, pools, statistics |
| `Gear` | gear switching |
| `Extras` | companions, PvP, contest, quests |
| `UI` | window, pages and on-screen panels |
| `tests` | Lua 5.1 tests against a mock client (not deployed) |

## Development

    for t in tests/*-test.lua; do lua5.1 "$t"; done

Deploy only with `tools/deploy-forever.sh`. See `AGENTS.md` for the safety rules and
`QUESTIONS.md` for what still needs an answer or an in-game check.

## Third-party material

No third-party code libraries are shipped. The interface font is Inter, under the SIL
Open Font License (`media/fonts/Inter-LICENSE.txt`).

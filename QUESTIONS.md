# Open questions and unverified behaviour

Nothing in this build has been run in game. The tests use a mock client.

## Decisions made

| # | Topic | Answer | What was done |
|---|---|---|---|
| 1 | Outfit editor | Yes | Built: `Gear/Outfit.lua`, "Outfit Editor" page, including combat weapon swap (off by default). |
| 2 | Retail features | Drop | Removed, with the bobber toy picker and raft distance. |
| 3 | PvP off while fishing | Yes | Built, off by default, under Fishing Fun. |
| 4 | Tempus | `~/Projects/Tempus/` | Pages are hosted there and its accent is followed live. |
| 5 | Data import | (blank) | Built from the saved variable files the game wrote. |
| 6 | Libraries | Up to you | None shipped; our own minimap button stays. |
| 7 | Release details | (blank) | Version 2.0.0 and "allie" kept. **CurseForge project ID still needed** before `--release`. |
| 8 | Outfitter | (blank) | Unchanged: toggles an existing outfit named after the Fishing spell. |

## Still open

- CurseForge project ID.
- Old settings not imported because their meaning cannot be told from the saved files:
  `CastTimerTransparency`, `CastTimerRadial`, `FishingPetBuddies`, `BackgroundSounds`.
  Check the timer opacity and companion pet after the swap.
- The old saved outfit: every sample was empty, so its layout is unknown.
- PvP: the client marks `C_PvP.SetPVP` as restricted. If the game blocks it outside a key
  press, the option cannot work.
- The quest-fish toasts refer to what looks like newer content (items
  202072-202074, 200080-200084). The specs do not mark them retail, so they stay.

## Game data that is estimated or missing

| Item | State |
|---|---|
| Zone skill requirements (`Game/Skill.lua`) | community figures from memory |
| Catches per skill point (`Game/Skill.lua`) | rough estimate |
| Lure and hat bonuses, required skill (`Game/Tackle.lua`) | from memory |
| "Missed fish" junk item IDs (`Records/Catches.lua`) | **empty**; only the "fish got away" message counts |
| Coin icon file IDs | from memory |
| Fishing spell rank IDs | from memory |
| Quest-fish quest pairs 70794-70803 | pairing assumed, as spec 06 warns |

## In-game checklist

1. Load with no Lua errors; `/ca`, every page, `/ca settingscheck`.
2. **Double-click casting** (the riskiest part): casts on the second click, the camera
   button behaves normally afterwards, modifiers work, nothing happens in combat.
3. A lure goes onto the pole (item use followed by the weapon slot), then the next click
   casts. Check whether the pole is in the main hand or the fishing tool slot.
4. Catches appear in the watcher and Locations; auto loot; ordinary loot is ignored.
5. Recasting does not end fishing mode or count as interrupted.
6. Walking and idling end fishing; sound and click-to-move are restored, also after
   `/reload` while fishing.
7. Pool names are learned; pins sit on the pool; radar directions are right with and
   without a rotating minimap.
8. Fishing skill and bonus read correctly; fishing bonuses parse from tooltips.
9. Key binding creates the macro and fires it.
10. Gear sets equip and restore, including the off hand after a two-handed pole.
11. Cast timer art, dashboard, journal chart and catch map layout.
12. Imported data: Locations, pools, catch map, journal totals and dashboard position match
    what the old version showed.
13. Outfit editor: drag items, 3D preview, swap there and back, bag space refusal.
14. Tempus: the Catchy section appears, pages lay out cleanly, the selected entry scrolls
    into view, accent changes apply, and turning the plugin off opens our own window.
15. PvP option turns the flag off and on again with no "action blocked" message.

## Bobber icon: removed

The Fishing Icons feature was removed at the owner's request. The gear that mattered was
the mouse pointer: a test that set the pointer every frame only flashed before the game
restored its own. The marker icons remain in `media/`, unused.

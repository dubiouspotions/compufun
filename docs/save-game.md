# The save game

The game keeps one **checkpoint**: the state at the start of the last day that began. A refresh, a
closed tab or a freeze loses at most part of one day. The code is `Godot/save_game.gd` (`SaveGame`).

## How it works

- **Main writes the checkpoint as each day starts** (`Game.day_started`), in the morning before the
  shop opens. Nobody walks, talks or calls then, so the state is safe to restore.
- **The file is `user://compufun_save.res`.** On the web, Godot keeps `user://` in the browser's
  IndexedDB, so the checkpoint survives a refresh and a closed tab, also in itch.io's iframe. Every
  Godot game on itch.io shares one `user://` there, so the name is the game's own. The write goes
  to `compufun_save.new.res`, reads it back, then renames it over the checkpoint. A failed write
  keeps the last good checkpoint, and Main shows a box that says so.
- **The loading screen asks.** While a checkpoint is there, it shows **Continue (day N)** and **New
  game** under the logo, and the game waits. Continue puts the checkpoint into `Game`, and Main does
  not start day 1 (`Main.resumed`). New game starts day 1, and day 1's checkpoint replaces the old one.
- **A checkpoint that doesn't load** shows why on the loading screen, and only New game stays. This
  happens when the file is broken, has an older `SaveGame.VERSION`, or names an errand or a customer
  that the story no longer has (`Game.restore()` refuses it).

## What it holds

| Part | Where |
| --- | --- |
| The day, the flags, the conversations that played, the jobs on the counter with their parts and repair, the hand, the trash, the printout, the CompuFunDB search | `Game.snapshot()`, in `SaveGame.state` |
| Whether each job's running copy already has its problem's break | `"broken"` on each job in `SaveGame.state`; `Game.restore()` takes it |
| Each computer's running copy: its files, settings, programs and mail | `SaveGame.setups` and `new_part_setups`, by the customer's resource path. Godot's `ResourceSaver` writes every `@export` field |
| The fields of a running copy that have no `@export` (the Recycle Bin's origins, Start > Documents, the setup patches it has, the floppy in A:, the defrag run, the prank's screenshot, where the desktop showed an icon) | `SaveGame.runtime`, which `SaveGame.RUNTIME_FIELDS` lists |

The file saves each resource once. A file on drive C that Start > Documents also names loads as one
file, as it was.

**Not held:** what lives only in a scene. That is the open windows, the text that the player did not
save, the background tasks (the StartUp folder starts them again at boot), and everything that
happened after the morning.

## When you add state

`tests/test_save_game.gd` fails until each new field says how the save keeps it.

| You add | Do this |
| --- | --- |
| A field on `Game` or `Job` | Add it to `SaveGame.GAME_FIELDS` or `JOB_FIELDS`: `"snapshot"` when `snapshot()` and `restore()` hold it (add it there), `"save"` when `SaveGame` holds it, or why a session starts it afresh |
| An `@export` field on `Win95Setup`, `Win95File` or `Email` | Nothing: the file holds it |
| A field without `@export` on one of them | Add it to `SaveGame.RUNTIME_FIELDS`, to `_runtime_of()` and `_restore_runtime()`, and to the round trip in `test_save_game.gd` |
| A new resource type inside a running copy | Add its script to `SaveGame.RUNTIME_FIELDS` and to the list in `test_save_game.gd` |
| State that lives only in a scene and must survive a refresh | Move it into `Game` or the running copy. A scene draws itself from that state |
| A change after which an older checkpoint can't load (a renamed key, a field with a new meaning) | Raise `SaveGame.VERSION`. Players lose their checkpoint, and the loading screen says why |

The week bot (`test_week_bot.gd`) reads each morning's checkpoint back and compares it with the
state and the running copies of the real week.

# Places from Studio

`PlayerArena.rbxl` is an untouched copy of the PlayerArena place as saved from Studio
(SHA-256 `c0b97250…f7765a`, saved 2026-12-13). Treat it as the master: tools read it, nothing writes to it.

`PlayerArena/` is the same place as text, for reading and editing from anywhere:

| Path | What it is |
|---|---|
| `scripts/` | All 47 scripts, one file each, in the place's own folder layout. `.server.luau` = Script, `.client.luau` = LocalScript, `.luau` = ModuleScript. |
| `tree.txt` | An outline of all 12,176 instances: name, class, attributes and tags (not part positions or sizes). |
| `REPORT.md` | What the place contains: maps, characters, tools, lighting, and what each script uses. |
| `manifest.json` | Which file belongs to which script; used by the tool below. |

## Edit away from the PC, open on the PC

1. Edit files in `PlayerArena/scripts/` (from your phone, through a Claude session, or on GitHub).
2. Build a new place with the edits, leaving the master alone:

   ```sh
   lune run tools/place_sync pack places/PlayerArena.rbxl places/PlayerArena places/PlayerArena_edited.rbxl
   ```
3. On the PC, open `PlayerArena_edited.rbxl` in Studio, check it, then publish it over your game
   (or copy the changed scripts across by hand).

When you change the place in Studio, save a fresh copy over `PlayerArena.rbxl` and re-extract:

```sh
lune run tools/place_sync extract places/PlayerArena.rbxl places/PlayerArena
```

Limits: only script sources go back in. To move parts, change properties or add new scripts, use
Studio, or ask Claude to write a Lune script that edits the copy. Settings kept on Roblox's servers
(game settings, DataStore data, uploaded assets) are not in the file.

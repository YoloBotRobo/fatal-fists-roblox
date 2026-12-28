# Fatal Fists — Sunset Showdown (Roblox)

Roblox Studio version, ready for **Script Sync**.

- `StarterPlayerScripts/FatalFists.client.luau` — the whole game: one LocalScript.
- `tools/Start-FatalFistsSync.bat` — Windows launcher for the auto-update script.
- `tools/Update-FatalFists.ps1` — checks this repository every 5 seconds and saves the latest
  `FatalFists.client.luau` into `Documents\FatalFists\StarterPlayerScripts\`.

## Auto update on Windows

1. Put your synced `FatalFists` folder at `Documents\FatalFists` (so the file sits at
   `Documents\FatalFists\StarterPlayerScripts\FatalFists.client.luau`).
   If the folder is somewhere else, move it there and point Script Sync to it once
   (right-click StarterPlayerScripts → Script Sync → Sync to → pick `Documents\FatalFists`).
2. Download `tools/Start-FatalFistsSync.bat` from this repository (open the file → Download raw file).
3. Double-click `Start-FatalFistsSync.bat` and keep its window open while you work.
   Windows may show a warning for files from the internet: click **More info → Run anyway**.
4. When the game file changes in this repository, the window prints
   `Updated FatalFists.client.luau`. Script Sync then updates Studio by itself.

Stop the script: close its window or press Ctrl+C.

## Manual download (no script)

Open `StarterPlayerScripts/FatalFists.client.luau` on GitHub, click **Download raw file**,
and save it over `FatalFists\StarterPlayerScripts\FatalFists.client.luau`.

## Images

Upload the 17 images from `upload-images` in the zip to Roblox, then put their IDs in the
`IMAGE_IDS` table at the top of `FatalFists.client.luau`.

| Action | Player 1 (Blaze) | Player 2 (Volt) |
| --- | --- | --- |
| Move | A / D | ← / → |
| Jump | W | ↑ |
| Crouch | S | ↓ |
| Punch | F | J |
| Kick | G | K |
| Special | H | L |

Hold **back** to block. Kick in the air for an air kick. First to 2 rounds wins.

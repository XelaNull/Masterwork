# Domesday

A scenario atelier for Manor Lords: open any save, survey it, reshape it, and write it back as a new slot.

## Start

Double-click **Start Save Editor.cmd**. A small console window opens and your browser goes to http://localhost:8765.
Close the console window to stop. Nothing is installed; the program is built from the sources in `src` with the
C# compiler that ships with Windows (`build.cmd`).

Options: `Domesday.exe --port 9000 --saves "D:\other\SaveGames" --no-browser`

## What is in the folder

| Path | What |
|---|---|
| `src\` | The program: save parser, world model, soil and terrain tools, generator, local web server |
| `web\` | The interface |
| `lib\` | A private copy of the Oodle runtime, found in your Steam library on first run. Manor Lords saves are Oodle-compressed |
| `data\schema_main.txt` | The field guide: every property found in the surveyed saves |
| `data\labels.json` | Your names for crop layers, goods and buildings |
| `data\journals\` | A change log for every save Domesday writes |
| `backups\` | Copies of any slot Domesday overwrote |

## How writing is kept safe

- Saves are read into a lossless model: a file that is opened and written without changes comes out byte-identical.
- A write goes to a new slot unless you tick "overwrite", and an overwritten slot is backed up first.
- Before anything is written, the new file is re-read and compared, both before and after compression.
- The server listens on this computer only and refuses requests from other web pages.

## Known limits

- Region borders are estimated from region centres; the save does not store them.
- Terrain height is estimated from positions stored in the save (people, paths, buildings). Ponds moved far from any
  known position may sit a little high or low.
- Goods and buildings are stored as numbers. Only some have names so far; add your own under "Names for numbers".
- Which soil layer is which crop is inferred, not confirmed. Check one against the in-game overlay and rename them.
- The Foundry reshapes saves the game has written. A map needs one save before it can be used as a mould.
- Changing the start region (moving your camp to another region) is not supported yet.
- The game keeps one hunting and one fishing reserve for each settled region, and writes it only once, on the day the
  region is settled (90% of a herd, 70% of a pond). When you make a herd or pond rich or normal, resize, add, copy,
  move or delete it, Domesday moves that number along as long as it is still the game's default. A number that differs
  is left alone, because Domesday cannot tell one you chose in the game from one an older edit left behind. The
  region's and the resource's panel show it, with a button that sets it to the game's default.

## Command line

```
Domesday.exe roundtrip <file.sav> [...]     parse and rewrite each file in memory and report whether it is identical
Domesday.exe schema <out.txt> <file.sav>... write a property survey of the given saves
```

# Silas's Pokédex

A Pokédex-style binder for cataloguing Pokémon TCG cards. Built with Godot 4 and GDScript.

## Run it
1. In the Godot Project Manager, choose **Import**, then pick `project.godot` in this folder.
2. Press **Play** (F5).

## Tabs
- **MY CARDS**: everything in the binder. Search, filter by kind or type, change quantities with + and −, and delete cards. Cards marked `?` were added by name only. Select one and press **FIND PRINTING** to match it to the exact card.
- **ADD CARDS**: type a name and press **SEARCH**. Click the picture that matches your card, set the quantity, then press **ADD TO BINDER**. The paste box at the bottom takes a whole typed list, one card per line.
- **WANT LIST**: the shopping list. Each card checks itself off once you own enough copies. Double-click a row to search for that card.

## Where things are saved
- When run from the editor, data goes to `data/` in this folder: `collection.json`, `wants.json`, a backup copy, and every pasted list in `data/imports/`.
- A Windows export saves to Godot's user folder instead.
- Run logs go to `logs/`.
- Card details and pictures come from the free TCGdex database (api.tcgdex.net). Pictures are cached after the first time they load.

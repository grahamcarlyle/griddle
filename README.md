<p align="center">
  <img src="griddle.png" width="128" alt="Griddle app icon">
</p>

<h1 align="center">Griddle</h1>

<p align="center">
  Tile your macOS windows with just the keyboard.<br>
  Tap your modifier keys, see a grid, pick a cell.
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="screenshots/readme.png">
    <img src="screenshots/window-tiling.png" width="720" alt="Griddle showing a grid over the desktop, then snapping the window into the cell for the key pressed">
  </picture>
</p>

Griddle is a menu-bar app that snaps the focused window into a grid using only the keyboard. An overlay (the HUD) shows the grid, so you can see where a window will land. It's inspired by [GNOME Tactile](https://extensions.gnome.org/extension/4548/tactile/).

See the **[visual guide](docs/features.md)** for animated demos.

## Install

Requires an Apple Silicon Mac running macOS 13 (Ventura) or later.

```sh
brew install --cask grahamcarlyle/tap/griddle
```

Or [download the latest release](https://github.com/grahamcarlyle/griddle/releases/latest), unzip it, and run `./install.sh`.

Open Griddle and allow it in **System Settings → Privacy & Security → Accessibility** when asked, then click **Check Again**.

## Use

These examples use the default modifiers, Control+Option, and the 2×2 layout.

**Move a window straight away:** hold Control+Option and press a cell's key. The keys match the grid's shape:

| | Left | Right |
|---|---|---|
| **Top** | Q | W |
| **Bottom** | A | S |

**Use the overlay:** tap Control+Option to show it, then:

| Press | To |
|---|---|
| Two cell keys | Stretch the window across those cells, e.g. Q then S to fill the screen |
| The same key twice | Use just that cell |
| Arrow keys and Enter | Choose the first cell, press Enter, extend the selection, press Enter again |
| Shift+arrow | Resize the selected columns or rows (Shift+0 resets them). Saved when you place the window |
| Control+Option+Space | Switch to the next layout. Add Shift for the previous one |
| Escape | Close the overlay |

Bigger grids use more of the keyboard: Q to Y, A to H and Z to N. With four rows, or more than nine cells if you use number keys, some cells need two key presses, which the overlay shows.

**Fit around other windows:** switch to the **Window Edges** layout. Its grid lines up with the windows you can see, so you can drop a window into the gap between them.

## Settings

Click the menu-bar icon to:

- Add, rename and adjust layouts, up to 6 columns × 4 rows
- Give each screen its own layout
- Change the modifiers, the layout-switching key, and whether cells use letters or numbers
- Choose an overlay theme
- Launch Griddle at login

Settings are saved in `~/.config/griddle/config.json`. If that file can't be read, Griddle starts with the defaults and keeps a copy of yours as `config.invalid.json`.

## Building from source

Requires Swift, which [mise](https://mise.jdx.dev/) can install for you.

```bash
./build.sh                       # Build .build/Griddle.app
./install.sh                     # Install it to /Applications
open /Applications/Griddle.app
```

By default, macOS asks for Accessibility permission again after every rebuild. To avoid that, open **Keychain Access → Certificate Assistant → Create a Certificate…** and create a self-signed **Code Signing** certificate named `Griddle Dev`. `build.sh` will then sign with it. To use another name, set `GRIDDLE_SIGN_IDENTITY`.

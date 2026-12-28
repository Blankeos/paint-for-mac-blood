<img src="art/icon.svg" width="96" alt="">

# Paint for Mac Blood

[Paint for Mac](https://github.com/Blankeos/paint-for-mac), a small classic paint app with layers, rebuilt without a web view. The original is SolidJS in a Tauri window. This one is written in [Blood](https://github.com/anomalyco/blood) and draws its whole interface with Metal: the same look, the same icons, the same shortcuts.

![A house, a tree and the sun painted on four layers, with the ribbon above and the layers at the side](docs/screenshot.png)

## Against the original

Both release builds, on an Apple M6. Medians of three runs.

| | Original | This app |
| --- | ---: | ---: |
| App, zipped | 2.3 MB | **1.8 MB** |
| Opening until ready | 274 ms | **193 ms** |
| Memory, just opened | 95 MB | **80 MB** |
| Memory, 3,000 × 2,000 with four layers | 361 MB | **274 MB** |
| Brush stroke, large canvas | 73.9 ms | **4.2 ms** |
| Fill, large canvas | 213 ms | **46 ms** |
| Undo, large canvas | 174 ms | **37 ms** |
| Turning the picture, large canvas | 281 ms | **72 ms** |
| Exporting a PNG, large canvas | 79.6 ms | **11.0 ms** |
| Exporting a PNG, 800 × 600 | 5.0 ms | **1.5 ms** |
| Zooming, 800 × 600 | 4.3 ms | **2.9 ms** |

Strokes, fill, undo, turning and zoom are processor time for each step, over all processes. [What was measured, and how](docs/performance.md).

## What it does

- **Paint.** Pencil, brush and eraser from 1 to 96 px, lines, rectangles, ellipses, bucket fill with a tolerance, eyedropper.
- **Two colours.** Left button paints with the first, right button with the second. `X` swaps them.
- **Text.** Three fonts, 10 to 120 px, bold and italic, typed straight onto the canvas.
- **Layers.** Add, duplicate, merge, reorder, rename, hide, opacity.
- **Selections.** Move, scale, turn, flip, crop, nudge, `⌥`-drag a copy. Pixels stay crisp.
- **Whole picture.** Turn, flip, crop, resize from any of nine anchors, up to 3,000 px a side and 6 megapixels.
- **Files.** Opens PNG, JPG, WebP, GIF, BMP and SVG, by dialog or by dropping them in. Exports PNG. Copies and pastes pictures.
- **Light and dark.** Follows the Mac until you choose.

## Shortcuts

`?` shows them in the app.

| | |
| --- | --- |
| Select, pan, pencil, brush, eraser | `V` `H` `P` `B` `E` |
| Line, rectangle, ellipse, fill, eyedropper, text | `L` `R` `O` `G` `I` `T` |
| Brush size | `[` `]` |
| Swap colours, pick a colour | `X`, `⌥` click |
| Straight lines, squares, circles | hold `⇧` |
| Undo, redo | `⌘Z`, `⇧⌘Z` or `⌘Y` |
| Copy, cut, paste, select all | `⌘C` `⌘X` `⌘V` `⌘A` |
| Free transform, crop to selection | `⇧T`, `⇧⌘X` |
| Nudge a selection by 1 or 10 px | arrows, `⇧` arrows |
| Apply, cancel | `↩` or `⌘D`, `esc` |
| Finish text, cancel it | `⌘↩`, `esc` |
| Clear the selection | `⌫` |
| New, open, export | `⌘N` `⌘O` `⌘S` |
| Zoom in, out, fit, 100% | `⌘+` `⌘−` `⌘0` `⌘1` |
| Zoom at the pointer, pan | `⌘` scroll or pinch, `space` drag or scroll |
| Rename a layer | double-click or `F2` |
| Light or dark | `⇧D` |

## What differs from the original

- Needs macOS 15 or later. There is no web version.
- The window has one row on top instead of three. The Mac's own window buttons, the menus, the quick buttons and the picture's name share it, which leaves 58 more points for the picture. A dot after the name means unsaved changes.
- On its first start it follows the Mac's light or dark. The original's window always starts light.
- Dialogs dim what is behind them. The original also blurs it a little.
- Scrolling over a selection pans or zooms, and `space` drag pans there too. In the original neither does anything.
- A layer keeps its opacity while it is being transformed. In the original it shows at 100% until you apply.
- Exported pixels are the same, but the files differ in size, so the size in the footer does too: 2.2 KB instead of 9.6 KB for an empty canvas.
- The "Clear area" button has no icon. In the original it is squashed to a dot.

As in the original, layers last until you close the window, and closing does not ask about unsaved work.

## Build it

With [Blood](https://github.com/anomalyco/blood) 0.0.26 and Xcode's command line tools:

```sh
scripts/bundle.sh          # dist/Paint for Mac Blood.app
blood run                  # run it from source
blood test
```

There is no download yet. The app you build is signed for your own Mac only.

`core` has the pixels, layers and history, `face` the interface, `work` the window and files, `mac` what only macOS can do.

## Licence

[MIT](LICENSE). The icons are Microsoft's Fluent UI System Icons and the font is Selawik: [notices](THIRD-PARTY-NOTICES.md).

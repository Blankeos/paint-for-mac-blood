# Performance

This app against the [original](https://github.com/Blankeos/paint-for-mac), both release builds, on the same Mac with the same pictures and the same steps.

| | Original | This app |
| --- | ---: | ---: |
| App | 5.4 MB | **3.1 MB** |
| Zipped, as a download | 2.3 MB | **1.8 MB** |
| Opening: window | 188 ms | 175 ms |
| Opening: ready | 274 ms | **193 ms** |
| Memory, just opened | 95 MB | **80 MB** |
| Memory, large canvas | 361 MB | **274 MB** |

Processor time for each step, over all processes:

| | Small: original | Small: this app | Large: original | Large: this app |
| --- | ---: | ---: | ---: | ---: |
| Brush stroke | 4.4 ms | **2.0 ms** | 73.9 ms | **4.2 ms** |
| Scroll | 4.3 ms | **1.0 ms** | 57.8 ms | **1.1 ms** |
| Zoom | 4.3 ms | **2.9 ms** | 45.7 ms | **3.4 ms** |
| Fill | 14.3 ms | **6.4 ms** | 213 ms | **46 ms** |
| Undo | 8.1 ms | **5.4 ms** | 174 ms | **37 ms** |
| Rotate | 11.5 ms | **6.4 ms** | 281 ms | **72 ms** |

Time from start to end:

| | Small: original | Small: this app | Large: original | Large: this app |
| --- | ---: | ---: | ---: | ---: |
| PNG export | 5.0 ms | **1.5 ms** | 79.6 ms | **11.0 ms** |

The windows appear about equally fast. A single zoom step on the small canvas, not a pinch, still costs this app more: about 5.6 ms.

## What it was measured on

An Apple M6 with 16 GB, macOS 27.2, December 2026. The original is commit `01e3d40`, built with `tauri build --bundles app`. This app is commit `456fd71`. The window is 1220 × 820 points.

The Mac was busy with other work the whole time (a load of 12 to 20 on 12 cores), so each number is the median of three runs, the two apps taking turns. Opening is the median of five starts. This app's three runs agree within a few percent on the small canvas. One of the original's was disturbed and up to three times as slow there; in five calmer runs an hour earlier it exported the small PNG in 4.2 ms and zoomed in 4.3 ms. Expect lower numbers on an idle one.

"Small" is the 800 × 600 canvas both apps open with. "Large" is 3,000 × 2,000, the most either allows, with four layers and a stroke on each.

## What is compared

**Processor time for each step** counts the work of every process an app needs: for this app that is one, for the original its own and WebKit's helpers (page, graphics, network). Both are fed one step every 33 ms, so that neither skips any. It is not a frame rate, nor the time from your hand to the screen: work is shared between processor cores, and much of it happens at once.

Work done after a change is in it too. Both apps make a PNG in the background after each change, to show its size in the footer.

**Undo** goes back and forth between two states. **Rotate** turns the whole picture, every layer, by a quarter. **Fill** floods the background from a corner.

**Zoom** is a long pinch: a step every 33 ms, in and out again. The exact picture that this app draws once the pinch stops is counted in it.

**PNG export** is the time from the layers in one picture to the bytes of the file. The original's is `canvas.toBlob`, this app's is the function that does the same. Neither counts putting the layers together, the save dialog or the disk. Both take turns between two pictures, and nothing made before is used again. Earlier numbers here also counted putting the layers together and drawing the window, about 6 ms, for this app only.

**Opening** starts the app the way the Finder does. "Window" is when macOS lists the window, "ready" when the red of the palette is on the screen. The apps had been opened before, so their files were in memory.

**Memory** is the footprint Activity Monitor shows, added up over the app and the helpers macOS starts for it. Just opened, the original has three WebKit processes (59 MB of its 94) and two small system ones. This app has two system helpers (18 MB of its 82) that macOS starts for it.

## What was not measured

- **From hand to screen.** It needs a camera or a sensor on the screen, and the original offers no way to know when a picture reached it.
- **The graphics chip's own time.** WebKit does not say.
- **The original's steps inside Tauri.** Its page ran in a web view like Tauri's, off screen, driven by a script. Its memory with the large canvas was read there too, without the Tauri shell around it. Opening, memory just after it and sizes are of the real app. This app's steps ran off screen too, without a window; its memory is of the real app both times.

## Why it differs

The original draws its canvas again from all layers at every step, then hands it to WebKit's graphics process. This app keeps the canvas in tiles on the graphics chip and only redoes the tiles that a stroke touched; scrolling redoes none. That is why the gap grows with the canvas.

While you zoom, the graphics chip shrinks tiles that are drawn a little too large, so most steps draw none. Edges are softer by less than a screen pixel for that moment. After 0.12 seconds without a step the tiles are drawn at just the right size, with the same smoothing as the original's. A single step is drawn exactly at once, and costs about 5.6 ms on the small canvas. So does every step on see-through paper, whose grey squares must not grow.

PNGs are written with less effort than they could be. The files are up to a third larger than with the most, on smooth gradients three times, and were smaller than the original's in everything tried: 24 to 26 KB instead of 35 to 37 KB for the small canvas here.

A save uses the PNG that was made for the footer, when nothing changed since. That is not in the table. It takes a save of the large canvas from about 24 ms to 8 ms, from asking to written.

## Do it yourself

```sh
scripts/measure.sh 5                                                    # this app
scripts/measure.sh 5 "path/to/Paint for Mac.app" path/to/dist/client    # both, in turn
```

It takes about two minutes a run. Windows open for a moment, and seeing when an app is ready needs leave to record the screen.

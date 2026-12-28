# Performance

This app against the [original](https://github.com/Blankeos/paint-for-mac), both release builds, on the same Mac with the same pictures and the same steps.

| | Original | This app |
| --- | ---: | ---: |
| App | 5.4 MB | **3.1 MB** |
| Zipped, as a download | 2.3 MB | **1.8 MB** |
| Opening: window | 186 ms | 180 ms |
| Opening: ready | 293 ms | **208 ms** |
| Memory, just opened | 94 MB | **82 MB** |
| Memory, large canvas | 371 MB | **275 MB** |

Processor time for each step, over all processes:

| | Small: original | Small: this app | Large: original | Large: this app |
| --- | ---: | ---: | ---: | ---: |
| Brush stroke | 4.8 ms | **1.9 ms** | 72.6 ms | **3.7 ms** |
| Scroll | 4.3 ms | **1.0 ms** | 58.3 ms | **1.1 ms** |
| Zoom | **4.4 ms** | 5.3 ms | 45.9 ms | **14.9 ms** |
| Fill | 14.1 ms | **7.6 ms** | 207 ms | **49 ms** |
| Undo | 7.8 ms | **6.5 ms** | 167 ms | **48 ms** |
| Rotate | 10.8 ms | **7.5 ms** | 272 ms | **83 ms** |

Time from start to end:

| | Small: original | Small: this app | Large: original | Large: this app |
| --- | ---: | ---: | ---: | ---: |
| PNG export | **4.2 ms** | 10.1 ms | 72.9 ms | **45.3 ms** |

**The original wins** at zooming a small canvas and at exporting a small PNG. The windows appear equally fast.

## What it was measured on

An Apple M6 with 16 GB, macOS 27.2, December 2026. The original is commit `01e3d40`, built with `tauri build --bundles app`. This app is commit `0e6d185`. The window is 1220 × 820 points.

The Mac was busy with other work the whole time (a load of 12 to 20 on 12 cores), so each number is the median of five runs, the two apps taking turns. Expect lower numbers on an idle one.

"Small" is the 800 × 600 canvas both apps open with. "Large" is 3,000 × 2,000, the most either allows, with four layers and a stroke on each.

## What is compared

**Processor time for each step** counts the work of every process an app needs: for this app that is one, for the original its own and WebKit's helpers (page, graphics, network). Both are fed one step every 33 ms, so that neither skips any. It is not a frame rate, nor the time from your hand to the screen: work is shared between processor cores, and much of it happens at once.

Work done after a change is in it too. Both apps make a PNG in the background after each change, to show its size in the footer.

**Undo** goes back and forth between two states. **Rotate** turns the whole picture, every layer, by a quarter. **Fill** floods the background from a corner.

**PNG export** is the time from asking for the file's bytes to having them, without the save dialog or the disk. The original's is `canvas.toBlob`. This app's also includes putting the layers together and drawing one picture of the window, so it is counted a little too high.

**Opening** starts the app the way the Finder does. "Window" is when macOS lists the window, "ready" when the red of the palette is on the screen. The apps had been opened before, so their files were in memory.

**Memory** is the footprint Activity Monitor shows, added up over the app and the helpers macOS starts for it. Just opened, the original has three WebKit processes (59 MB of its 94) and two small system ones. This app has two system helpers (18 MB of its 82) that macOS starts for it.

## What was not measured

- **From hand to screen.** It needs a camera or a sensor on the screen, and the original offers no way to know when a picture reached it.
- **The graphics chip's own time.** WebKit does not say.
- **The original's steps inside Tauri.** Its page ran in a web view like Tauri's, off screen, driven by a script. Its memory with the large canvas was read there too, without the Tauri shell around it. Opening, memory just after it and sizes are of the real app. This app's steps ran off screen too, without a window; its memory is of the real app both times.

## Why it differs

The original draws its canvas again from all layers at every step, then hands it to WebKit's graphics process. This app keeps the canvas in tiles on the graphics chip and only redoes the tiles that a stroke touched; scrolling redoes none. That is why the gap grows with the canvas.

Zooming a small canvas goes the other way. The original lets the graphics chip scale it. This app scales on the processor, to get the same smoothing as the original's, pixel for pixel.

## Do it yourself

```sh
scripts/measure.sh 5                                                    # this app
scripts/measure.sh 5 "path/to/Paint for Mac.app" path/to/dist/client    # both, in turn
```

It takes about two minutes a run. Windows open for a moment, and seeing when an app is ready needs leave to record the screen.

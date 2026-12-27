# Version 4.0.3: the README shows the package at work

**Date:** 2026-12-27

## Question

Make the page of pub.dev visual: a flow diagram, and clips that show every case on every system, with and without the package.

## Answer (summary)

- One clip per system: Windows, macOS, Linux with X11, Linux with Wayland. The same app does the same actions (move and resize, maximize, full screen, another monitor) and is closed and opened again after each one, without the package above and with it below.
- The clips are in `docs/media`: `docs/.pubignore` keeps them out of the package, and the README takes them from GitHub. Inside the package they would add 1.4 MB for everyone who installs it.
- So the order matters: first push, then publish. The files in `docs/media` must not be moved or renamed, because the pages of the versions already published use them too.
- For Wayland only KDE is shown. The README says on which machine each clip was recorded, and lists every system where the package was tested.
- `screenshots/` holds one still image of 28 KB, for the preview in the search of pub.dev. This one has to be inside the package.
- The scripts that record and compose the clips are not in the repository: they are made for these machines.

## Code changes

- `README.md`: main clip, one section per system, "Tested on", "Requirements" as a title, "How it works".
- `docs/media/`: new, four clips and the diagram.
- `screenshots/`: new, the preview image.
- `pubspec.yaml`: 4.0.3 and `screenshots`. `example/pubspec.yaml`, `CHANGELOG.md`: 4.0.3.
- `docs/ai-notes/2026-12-26-linux-x11-and-wayland.md`: KDE with Wayland is no longer listed as not verified.

## Things learned

- pub.dev shows neither videos nor Mermaid diagrams in a README. Animated WebP and SVG work.
- pub.dev shows the images with a relative path only after its analysis has verified the repository. For some minutes after every publication there is their description in square brackets instead: it is not an error.
- The content of `<details>` needs an empty line before it, otherwise Markdown is not interpreted.
- Without the package, macOS opens a window on the monitor that has the focus: to compare two recordings, the same monitor must have it before every launch.
- ScreenCaptureKit leaves out of a recording the apps that are already open, but around the full screen it still shows menu bar, Dock and wallpaper. Look at every frame of those moments before publishing a clip.
- While the screens are off, KWin declares the X11 windows hidden, and the package does not read a hidden window: tests on KDE need the power saving off.
- `pana` takes 10 points away for the screenshot if the WebP tools (`webpinfo`, `cwebp`, `dwebp`) are not installed.

## Verified

- KDE Plasma 6.6.7 with Wayland, on Linux Mint 27 in VirtualBox → 18 checks out of 18, also with `GDK_BACKEND=x11`.
- macOS 27.3.1 with two monitors and `nativeapi` 0.6.3 → position, size, maximized, full screen, previous size and monitor are restored.
- README turned into a page with the `markdown` package, the one that pub.dev uses → images, sections and table are shown.
- Rehearsal of the publication → 0 warnings, 53 KB, without the clips.
- `pana` → 150 out of 160 on this PC, only because the WebP tools are missing. The same commands, run in WSL, accept the image and create its thumbnails.
- 4.0.3 published on 2026-12-27 → 160 out of 160 on pub.dev; clips, diagram and preview image are shown.
- Not verified: macOS with `nativeapi` 0.6.4, which was not available on the Mac of the clip; Linux on a real computer or with a fractional scale. The tests were not repeated, because no Dart file changed.

## Next steps

- Try macOS with `nativeapi` 0.6.4.

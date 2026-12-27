# Version 4.0.2: Linux, with X11 and with Wayland

**Date:** 2026-12-26

## Question

Try the published 4.0.1 on Linux, where no 4.x version had ever run, first in WSL and then on a virtual machine with a real desktop. Then fix what does not work.

## Answer (summary)

- With X11, 4.0.1 was broken: at every launch the window grew by its title bar and went to the corner of the primary monitor. With Wayland it worked, apart from a first launch too large and the size lost when leaving a restored full screen.
- The size is saved without the title bar on Linux, because a hidden window has none: the same number has to be applied before the window is shown.
- With X11 only the position is restored before showing the window. Size, position again, limits, maximized and full-screen state follow, in this order. Doing more before was tried and rejected: each window manager breaks something different.
- After asking for the size, the code waits until the window has it, for one second at most. A fixed pause of 100 ms was enough in WSL but not on the slower virtual machine, where the window forgot its size.
- With Wayland everything but the position is restored before, so nothing is visible. The size is given again when the window leaves full screen or is no longer maximized, because some desktops, like Cinnamon, choose it themselves.
- X11 is recognized by the saved position: with Wayland it is always (0,0). The library does not tell which of the two is in use.
- All of this is in its own file: Windows and macOS make the same calls as in 4.0.1.

## Code changes

- `lib/src/restore_window_on_linux.dart`: new, the two phases of the restoration on Linux.
- `lib/src/utils/read_restorable_size.dart`: new, the size to save. Used by the cubit and by the restoration.
- `lib/src/initialize_persistent_window_manager.dart`: calls the new file on Linux; the choice of the bounds is separate from applying them.
- `test/`: eleven new tests, 57 in total.
- `README.md`, `CHANGELOG.md`, `pubspec.yaml`, `example/pubspec.yaml`: 4.0.2.

## Things learned

- GTK 3 discards the position of a window that was resized while hidden: the resize confirmation makes `gtk_window_move_resize` return before moving the window (`configure_notify_received` in `gtkwindow.c`).
- The Flutter runner shows the window at the first frame, before our `show()`: on Linux nothing can be fixed "just before showing".
- KWin and Openbox enlarge a window by its minimum size if the size hints change while it is appearing. It also happens with `window_manager` alone.
- With X11 the window appears with its default size: if it does not fit in the monitor, the window manager moves it. This is why the position is repeated after the size.
- An app started with `GDK_BACKEND=x11` in a Wayland session gets its position back (tried on GNOME Shell 50 and Cinnamon 6.8).
- GNOME Shell runs without a screen (`--headless --unsafe-mode --virtual-monitor`), and its `Eval` method moves windows even with Wayland. Cinnamon has the same method, always enabled. Xorg with the `dummy` driver gives two real monitors, which Xvfb does not.

## Verified

- WSL, release app, two virtual monitors, 12 scenarios; then VirtualBox with Linux Mint 27 and two screens, also with real mouse and keyboard: see the table. The only failures are the monitor with Wayland, which apps cannot choose.
- `flutter test` → 57 passed on Windows. Fourteen bugs introduced on purpose → all caught.
- Real Windows release app, two monitors → same results as before the change: close, minimize, kill, full screen, three relaunches, Win + arrows and Win + Shift + arrow.
- Seen once and never again, with the virtual machine busy: a window maximized one second after being moved went back to the center of its monitor. Most likely the move had not been saved yet.
- macOS: the user tried the example after this change and reported that it works perfectly.
- Not verified: a graphics card, a fractional scale. KDE with Wayland was tried the day after, and it works: see [the note about 4.0.3](2026-12-27-readme-clips-and-diagram.md).

| Checks passed | 4.0.1 | 4.0.2 |
| :- | :- | :- |
| Cinnamon, X11 (virtual machine) | 8 of 23 | 23 of 23 |
| XFCE, X11 (virtual machine) | 7 of 23 | 23 of 23 |
| Cinnamon, Wayland (virtual machine) | 13 of 18 | 16 of 18 |
| Cinnamon, Wayland with `GDK_BACKEND=x11` (virtual machine) | not tried | 18 of 18 |
| XFCE, Openbox, Metacity, X11 (WSL) | 7 of 20 each | 20 of 20 each |
| KDE, X11 (WSL) | 6 of 20 | 20 of 20 |
| GNOME through X11 (WSL) | 6 of 18 | 18 of 18 |
| GNOME, Wayland (WSL) | 14 of 18 | 16 of 18 |

## Next steps

- None here: the last review and the publication are in [the note of 2026-12-27](2026-12-27-review-before-publishing-4-0-2.md).

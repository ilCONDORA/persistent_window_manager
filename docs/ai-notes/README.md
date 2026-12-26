# AI notes

| Date | Note | Summary |
| :- | :- | :- |
| 2026-12-26 | [Version 4.0.2: Linux, with X11 and with Wayland](2026-12-26-linux-x11-and-wayland.md) | First tests on Linux, in WSL and on a virtual machine: with X11 the window grew and lost its position at every launch. Fixed by restoring size and state after showing the window. |
| 2026-12-25 | [Version 4.0.0: native API of window_manager 0.7, events instead of polling](2026-12-25-window-manager-native-api.md) | Moved to the native API, replaced polling with events, removed `runApp`, `CustomWindowOptions` and the setup command from the package, fixed full screen and maximized windows on macOS and with two monitors. |

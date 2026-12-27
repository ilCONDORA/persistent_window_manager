# AI notes

| Date | Note | Summary |
| :- | :- | :- |
| 2026-12-27 | [Version 4.0.3: the README shows the package at work](2026-12-27-readme-clips-and-diagram.md) | A clip for every system, without and with the package, the list of the systems where it was tested, and a flow diagram. Push before publishing: the README takes the clips from GitHub. |
| 2026-12-27 | ["Run Tests" looks stuck while cnativeapi is compiled](2026-12-27-run-tests-waits-for-native-build.md) | The folders inside `test` are not the cause: the C++ code of `cnativeapi` is compiled first, for almost 3 minutes, and again whenever `PATH` or the path of Flutter changes. |
| 2026-12-27 | [Review before publishing 4.0.2](2026-12-27-review-before-publishing-4-0-2.md) | Redundant code removed, missing tests found by introducing bugs on purpose, primary constructors, updated dependencies, and every test repeated with `nativeapi` 0.6.4. |
| 2026-12-26 | [Version 4.0.2: Linux, with X11 and with Wayland](2026-12-26-linux-x11-and-wayland.md) | First tests on Linux, in WSL and on a virtual machine: with X11 the window grew and lost its position at every launch. Fixed by restoring size and state after showing the window. |
| 2026-12-25 | [Version 4.0.0: native API of window_manager 0.7, events instead of polling](2026-12-25-window-manager-native-api.md) | Moved to the native API, replaced polling with events, removed `runApp`, `CustomWindowOptions` and the setup command from the package, fixed full screen and maximized windows on macOS and with two monitors. |

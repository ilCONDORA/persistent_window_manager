# Version 4.0.0: native API of window_manager 0.7, events instead of polling

**Date:** 2026-12-25

## Question

Update the package to the latest Flutter (3.50.4) and to the new versions of `window_manager` and `screen_retriever`, find every error the update causes and look for improvements. Then, before publishing: remove polling, `runApp`, `CustomWindowOptions` and the setup command, if they are no longer useful.

## Answer (summary)

- Both packages were rewritten on `nativeapi` (one C++ core called through FFI, synchronous). The package uses the native API: the deprecated `legacy.dart` imports `dart:ffi` and breaks the web build.
- The monitor scale correction was removed: the library now lays out all monitors in one logical space, so correcting again moved the window at every launch.
- Events replaced polling. The window is read at every event and saved after half a second of stillness. Saving only on close was tried and rejected: it loses the position when the window is closed maximized or minimized, and when the process is killed (which is also what stopping the app from the IDE does).
- The state is also saved on `WindowCloseRequestedEvent`. Errors are caught and the wait is limited, because a listener that fails vetoes the close.
- `initializePersistentWindowManager` does not call `runApp`, so it works together with anything that wants to wrap it. It keeps only `minimumSize` and `maximumSize`, because they affect the restored size; everything else belongs to `window_manager`.
- The setup command was removed: current Windows and Linux runners show the window on the first frame, which now comes after the restore. Only macOS and very old projects need a native change, described in the README.
- On macOS full screen is restored after `show()`, on the other platforms before it. macOS does not support it on a hidden window: in the user's test the window forgot its bounds when leaving full screen, and the app crashed at launch on a secondary display.
- What a maximized window goes back to is the last position read on Windows, and the last one saved on macOS and Linux. macOS maximizes with an animation and reports each step, so its last reading is a step. Windows does it in one step, and its last reading must be kept: with Win + arrows a window crosses two monitors in less than the half second needed to save.
- If a maximized or full-screen window is on another monitor, the position to go back to is centered there, because it also decides where the window is reopened.
- The package name was kept. The storage key is now a constant, equal to the old one: it used to be the class name, which changes in obfuscated apps.

## Code changes

- `lib/src/initialize_persistent_window_manager.dart` (was `run_app_...`): restore before the first frame, off-screen check (`isWindowReachable`), show when ready or after 1 second.
- `lib/src/cubit/pwm_cubit.dart`: event tracking, delayed save, save on close, constant `storagePrefix`, position to go back to (`_findNormalState`).
- `lib/src/utils/center_window_in_area.dart`: new, shared by the cubit and by the centering on the first launch.
- Deleted: `persistent_window_wrapper.dart`, `custom_window_options.dart`, their tests, `bin/setup.dart`.
- `test/`: method channel mocks replaced by a fake `Window` that can send events; tests for `isWindowReachable`, save on close, the off-screen fallback and maximized windows.
- `.gitignore`: `build/` at any level, the platform folders and `DEBUG_STORAGE` of `example`, where only `lib` and `pubspec.yaml` are versioned.
- `docs/.pubignore`: keeps the AI notes out of the published package, where pub would complain about the folder name.
- `pubspec.yaml`, `example/`, `analysis_options.yaml` (`page_width: 120`), `README.md`, `CHANGELOG.md`: updated for 4.0.0.

## Things learned

- Wayland does not let apps know or choose where their windows are, so the position cannot be restored there. It was already so in 3.x, which used functions with the same limit.
- In full screen macOS also reports the window as maximized (`isZoomed`), so that flag is not read while the window is in full screen.
- macOS has two ways to maximize: Zoom, used by `maximize()`, and Fill (macOS 15, first button of Fill & Arrange), which usually leaves a margin. A window reopened with Zoom is not filled for macOS, so pressing Fill probably only adds the margin. In Safari a second double click does not undo Fill, dragging the window does (Firefox bug 1928041).
- When a window moved with Win + arrows is un-maximized, Windows goes back to the place before the shortcuts, on the new monitor. After a relaunch the package goes back to the last snapped place, because the library does not tell that a window is snapped.
- `Window` cannot be mocked with a plain `Mock`: its `title` getter is nullable and its setter is not, so the field must be declared by hand.
- On Windows, maximizing a hidden window is deferred until it is shown, even when the runner is the one that shows it.
- Android and iOS builds bundle the native library (1.3 MB compressed on arm64) unless the app lists them in `skip_platforms`. The package cannot do it for the app, neither from its own pubspec nor with conditional imports: the build hook runs for every dependency.
- VS Code can debug only one test file at a time: "Debug" on the whole suite stops at once, "Run" works.
- From the `example` folder `dart format` cannot resolve the lints and falls back to 80 columns.

## Verified

- `flutter analyze` → no issues (38 at the start). `flutter test` → 46 passed; two of them need a connected display and are skipped without one. Twenty-two bugs introduced on purpose in a copy → all caught by the tests.
- Real Windows release app, monitors at 125% and 100% → right position after: normal close, maximize, minimize, full screen, process killed, simulated logoff, close right after a move, saved position outside of every monitor, data saved by 3.1.0, obfuscated build, and leaving full screen after a relaunch, both from a normal and from a maximized window. With real key presses, from maximized to maximized on the other monitor: Win + arrows (a key every 200 and 60 ms) and Win + Shift + arrow. Also with the untouched Flutter runner, and while still inside the Windows move loop.
- Web build → compiles. Android arm64 APK → built before the last refactoring, not repeated. README examples → compile.
- macOS: the user confirmed that the Swift code in the README works and that restoring full screen is much better than before.
- Not verified on macOS: the fix for maximized windows (the animation is simulated in the tests, and the rule was forced on Windows in the real app), and that the crash on the secondary display is gone. Not verified at all: Linux at runtime.

## Next steps

- On macOS, on both displays: resize the window by hand (a wrong size may still be saved), maximize it, close, reopen and un-maximize, both with the double click and with Fill. `defaults read -g AppleActionOnDoubleClick` tells which of the two the double click uses.
- If Fill is still wrong after a relaunch, the only way found is to maximize after `show()` with `performTitleBarDoubleClick()`, which follows the setting of the user. It costs an animation visible at every launch.
- Try Linux before publishing 4.0.0. On Linux test the position in an X11 session. On Wayland try also `GDK_BACKEND=x11`, which runs the app through XWayland: if the position is restored, mention it in the README.
- Publish: `dart pub publish --dry-run`, then `dart pub publish`. A published version cannot be deleted.

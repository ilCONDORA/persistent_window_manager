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
- The package name was kept. The storage key is now a constant, equal to the old one: it used to be the class name, which changes in obfuscated apps.

## Code changes

- `lib/src/initialize_persistent_window_manager.dart` (was `run_app_...`): restore before the first frame, off-screen check (`isWindowReachable`), show when ready or after 1 second.
- `lib/src/cubit/pwm_cubit.dart`: event tracking, delayed save, save on close, constant `storagePrefix`.
- Deleted: `persistent_window_wrapper.dart`, `custom_window_options.dart`, their tests, `bin/setup.dart`.
- `test/`: method channel mocks replaced by a fake `Window` that can send events; tests for `isWindowReachable`, save on close and the off-screen fallback.
- `.gitignore`: `build/` at any level, the platform folders and `DEBUG_STORAGE` of `example`, where only `lib` and `pubspec.yaml` are versioned.
- `docs/.pubignore`: keeps the AI notes out of the published package, where pub would complain about the folder name.
- `pubspec.yaml`, `example/`, `analysis_options.yaml` (`page_width: 120`), `README.md`, `CHANGELOG.md`: updated for 4.0.0.

## Things learned

- Wayland does not let apps know or choose where their windows are, so the position cannot be restored there. It was already so in 3.x, which used functions with the same limit.
- `Window` cannot be mocked with a plain `Mock`: its `title` getter is nullable and its setter is not, so the field must be declared by hand.
- On Windows, maximizing a hidden window is deferred until it is shown, even when the runner is the one that shows it.
- Android and iOS builds bundle the native library (1.3 MB compressed on arm64) unless the app lists them in `skip_platforms`. The package cannot do it for the app, neither from its own pubspec nor with conditional imports: the build hook runs for every dependency.
- VS Code can debug only one test file at a time: "Debug" on the whole suite stops at once, "Run" works.
- From the `example` folder `dart format` cannot resolve the lints and falls back to 80 columns.

## Verified

- `flutter analyze` → no issues (38 at the start). `flutter test` → 37 passed; two of them need a connected display and are skipped without one. Eleven bugs introduced on purpose in a copy → all caught by the tests.
- Real Windows release app, monitors at 125% and 100% → right position after: normal close, maximize, minimize, full screen, process killed, simulated logoff, close right after a move, saved position outside of every monitor, data saved by 3.1.0, obfuscated build. Also with the untouched Flutter runner, and while still inside the Windows move loop.
- Web build → compiles. Android arm64 APK → built before the last refactoring, not repeated. README examples → compile.
- Not verified: macOS and Linux at runtime, and the Swift code in the README was never compiled (no such machines available).

## Next steps

- Try macOS and Linux before publishing 4.0.0. On Linux test the position in an X11 session. On Wayland try also `GDK_BACKEND=x11`, which runs the app through XWayland: if the position is restored, mention it in the README.
- Publish: `dart pub publish --dry-run`, then `dart pub publish`. A published version cannot be deleted.

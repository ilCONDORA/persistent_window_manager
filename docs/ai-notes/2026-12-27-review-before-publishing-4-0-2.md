# Review before publishing 4.0.2: redundancies, missing tests, primary constructors

**Date:** 2026-12-27

## Question

Check the whole package before publishing 4.0.2: no redundant code, everything tested, comments that are useful and well written. Then use the primary constructors of Dart 3.13, update `hydrated_bloc`, `logger` and `bloc_test`, and repeat every test, also on Linux.

## Answer (summary)

- The behavior is the same. Removed: code written twice, two functions that only opened private ones to the tests, the empty class `PersistentWindowManagerInitial`, and an assert that repeated the error of `hydrated_bloc`.
- One deliberate difference: without any display the window stays where it is. The old fallback, `center()`, would have used negative coordinates on Windows.
- Primary constructors are used in the six classes reported by the lint `use_primary_constructors`, which is now enabled. The README keeps the classic form, like the template of `flutter create`.
- `bloc_test` was never imported. It is now used for the tests about which states are emitted; the others need a fake clock, which `blocTest` does not have.
- The example failed on the web, because `Platform` throws an error there. A successful build does not show it: the page must be opened.
- `nativeapi` 0.6.4 came out on 2026-12-26 and rewrites much of the window code. `window_manager` 0.7.2 accepts it, so whoever installs the package gets it. The functions used here behave as before.

## Code changes

- `lib/src/initialize_persistent_window_manager.dart`: saved state read once, simpler fallback, `prepareWindow` and `showWindowWhenReady` are `@visibleForTesting`.
- `lib/src/utils/listen_once.dart`, `lib/src/utils/set_size_limits.dart`: new, shared with `restore_window_on_linux.dart`.
- `lib/src/cubit/`, `lib/src/utils/logging_service.dart`: primary constructors, documentation of the fields.
- `test/`: from 57 to 61, without duplicates; `logging_service_test.dart` is new.
- `analysis_options.yaml`: `use_primary_constructors` enabled.
- `example/`, `pubspec.yaml`, `README.md`, `CHANGELOG.md`: web error fixed, new versions, `enableWindowStateLogging` documented for the first time.

## Things learned

- Coverage tells which lines run, not which ones are checked. With almost every line covered, 26 of 89 bugs introduced one at a time went unnoticed; now 99 of 99 are noticed.
- Tests run as if they were on Android, unless `debugDefaultTargetPlatformOverride` is set: both setups now choose Windows.
- `flutter pub get` keeps the versions of `pubspec.lock`. To test what users receive, run `flutter pub upgrade`.
- Version 3.0 saved size and position separately, so a position without a size can exist. A condition that looked useless protects that case.
- With `nativeapi` 0.6.4, Windows applies full screen at the next message instead of immediately, and a window with a listener also gets an event for every modifier key.

## Verified

- `flutter analyze` → no issues. `flutter test` → 61 passed on Windows and on Linux; every line is covered, except the public function, which needs a native window.
- Calls to the window recorded in 480 combinations of system, saved state and limits → identical before and after.
- Windows release app with `nativeapi` 0.6.4 → same results as with 0.6.3: close, minimize, maximize, full screen, kill, logoff, real Win + arrows and Win + Shift + arrow.
- Linux Mint 27 with screens of different sizes and `nativeapi` 0.6.4 → Cinnamon with X11 23 of 23, XFCE 23 of 23, Cinnamon with Wayland 17 of 18 (the monitor, which apps cannot choose) and 18 of 18 with `GDK_BACKEND=x11`.
- Example opened in Chrome → works. `pana` → 160 out of 160. Rehearsal of the publication → only the warning about uncommitted files.
- Not verified: this code on macOS, and a computer without any display.

## Next steps

- Try the example on macOS after `flutter pub upgrade`, then publish 4.0.2.

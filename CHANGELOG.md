## 4.0.3

* **Documentation:** The README now shows what the package does with a clip for every system, where it has been tested, and how it works. The code is the same as in 4.0.2.

## 4.0.2

* **Bug fix:** On Linux with X11, the window no longer grows by the height of its title bar at every launch, and it reopens at its position and on its monitor.
* **Bug fix:** On Linux with X11, `minimumSize` no longer makes some window managers, like the one of KDE, enlarge the window at launch.
* **Bug fix:** On Linux with Wayland, the window keeps the default size of the app at the first launch, and a window reopened maximized or in full screen goes back to its previous size.
* **Dependencies:** Requires `hydrated_bloc` 11.0.2 and `logger` 2.8.0.
* **Documentation:** The README now describes `enableWindowStateLogging`, available since 3.1.0. The example app no longer fails on the web.

## 4.0.1

* **Architecture:** The window state now uses `equatable` (2.x or 3.x) for value equality, instead of hand-written code. Nothing changes for the apps that use this package.

## 4.0.0

See "Upgrading from 3.x" in the README.

* **BREAKING CHANGE:** Requires Flutter 3.50 / Dart 3.14 and macOS 10.15, because of `window_manager` 0.7 and `screen_retriever` 0.4. Apps that also use `window_manager` directly must migrate to its new API, or import `package:window_manager/legacy.dart` (which does not compile for the web).
* **BREAKING CHANGE:** Replaced `runAppPersistentWindowManager` with `initializePersistentWindowManager`, which does not call `runApp`: call it right before your own `runApp`.
* **BREAKING CHANGE:** Removed `CustomWindowOptions`. `minimumSize` and `maximumSize` are now parameters of `initializePersistentWindowManager`; the other properties can be set directly with `window_manager`.
* **BREAKING CHANGE:** Removed the `persistent_window_manager:setup` command. Current Windows and Linux runners no longer need any native change. On macOS the change is described in the README, and the one made by 3.x must be replaced: it imports a `window_manager` module that no longer exists, so the app does not compile.
* **Architecture:** Migrated to the new native and synchronous API of `window_manager`. The window is restored before the first frame and displayed when its content is ready, so it no longer appears empty on the first launch.
* **Architecture:** Replaced polling with native window events. The window state is saved when the window has been still for half a second, and right away when it closes.
* **Architecture:** Removed `PersistentWindowWrapper` and the monitor scale correction, now handled by `window_manager`. If 3.x saved the window on a monitor whose scale differs from the primary one, the window moves once, at the first launch after the upgrade.
* **Bug fix:** A window that was maximized, then minimized and closed, now reopens maximized.
* **Bug fix:** A window whose saved position can no longer be reached is now centered on the primary display, instead of reopening out of sight.
* **Bug fix:** On macOS, full screen is now restored after the window is shown, because macOS does not support it on a hidden window: the previous position was lost, and the app could crash on a secondary display.
* **Bug fix:** On macOS, a window reopened maximized now goes back to its previous size and position. macOS maximizes a window with an animation, and a step of it could be saved in their place: the window then became only a few pixels smaller.
* **Bug fix:** A window moved to another monitor while it is maximized, for example with Win + Shift + arrow, now reopens on that monitor.
* **Bug fix:** The saved state is no longer tied to the name of an internal class, so it is no longer lost when an obfuscated app is updated. Obfuscated apps lose the state saved by 3.x once.

## 3.1.0

* **Architecture:** Replaced `WindowListener`-based event callbacks with a 750 ms polling loop (`Timer.periodic`). `PersistentWindowWrapper` no longer implements `WindowListener`; it uses `WidgetsBindingObserver.didChangeMetrics()` instead.
* **State simplification:** Removed `positionScaleFactor` from `PersistentWindowManagerState`; scale handling is now an internal detail of `PersistentWindowManagerCubit`.
* **Bug fix:** Fixed an issue when closing the window while minimized and then reopening it, it would restore to a broken size and position.

## 3.0.1

* Updated README.

## 3.0.0

* **BREAKING CHANGE:** Replaced `PeWiMaWrapper` with `runAppPersistentWindowManager`, a drop-in replacement for `runApp` that performs window setup _before_ Flutter renders its first frame, achieving true zero-flicker restoration.
* **BREAKING CHANGE:** Removed `PeWiMaWrapper` from the public API. Replace `runApp(PeWiMaWrapper(child, windowOptions: options))` with `await runAppPersistentWindowManager(child, windowOptions: options)`.
* **New Feature:** Added a `dart run persistent_window_manager:setup` command (`--dry-run` supported) that patches the consuming app's native desktop runner — `windows/runner/win32_window.cpp`, `windows/runner/flutter_window.cpp`, `linux/my_application.cc`, `macos/Runner/MainFlutterWindow.swift` — so the window is never shown by the OS/engine before `windowManager.show()` is called. Without this step, `runAppPersistentWindowManager`'s zero-flicker restoration only takes full effect once the runner itself also defers showing the window; see the README's "Native runner setup" section, including a manual fallback for unrecognized templates.
* **Bug fix:** `setPositionScaleFactor` is now explicitly awaited before reading window state, preventing a race condition where positions could be normalised against an uninitialised scale factor.
* **Bug fix:** `_changeWindowPosition` now skips saving position while the window is maximized or in full screen, preventing transitional off-screen coordinates from being persisted during the unmaximize animation.
* **Removed:** `PWMUtils` internal class.

## 2.0.0

* **BREAKING CHANGE:** Replaced the two-step `activatePersistentWindowManager()` + `PersistentWindowWrapper` API with the new unified `PeWiMaWrapper` widget.
* **BREAKING CHANGE:** Removed `activatePersistentWindowManager` and `PersistentWindowWrapper` from public exports. Use `PeWiMaWrapper` instead.
* **New Feature:** Introduced `PeWiMaWrapper` - a single, simplified widget that handles window manager activation and wrapping in one step.
* **Enhanced Platform Support:** Better cross-platform handling with automatic no-op on web and mobile platforms.
* **Better Code Organization:** Refactored internal structure into logical modules (`models/`, `utils/`, `widgets/`, `cubit/`).

## 1.0.1

* Made `windowOptions` parameter optional in `activatePersistentWindowManager`.

## 1.0.0

* Initial release of the `persistent_window_manager` package.

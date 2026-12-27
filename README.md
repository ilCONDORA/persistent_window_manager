# persistent_window_manager

[![pub package](https://img.shields.io/pub/v/persistent_window_manager.svg)](https://pub.dev/packages/persistent_window_manager)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://opensource.org/licenses/MIT)

Saves and restores a Flutter desktop window's position, size, maximized, and full-screen state between sessions.

![The same app closed and opened again after each action: without the package the window goes back to its default place and size, with the package it comes back as it was](docs/media/windows.webp)

*Recorded on Windows 11 with two monitors. The two apps are identical, except for one call to `initializePersistentWindowManager`.*

Built on top of [`window_manager`](https://pub.dev/packages/window_manager), [`screen_retriever`](https://pub.dev/packages/screen_retriever), and [`hydrated_bloc`](https://pub.dev/packages/hydrated_bloc).

## Features

- **Zero-flicker restoration:** Restores the last saved size, position, and window state before Flutter's first frame, and displays the window only when its content is ready. On macOS this needs a [small native change](#4-macos-hide-the-window-at-launch). On Linux with X11, only the position is restored before: size and window state follow right after the window appears.
- **Saves on change:** Listens to the native window events and saves the window state when it has been still for half a second, or right away when it closes. Nothing runs while the window does not change, and a crash loses at most the last half second.
- **Off-screen prevention:** Centers the window on the primary display if its saved position can no longer be reached, for example because a monitor was unplugged.
- **Cross-platform safety:** Automatically no-ops on web and mobile platforms, keeping your `main()` unified across all targets.

## Supported Platforms

Every clip is a real recording of the same app, closed and opened again after each action. Click a system to see it.

<details>
<summary><strong>Windows</strong></summary>

![Windows: position, size, maximized state, full screen and monitor are restored](docs/media/windows.webp)

Recorded on a PC with Windows 11 and two monitors, at 125% and 100%.

</details>

<details>
<summary><strong>macOS</strong> (10.15 or later)</summary>

![macOS: position, size, maximized state, full screen and monitor are restored](docs/media/macos.webp)

Recorded on a Mac with Apple silicon, macOS 27.3.1 and two monitors. The app with the package also has the [small native change](#4-macos-hide-the-window-at-launch) described below.

</details>

<details>
<summary><strong>Linux with X11</strong></summary>

![Linux with X11: position, size, maximized state, full screen and monitor are restored, and the window is centered if its monitor was unplugged](docs/media/linux-x11.webp)

Recorded in a VirtualBox machine with Linux Mint 27, Cinnamon 6.8.7 and two monitors.

</details>

<details>
<summary><strong>Linux with Wayland</strong>: everything except position and monitor</summary>

![Linux with Wayland: size, maximized state and full screen are restored, the system chooses position and monitor](docs/media/linux-kde-wayland.webp)

Recorded in a VirtualBox machine with Linux Mint 27, KDE Plasma 6.6.7 and two monitors.

</details>

> **Wayland:** on Linux sessions based on Wayland the window position cannot be restored, because Wayland does not let apps know or choose where their windows are. This does not apply to X11 sessions, nor to an app started with `GDK_BACKEND=x11` in its environment, which uses X11 inside a Wayland session.

### Tested on

| System | Desktop | Machine |
| :- | :- | :- |
| Windows 11 | - | PC, two monitors at 125% and 100% |
| macOS 27.3.1 | - | Mac with Apple silicon, two monitors |
| Linux Mint 27, X11 | Cinnamon 6.8.7, XFCE 4.20 | VirtualBox, two monitors |
| Linux Mint 27, Wayland | Cinnamon 6.8.7, KDE Plasma 6.6.7 | VirtualBox, two monitors |
| Ubuntu 26.04, X11 | KWin 6.6.4 | WSL, two virtual monitors |
| Ubuntu 26.04, Wayland | GNOME Shell 50.1 | WSL, two virtual monitors |

On the Wayland desktops the app was also started with `GDK_BACKEND=x11`: position and monitor are then restored too. On Linux the package has been tested only in virtual machines, without fractional scaling. If something does not work on your desktop, please [open an issue](https://github.com/ilCONDORA/persistent_window_manager/issues).

### Requirements

Flutter 3.50 / Dart 3.14 or later is required. `window_manager` compiles its native code together with your app, so Linux build machines also need the GTK 3, X11 and Xi development files:

```
sudo apt-get install libgtk-3-dev libx11-dev libxi-dev
```

## How it works

![Flow diagram. When the app starts, the package reads the saved state, checks that the saved place can still be reached, restores the hidden window and shows it with the first frame. While the app is open, it saves the state when the window has been still for half a second, or right away when it closes.](docs/media/how-it-works.svg)

## Setup

### 1. Add dependency

Add the package to your `pubspec.yaml`:

```yaml
dependencies:
  persistent_window_manager: ^4.0.0
```

If your app also targets Android or iOS, leave the native library out of those builds, where it is never used. Add this to the `pubspec.yaml` of your app (or of the workspace root, if you use pub workspaces):

```yaml
hooks:
  user_defines:
    cnativeapi:
      skip_platforms: [android, ios]
```

This package cannot do it for you: Flutter reads these settings only from the `pubspec.yaml` of the app, not from the ones of its dependencies.

### 2. Initialize `HydratedBloc.storage`

`HydratedBloc.storage` must be initialized before the package is used. Keeping this explicit ensures your app retains full control over storage directory logic:

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:path_provider/path_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  HydratedBloc.storage = await HydratedStorage.build(
    storageDirectory: kIsWeb
        ? HydratedStorageDirectory.web
        : HydratedStorageDirectory((await getApplicationSupportDirectory()).path),
  );

  // ...
}
```

### 3. Restore the window before `runApp`

Call `initializePersistentWindowManager` right before `runApp`:

```dart
import 'package:material_ui/material_ui.dart';
import 'package:persistent_window_manager/persistent_window_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ... HydratedBloc.storage initialization ...

  initializePersistentWindowManager(minimumSize: const Size(700, 600));
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Home')),
        body: const Center(child: Text('Hello World')),
      ),
    );
  }
}
```

The window stays hidden until the first frame is ready, but never for more than one second. If your app has slow work to do before `runApp`, do it before calling `initializePersistentWindowManager`, otherwise the window appears empty.

**Note:** `initializePersistentWindowManager` automatically handles platform detection. On web and mobile platforms it does nothing. This allows you to write a unified `main()` function that works across all targets.

If the window does not reopen as you expect, pass `enableWindowStateLogging: true` to see in the console what the package reads, restores and saves. It works only in debug mode.

See `example/lib/main.dart` for a complete runnable implementation.

#### Other window properties

This package only takes care of what it restores. Everything else, like the title or the title bar, can be set directly with [`window_manager`](https://pub.dev/packages/window_manager), before calling `initializePersistentWindowManager`:

```dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

void customizeWindow() {
  // Needed only if your app also runs on the web or on mobile.
  if (kIsWeb || !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) return;

  final Window? window = WindowManager.instance.getCurrent();
  window?.title = 'My App';
  window?.titleBarStyle = TitleBarStyle.hidden;
}
```

### 4. macOS: hide the window at launch

macOS shows the window at launch, before any Dart code runs. To avoid seeing it at its default position for a moment, add this to `macos/Runner/MainFlutterWindow.swift`:

```diff
  class MainFlutterWindow: NSWindow {
+   private var wasHiddenAtLaunch = false
+
    override func awakeFromNib() {
      // ...
      super.awakeFromNib()
    }
+
+   // Hides the window only the first time that macOS tries to show it.
+   override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
+     super.order(place, relativeTo: otherWin)
+     if !wasHiddenAtLaunch {
+       wasHiddenAtLaunch = true
+       setIsVisible(false)
+     }
+   }
  }
```

A window that was closed in full screen reopens at its normal size for a moment, and then enters full screen: macOS does not support doing it while the window is hidden.

Windows and Linux need no native change, unless your project was created with an old version of Flutter.

<details>
<summary>Windows and Linux projects created with an old version of Flutter</summary>

The runner of these projects shows the window as soon as it is created. If you find the code below, change it.

**`windows/runner/win32_window.cpp`** — in the `CreateWindow` call, remove `| WS_VISIBLE`:

```diff
- window_class, title.c_str(), WS_OVERLAPPEDWINDOW | WS_VISIBLE,
+ window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
```

**`linux/my_application.cc`** — replace the `gtk_widget_show` that follows `gtk_window_set_default_size`:

```diff
  gtk_window_set_default_size(window, width, height);
- gtk_widget_show(GTK_WIDGET(window));
+ gtk_widget_realize(GTK_WIDGET(window));
```

</details>

## Upgrading from 3.x

1. Replace `runAppPersistentWindowManager` with `initializePersistentWindowManager`, followed by your own `runApp`:

   ```diff
   - await runAppPersistentWindowManager(
   -   const MyApp(),
   -   windowOptions: const CustomWindowOptions(minimumSize: Size(700, 600), title: 'My App'),
   - );
   + initializePersistentWindowManager(minimumSize: const Size(700, 600));
   + runApp(const MyApp());
   ```

2. `CustomWindowOptions` is gone. `minimumSize` and `maximumSize` are now parameters of `initializePersistentWindowManager`; set the others as shown in [Other window properties](#other-window-properties).
3. On macOS, open `macos/Runner/MainFlutterWindow.swift`, delete `import window_manager` and replace the old `order` override with the one in [step 4](#4-macos-hide-the-window-at-launch). The `window_manager` Swift module no longer exists, so the app does not compile until you do it.
4. On Windows and Linux, the changes made by the old `persistent_window_manager:setup` command can stay.

The window state saved by 3.x is kept. If it was saved on a monitor whose scale differs from the primary one, the window moves once, at the first launch after the upgrade.

## Support & Contributions

If this package saved you time or made your Flutter desktop development smoother, consider supporting its development! 

[![Buy Me a Tea](https://img.shields.io/badge/Buy%20Me%20a%20Tea-ff5e5b?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/ilcondora)

*(And let's be honest, tea is far superior to coffee anyway 🫖)*


/// @docImport 'package:hydrated_bloc/hydrated_bloc.dart';
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'cubit/pwm_cubit.dart';
import 'restore_window_on_linux.dart';
import 'utils/center_window_in_area.dart';
import 'utils/listen_once.dart';
import 'utils/logging_service.dart';
import 'utils/read_restorable_size.dart';
import 'utils/set_size_limits.dart';

// It needs a native window, which does not exist in unit tests.
// coverage:ignore-start
/// Restores the window as the user left it, and from then on saves its state when it changes.
///
/// Call it right before [runApp]. On desktop (Windows, macOS, Linux) it restores the window while it is still hidden, and
/// shows it when the first frame is ready (true zero-flicker). If the first frame takes more than one second, the window
/// is shown anyway. What a hidden window does not support follows right after: full screen on macOS, size and window
/// state on Linux with X11.
///
/// On web and mobile it does nothing.
///
/// [minimumSize] and [maximumSize] are the limits, in logical pixels, within which the user can resize the window. Any
/// other property, like the title, can be set directly with `window_manager`.
///
/// If [enableWindowStateLogging] is true, the console shows what the package reads, restores and saves. This works only
/// in debug mode.
///
/// **IMPORTANT:** [HydratedBloc.storage] must be initialized before calling this.
void initializePersistentWindowManager({Size? minimumSize, Size? maximumSize, bool enableWindowStateLogging = false}) {
  if (enableWindowStateLogging) LoggingService.instance.enable();

  if (kIsWeb || !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    LoggingService.instance.logInfo('This platform has no window to persist.');
    return;
  }

  final Window? window = WindowManager.instance.getCurrent();
  if (window == null) {
    LoggingService.instance.logWarning('Native window not found. The window will not be persisted.');
    return;
  }

  prepareWindow(window, minimumSize: minimumSize, maximumSize: maximumSize);
  unawaited(showWindowWhenReady(window, minimumSize: minimumSize, maximumSize: maximumSize));
}
// coverage:ignore-end

/// Shows and focuses [window] when Flutter has drawn the first frame, so that it never appears empty.
///
/// Then it completes the restoration of its state, and starts tracking it.
@visibleForTesting
Future<void> showWindowWhenReady(Window window, {Size? minimumSize, Size? maximumSize}) async {
  // The limit is a safety net: whatever delays the first frame, the window must not stay hidden forever.
  await WidgetsFlutterBinding.ensureInitialized().waitUntilFirstFrameRasterized.timeout(
    const Duration(seconds: 1),
    onTimeout: () => LoggingService.instance.logWarning('The first frame is late. Showing the window anyway.'),
  );

  LoggingService.instance.logInfo('Showing and focusing window.');
  window.show();
  window.focus();

  final PersistentWindowManagerState windowState = PersistentWindowManagerCubit.instance.state;
  if (defaultTargetPlatform == .linux) {
    final Rect bounds = _findWindowBounds(window, windowState);
    await completeWindowOnLinux(window, windowState, bounds, minimumSize: minimumSize, maximumSize: maximumSize);
  } else if (windowState.isFullScreen) {
    if (!_canEnterFullScreenWhileHidden) {
      LoggingService.instance.logInfo('Setting window to full-screen mode.');
      window.isFullScreen = true;
    }
    if (windowState.isMaximized) _maximizeAfterFullScreen(window);
  }

  // Tracking starts here because a window that is still hidden may not report its restored state yet.
  PersistentWindowManagerCubit.instance.startWindowTracking(window);
}

/// Whether the window can enter full screen before being shown, so that the user never sees the transition.
///
/// macOS does not support it: when the window leaves full screen it has forgotten its bounds, and if it is on a
/// secondary display the app crashes.
bool get _canEnterFullScreenWhileHidden => defaultTargetPlatform != .macOS;

/// Maximizes [window] again the first time it leaves the full screen in which it was reopened.
///
/// Windows does not do it by itself, because the window was maximized and put in full screen while it was hidden.
void _maximizeAfterFullScreen(Window window) {
  listenOnce(window, (WindowEvent event) => event is WindowExitedFullScreenEvent, () {
    LoggingService.instance.logInfo('Full screen left. Maximizing window.');
    window.maximize();
  });
}

/// Restores the saved state of [window], which is still hidden, as far as the platform allows it.
@visibleForTesting
void prepareWindow(Window window, {Size? minimumSize, Size? maximumSize}) {
  LoggingService.instance.logInfo('Preparing window with minimum size: $minimumSize, maximum size: $maximumSize');

  // After a hot restart the window is still in the state in which the previous run left it.
  if (window.isFullScreen) window.isFullScreen = false;
  if (window.isMaximized) window.unmaximize();
  if (window.isMinimized) window.restore();

  final PersistentWindowManagerState windowState = PersistentWindowManagerCubit.instance.state;
  LoggingService.instance.logInfo('Retrieved window state: $windowState');

  if (defaultTargetPlatform == .linux) {
    prepareWindowOnLinux(window, windowState, _findWindowBounds(window, windowState));
    return;
  }

  // The limits come before the bounds, so that they also apply to a size saved when they were different.
  setSizeLimits(window, minimumSize: minimumSize, maximumSize: maximumSize);

  final Rect bounds = _findWindowBounds(window, windowState);
  LoggingService.instance.logInfo('Setting window bounds to: $bounds');
  window.bounds = bounds.toNative();

  if (windowState.isMaximized) {
    LoggingService.instance.logInfo('Maximizing window.');
    window.maximize();
  }

  if (windowState.isFullScreen && _canEnterFullScreenWhileHidden) {
    LoggingService.instance.logInfo('Setting window to full-screen mode.');
    window.isFullScreen = true;
  }

  LoggingService.instance.logInfo('Window prepared successfully.');
}

/// Where [window] must be when it is neither maximized nor in full screen, according to [windowState].
///
/// The window is centered on the primary display on the first launch, and also when the saved position can no longer be
/// reached, for example because its monitor was unplugged.
Rect _findWindowBounds(Window window, PersistentWindowManagerState windowState) {
  final Size windowSize = windowState.windowSize ?? readRestorableSize(window);

  if (windowState.windowPosition case final Offset windowPosition) {
    final Rect savedBounds = windowPosition & windowSize;
    final List<Rect> workAreas = [
      for (final Display display in DisplayManager.instance.getAll()) display.workArea.toRect(),
    ];
    if (isWindowReachable(savedBounds, workAreas)) return savedBounds;
    LoggingService.instance.logWarning('The saved bounds $savedBounds are outside of the connected displays.');
  }

  // Without any display there is nothing to center the window on: it stays where it is.
  final Rect area = DisplayManager.instance.getPrimary()?.workArea.toRect() ?? window.bounds.toRect();
  return centerWindowInArea(windowSize, area);
}

/// Whether the user could still see and drag a window placed at [windowBounds].
///
/// [workAreas] are the usable areas of the connected displays, without taskbar, dock or menu bar. They are in the same
/// coordinate space as [windowBounds], so they can be compared directly.
@visibleForTesting
bool isWindowReachable(Rect windowBounds, List<Rect> workAreas) {
  // Only the title bar matters: it is what the user grabs to move the window.
  const double titleBarHeight = 32;
  final Rect titleBar = .fromLTWH(windowBounds.left, windowBounds.top, windowBounds.width, titleBarHeight);

  // The three window buttons of Windows take about 150 pixels, so 200 always leave some room to grab the title bar.
  // A window narrower than that only has to be visible in all its width.
  final double requiredWidth = min(200, windowBounds.width);
  const double requiredHeight = titleBarHeight / 2;

  return workAreas.any((Rect workArea) {
    final Rect visiblePart = titleBar.intersect(workArea);
    return visiblePart.width >= requiredWidth && visiblePart.height >= requiredHeight;
  });
}

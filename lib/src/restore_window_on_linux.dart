import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'cubit/pwm_cubit.dart';
import 'utils/logging_service.dart';

/// Restores what [window] accepts while it is still hidden, on Linux.
///
/// With Wayland it is everything but the position, which apps can neither know nor choose. With X11 it is only the
/// position: a window that is also resized forgets it, and one that is shown already maximized or in full screen can
/// end up on the wrong monitor. [completeWindowOnLinux] does the rest.
///
/// [bounds] is where the window must be when it is neither maximized nor in full screen.
void prepareWindowOnLinux(Window window, PersistentWindowManagerState windowState, Rect bounds) {
  LoggingService.instance.logInfo('Setting window position to: ${bounds.topLeft}');
  window.position = bounds.topLeft.toNative();
  if (_isSavedOnX11(windowState)) return;

  // On the first launch there is no saved size: the window keeps the one it was created with.
  if (windowState.windowSize != null) window.contentSize = bounds.size.toNative();
  if (windowState.isFullScreen) {
    LoggingService.instance.logInfo('Setting window to full-screen mode.');
    window.isFullScreen = true;
    _doOnce(window, (WindowEvent event) => event is WindowExitedFullScreenEvent, () {
      window.contentSize = bounds.size.toNative();
      // It was not maximized before, otherwise the window would now be too tall.
      if (windowState.isMaximized) _maximizeWithWayland(window, bounds.size);
    });
  } else if (windowState.isMaximized) {
    _maximizeWithWayland(window, bounds.size);
  }
}

/// Completes the restoration of [window] as soon as it is visible, on Linux. See [prepareWindowOnLinux].
Future<void> completeWindowOnLinux(
  Window window,
  PersistentWindowManagerState windowState,
  Rect bounds, {
  Size? minimumSize,
  Size? maximumSize,
}) async {
  final bool isSavedOnX11 = _isSavedOnX11(windowState);
  if (isSavedOnX11) {
    LoggingService.instance.logInfo('Setting window bounds to: $bounds');
    // The position is repeated because GNOME shows every new window on the monitor in use.
    window.position = bounds.topLeft.toNative();
    window.contentSize = bounds.size.toNative();
  }

  // Maximized before having its size, the window would forget it. Limited while it is still settling, it would be
  // enlarged by some window managers, like the one of KDE.
  await _waitUntilSettled(window, isSavedOnX11 ? bounds.size : null);
  // With its default size the window may not have fitted in the monitor: in that case it has been moved.
  if (isSavedOnX11) window.position = bounds.topLeft.toNative();

  if (minimumSize != null) window.minimumSize = minimumSize.toNative();
  if (maximumSize != null) window.maximumSize = maximumSize.toNative();

  if (isSavedOnX11) {
    LoggingService.instance.logInfo(
      'Restoring window state: maximized=${windowState.isMaximized}, fullScreen=${windowState.isFullScreen}',
    );
    if (windowState.isMaximized) window.maximize();
    if (windowState.isFullScreen) window.isFullScreen = true;
  }
}

/// Waits until the window manager has applied what was asked to [window], which has just appeared.
///
/// It takes a few milliseconds or a few hundred, depending on the computer: the window is ready when it has its
/// [contentSize]. After one second the wait ends anyway, because some window managers decide the size themselves.
Future<void> _waitUntilSettled(Window window, Size? contentSize) async {
  for (int attempt = 0; attempt < 10; attempt++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (contentSize == null || window.contentSize.toSize() == contentSize) return;
  }
  LoggingService.instance.logWarning('The window did not take the size $contentSize.');
}

/// Whether [windowState] was saved with X11. With Wayland the saved position is always zero.
bool _isSavedOnX11(PersistentWindowManagerState windowState) {
  return windowState.windowSize != null && (windowState.windowPosition ?? Offset.zero) != Offset.zero;
}

/// Maximizes [window], and gives it its [contentSize] back the first time it is no longer maximized.
///
/// Some desktops, like Cinnamon, choose the size themselves if they have never seen the window before it was maximized.
void _maximizeWithWayland(Window window, Size contentSize) {
  LoggingService.instance.logInfo('Maximizing window.');
  window.maximize();
  _doOnce(window, (WindowEvent event) => event is WindowRestoredEvent && !window.isMaximized, () {
    window.contentSize = contentSize.toNative();
  });
}

/// Calls [action] the first time that [window] sends an event accepted by [isExpected].
void _doOnce(Window window, bool Function(WindowEvent event) isExpected, void Function() action) {
  late final ListenerId listenerId;
  listenerId = window.addListener((WindowEvent event) {
    if (!isExpected(event)) return;

    window.removeListener(listenerId);
    action();
  });
}

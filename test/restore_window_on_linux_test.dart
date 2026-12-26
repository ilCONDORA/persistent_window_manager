import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:persistent_window_manager/src/cubit/pwm_cubit.dart';
import 'package:persistent_window_manager/src/restore_window_on_linux.dart';
import 'package:window_manager/window_manager.dart';

import 'test_utils.dart';

void main() {
  const Rect bounds = Rect.fromLTWH(300, 200, 900, 600);
  late MockWindow window;

  setUpAll(registerWindowFallbackValues);

  setUp(() {
    window = MockWindow();
    stubWindow(window);
  });

  /// A state saved with X11, where the position is known, or with Wayland, where it is always zero.
  PersistentWindowManagerState savedState({
    required bool withX11,
    bool isMaximized = false,
    bool isFullScreen = false,
  }) {
    return PersistentWindowManagerState(
      windowSize: bounds.size,
      windowPosition: withX11 ? bounds.topLeft : Offset.zero,
      isMaximized: isMaximized,
      isFullScreen: isFullScreen,
    );
  }

  /// Simulates the window manager, that applies the size asked by the code under test.
  void applySize() => when(() => window.contentSize).thenReturn(bounds.size.toNative());

  /// Runs the part that follows the first frame, up to [elapsed] milliseconds after it.
  void completeWindow(FakeAsync fake, PersistentWindowManagerState state, {required int elapsed, Size? minimumSize}) {
    completeWindowOnLinux(window, state, bounds, minimumSize: minimumSize);
    fake.elapse(Duration(milliseconds: elapsed));
  }

  /// The window already has the size chosen by the app: what it reports while it is hidden is not reliable.
  test('the first launch does not change the size', () {
    // Act
    prepareWindowOnLinux(window, PersistentWindowManagerInitial(), bounds);

    // Assert
    verify(() => window.position = bounds.topLeft.toNative()).called(1);
    verifyNever(() => window.contentSize = any());
  });

  group('with X11', () {
    /// A hidden window that is resized forgets its position, and one shown already maximized can change monitor.
    test('only the position is restored while the window is hidden', () {
      // Act
      prepareWindowOnLinux(window, savedState(withX11: true, isMaximized: true, isFullScreen: true), bounds);

      // Assert
      verify(() => window.position = bounds.topLeft.toNative()).called(1);
      verifyNever(() => window.contentSize = any());
      verifyNever(() => window.maximize());
      verifyNever(() => window.isFullScreen = true);
    });

    /// Maximized before having its size, the window would later go back to the default one. The time that it takes
    /// depends on the computer.
    test('the window is maximized only when it has its size', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        final PersistentWindowManagerState state = savedState(withX11: true, isMaximized: true);

        // Act
        completeWindow(fake, state, elapsed: 400);
        verify(() => window.contentSize = bounds.size.toNative()).called(1);
        verifyNever(() => window.maximize());
        applySize();
        fake.elapse(const Duration(milliseconds: 100));

        // Assert
        verify(() => window.maximize()).called(1);
      });
    });

    /// Some window managers choose the size of the windows: waiting for the right one would last forever.
    test('the window is maximized after one second even without its size', () {
      fakeAsync((FakeAsync fake) {
        // Act
        completeWindow(fake, savedState(withX11: true, isMaximized: true), elapsed: 900);
        verifyNever(() => window.maximize());
        fake.elapse(const Duration(milliseconds: 100));

        // Assert
        verify(() => window.maximize()).called(1);
      });
    });

    /// A window that does not fit in the monitor with its default size is moved by the window manager.
    test('the position is repeated when the window has its size', () {
      fakeAsync((FakeAsync fake) {
        // Act
        completeWindow(fake, savedState(withX11: true), elapsed: 50);
        verify(() => window.position = bounds.topLeft.toNative()).called(1);
        applySize();
        fake.elapse(const Duration(milliseconds: 50));

        // Assert
        verify(() => window.position = bounds.topLeft.toNative()).called(1);
      });
    });

    /// The order lets the window go back to maximized when it leaves full screen, as if the user had done both.
    test('a maximized window goes in full screen after being maximized', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        applySize();

        // Act
        completeWindow(fake, savedState(withX11: true, isMaximized: true, isFullScreen: true), elapsed: 100);

        // Assert
        verifyInOrder([() => window.maximize(), () => window.isFullScreen = true]);
      });
    });
  });

  group('with Wayland', () {
    /// Here everything can be done before showing the window, so that the user never sees it change.
    test('size and maximized state are restored while the window is hidden', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        final PersistentWindowManagerState state = savedState(withX11: false, isMaximized: true);

        // Act
        prepareWindowOnLinux(window, state, bounds);

        // Assert
        verifyInOrder([() => window.contentSize = bounds.size.toNative(), () => window.maximize()]);
        completeWindow(fake, state, elapsed: 100);
        verifyNever(() => window.contentSize = any());
        verifyNever(() => window.maximize());
      });
    });

    /// Cinnamon has never seen the window before it was maximized, so it would choose a size by itself.
    test('a window that is no longer maximized gets its size, but only once', () async {
      // Arrange
      prepareWindowOnLinux(window, savedState(withX11: false, isMaximized: true), bounds);
      clearInteractions(window);

      // Act
      when(() => window.isMaximized).thenReturn(true);
      await window.sendEvent(const WindowRestoredEvent(windowId: 1)); // it was only minimized
      verifyNever(() => window.contentSize = any());
      when(() => window.isMaximized).thenReturn(false);
      await window.sendEvent(const WindowRestoredEvent(windowId: 1));
      await window.sendEvent(const WindowRestoredEvent(windowId: 1));

      // Assert
      verify(() => window.contentSize = bounds.size.toNative()).called(1);
    });

    /// Reopened in full screen, the window would go back to its default size.
    test('a window that leaves full screen gets its size and is maximized again, but only once', () async {
      // Arrange
      prepareWindowOnLinux(window, savedState(withX11: false, isMaximized: true, isFullScreen: true), bounds);
      verify(() => window.isFullScreen = true).called(1);
      verifyNever(() => window.maximize());
      clearInteractions(window);

      // Act
      await window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));
      await window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));

      // Assert
      verifyInOrder([() => window.contentSize = bounds.size.toNative(), () => window.maximize()]);
      verifyNever(() => window.maximize());
    });
  });

  /// Limited while it is hidden or has just appeared, the window would be enlarged by the window manager of KDE.
  test('the size limits are set only after the window has settled', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      const Size minimumSize = Size(400, 300);
      applySize();

      // Act
      completeWindow(fake, savedState(withX11: true), elapsed: 99, minimumSize: minimumSize);
      verifyNever(() => window.minimumSize = any());
      fake.elapse(const Duration(milliseconds: 1));

      // Assert
      verify(() => window.minimumSize = minimumSize.toNative()).called(1);
    });
  });
}

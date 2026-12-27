import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:persistent_window_manager/src/cubit/pwm_cubit.dart';
import 'package:persistent_window_manager/src/restore_window_on_linux.dart';
import 'package:window_manager/window_manager.dart';

import 'test_utils.dart';

void main() {
  const Rect bounds = .fromLTWH(300, 200, 900, 600);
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
  void completeWindow(
    FakeAsync fake,
    PersistentWindowManagerState state, {
    required int elapsed,
    Size? minimumSize,
    Size? maximumSize,
  }) {
    completeWindowOnLinux(window, state, bounds, minimumSize: minimumSize, maximumSize: maximumSize);
    fake.elapse(Duration(milliseconds: elapsed));
  }

  /// The window already has the size chosen by the app: what it reports while it is hidden is not reliable.
  test('the first launch does not change the size', () {
    // Act
    prepareWindowOnLinux(window, const PersistentWindowManagerState(), bounds);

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

    /// If it were maximized before having its size, the window would later go back to the default one. The time that it
    /// takes depends on the computer.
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

    /// Version 3.0 could save a position alone. The size to give back is unknown, so the window keeps the one it has.
    test('a position saved without a size does not change the size', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        final PersistentWindowManagerState state = PersistentWindowManagerState(windowPosition: bounds.topLeft);

        // Act
        prepareWindowOnLinux(window, state, bounds);
        completeWindow(fake, state, elapsed: 1000);

        // Assert
        verify(() => window.position = bounds.topLeft.toNative()).called(1);
        verifyNever(() => window.contentSize = any());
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

    /// Without this, a window reopened in full screen would go back to its default size.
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

    /// Only a window that was maximized before full screen goes back to it.
    test('a window that was not maximized only gets its size when it leaves full screen', () async {
      // Arrange
      prepareWindowOnLinux(window, savedState(withX11: false, isFullScreen: true), bounds);
      clearInteractions(window);

      // Act
      await window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));

      // Assert
      verify(() => window.contentSize = bounds.size.toNative()).called(1);
      verifyNever(() => window.maximize());
    });
  });

  group('the size limits', () {
    const Size minimumSize = Size(400, 300);
    const Size maximumSize = Size(1600, 1200);

    /// If it had limits while it is hidden or has just appeared, the window manager of KDE would enlarge the window.
    test('with X11 are set only when the window has its size', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        final PersistentWindowManagerState state = savedState(withX11: true);

        // Act
        completeWindow(fake, state, elapsed: 400, minimumSize: minimumSize, maximumSize: maximumSize);
        verifyNever(() => window.minimumSize = any());
        verifyNever(() => window.maximumSize = any());
        applySize();
        fake.elapse(const Duration(milliseconds: 100));

        // Assert
        verify(() => window.minimumSize = minimumSize.toNative()).called(1);
        verify(() => window.maximumSize = maximumSize.toNative()).called(1);
      });
    });

    /// Here the size was given before showing the window, or never on the first launch: there is nothing to wait for.
    test('with Wayland are set right after the window is shown', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        final PersistentWindowManagerState state = savedState(withX11: false);

        // Act
        completeWindow(fake, state, elapsed: 100, minimumSize: minimumSize, maximumSize: maximumSize);

        // Assert
        verify(() => window.minimumSize = minimumSize.toNative()).called(1);
        verify(() => window.maximumSize = maximumSize.toNative()).called(1);
      });
    });
  });
}

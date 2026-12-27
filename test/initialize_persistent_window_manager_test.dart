import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:persistent_window_manager/src/cubit/pwm_cubit.dart';
import 'package:persistent_window_manager/src/initialize_persistent_window_manager.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'test_utils.dart';

void main() {
  late MockStorage storage;
  late MockWindow window;

  setUpAll(registerWindowFallbackValues);

  setUp(() {
    // Without this the tests would run as if they were on Android, where the package does nothing.
    debugDefaultTargetPlatformOverride = .windows;
    storage = MockStorage();
    initializeMockStorage(storage);
    window = MockWindow();
    stubWindow(window);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    return PersistentWindowManagerCubit.instance.close();
  });

  /// Makes the storage answer as if the window had been closed in this state.
  void saveWindow({
    Size windowSize = const Size(800, 600),
    Offset windowPosition = const Offset(100, 100),
    bool isMaximized = false,
    bool isFullScreen = false,
  }) {
    final PersistentWindowManagerState savedState = PersistentWindowManagerState(
      windowSize: windowSize,
      windowPosition: windowPosition,
      isMaximized: isMaximized,
      isFullScreen: isFullScreen,
    );
    when(() => storage.read(any())).thenReturn(savedState.toJson());
  }

  /// Shows the window after the longest possible wait: in a unit test the first frame never comes.
  void showWindow(FakeAsync fake) {
    showWindowWhenReady(window);
    fake.elapse(const Duration(seconds: 1));
  }

  /// The bounds come last, so that the limits also apply to a size saved when they were different.
  test('the size limits are set before the bounds, without showing the window', () {
    // Arrange
    const Size minimumSize = Size(400, 300);
    const Size maximumSize = Size(1600, 1200);

    // Act
    prepareWindow(window, minimumSize: minimumSize, maximumSize: maximumSize);

    // Assert
    verifyInOrder([
      () => window.minimumSize = minimumSize.toNative(),
      () => window.maximumSize = maximumSize.toNative(),
      () => window.bounds = any(),
    ]);
    verifyNever(() => window.show());
  });

  /// After a hot restart the native window is still in the state in which the previous run left it.
  test('the window leaves its current state before the saved one is restored', () {
    // Arrange
    stubWindow(window, isMinimized: true, isMaximized: true, isFullScreen: true);

    // Act
    prepareWindow(window);

    // Assert
    verifyInOrder([
      () => window.isFullScreen = false,
      () => window.unmaximize(),
      () => window.restore(),
      () => window.bounds = any(),
    ]);
  });

  /// If it were maximized before having its bounds, the window would not know where to go back to.
  test('a maximized window gets its bounds, then is maximized, then is shown', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      saveWindow(isMaximized: true);

      // Act
      prepareWindow(window);
      showWindow(fake);

      // Assert
      verifyInOrder([() => window.bounds = any(), () => window.maximize(), () => window.show()]);
    });
  });

  /// Whatever delays the first frame, the window must not stay hidden forever.
  test('the window is shown, and then tracked, one second later even without the first frame', () {
    fakeAsync((FakeAsync fake) {
      // Act
      showWindowWhenReady(window);
      fake.elapse(const Duration(milliseconds: 999));
      verifyNever(() => window.show());
      fake.elapse(const Duration(milliseconds: 1));

      // Assert
      verifyInOrder([() => window.show(), () => window.focus(), () => window.addListener(any())]);
    });
  });

  /// With X11 a hidden window accepts only its position: the other tests are in restore_window_on_linux_test.dart.
  test('on Linux a maximized window is maximized only after being shown', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      debugDefaultTargetPlatformOverride = .linux;
      saveWindow(isMaximized: true);

      // Act
      prepareWindow(window);
      verifyNever(() => window.maximize());
      showWindow(fake);
      fake.elapse(const Duration(seconds: 1));

      // Assert
      verifyInOrder([() => window.show(), () => window.maximize(), () => window.addListener(any())]);
    });
  });

  group('restoring full screen', () {
    /// Entering full screen while the window is hidden avoids showing the transition to the user.
    test('on Windows the window enters full screen before being shown', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        saveWindow(isFullScreen: true);

        // Act
        prepareWindow(window);
        showWindow(fake);

        // Assert
        verifyInOrder([() => window.isFullScreen = true, () => window.show()]);
        verifyNever(() => window.isFullScreen = true);
      });
    });

    /// macOS cannot do it with a hidden window: it forgets the previous bounds, or the app crashes.
    test('on macOS the window enters full screen only after being shown', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        debugDefaultTargetPlatformOverride = .macOS;
        saveWindow(isFullScreen: true);

        // Act
        prepareWindow(window);
        showWindow(fake);

        // Assert
        verifyInOrder([() => window.show(), () => window.isFullScreen = true]);
        verifyNever(() => window.isFullScreen = true);
      });
    });

    /// The user expects to find the window as it was before full screen, even after a restart.
    test('a window that was maximized is maximized again when it leaves full screen, but only once', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        saveWindow(isMaximized: true, isFullScreen: true);
        prepareWindow(window);
        showWindow(fake);
        clearInteractions(window);

        // Act
        window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));
        window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));
        fake.flushMicrotasks();

        // Assert
        verify(() => window.maximize()).called(1);
      });
    });
  });

  group('restoring the bounds', () {
    // The displays cannot be faked: these tests use the real ones, and are skipped where there are none.
    final Rect? workArea = DisplayManager.instance.getPrimary()?.workArea.toRect();
    const Size windowSize = Size(300, 200);

    /// The size is the one that the app has chosen for its window.
    test('on the first launch the window is centered on the primary display', () {
      // Arrange
      when(() => window.size).thenReturn(windowSize.toNative());

      // Act
      prepareWindow(window);

      // Assert
      final Rect centeredBounds = Alignment.center.inscribe(windowSize, workArea!);
      verify(() => window.bounds = centeredBounds.toNative()).called(1);
    });

    /// The everyday case: the window must go back exactly where it was.
    test('a reachable window goes back to its place', () {
      // Arrange
      final Offset savedPosition = workArea!.topLeft + const Offset(50, 50);
      saveWindow(windowSize: windowSize, windowPosition: savedPosition);

      // Act
      prepareWindow(window);

      // Assert
      verify(() => window.bounds = (savedPosition & windowSize).toNative()).called(1);
    });

    /// Restoring this position would open the window where nobody can see it.
    test('a window out of reach is centered on the primary display', () {
      // Arrange
      saveWindow(windowSize: windowSize, windowPosition: const Offset(100000, 100000));

      // Act
      prepareWindow(window);

      // Assert
      final Rect centeredBounds = Alignment.center.inscribe(windowSize, workArea!);
      verify(() => window.bounds = centeredBounds.toNative()).called(1);
    });
  }, skip: DisplayManager.instance.getPrimary() == null ? 'No display connected' : false);

  group('isWindowReachable', () {
    // Two monitors side by side, in logical pixels: the secondary one is on the left of the primary one.
    const Rect primaryMonitor = .fromLTWH(0, 0, 2752, 1104);
    const Rect secondaryMonitor = .fromLTWH(-1920, 118, 1920, 1032);
    const List<Rect> bothMonitors = [primaryMonitor, secondaryMonitor];

    /// The everyday case: the window was left on the secondary monitor, and the monitor is still there.
    test('a window on a connected monitor is reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(-1800, 270, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, bothMonitors);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Same window as above, but its monitor was unplugged.
    test('a window whose monitor is gone is not reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(-1800, 270, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// A position far away from everything, on the other side.
    test('a window beyond the last monitor is not reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(7200, 240, 800, 600);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, bothMonitors);

      // Assert
      expect(isReachable, isFalse);
    });

    /// Windows gives a slightly negative position to a window snapped to the left edge: it must be respected.
    test('a window snapped to the left edge is reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(-7, 0, 1390, 1104);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Whoever keeps a window half out of the screen wants to find it there again.
    test('a window with 200 pixels of title bar visible is reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(2552, 200, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Too little to be grabbed easily.
    test('a window with less than 200 pixels of title bar visible is not reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(2553, 200, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// The visible 148 pixels are the minimize, maximize and close buttons: there is nothing to drag.
    test('a window that shows only its buttons is not reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(-852, 200, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// The visible half of the title bar is enough to grab it.
    test('a window with half of the title bar above the screen is reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(500, -16, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Most of the window is visible, but not the part that is needed to move it.
    test('a window with more than half of the title bar above the screen is not reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(500, -17, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// It can happen on Linux and in virtual machines.
    test('any window when no monitor is reported is not reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(500, 500, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, []);

      // Assert
      expect(isReachable, isFalse);
    });

    /// Such a window can never show the 200 pixels that are normally required: being fully visible must be enough.
    test('a window narrower than 200 pixels, but fully visible, is reachable', () {
      // Arrange
      const Rect windowBounds = .fromLTWH(500, 500, 120, 90);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });
  });
}

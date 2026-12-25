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
    storage = MockStorage();
    initializeMockStorage(storage);
    window = MockWindow();
    stubWindow(window);
  });

  tearDown(() => PersistentWindowManagerCubit.instance.close());

  /// The window must be ready before the first frame, but showing it is up to a later step.
  test('_prepareWindow: applies the size limits without showing the window', () {
    // Arrange
    const Size minimumSize = Size(400, 300);
    const Size maximumSize = Size(1600, 1200);

    // Act
    setupWindowManagerForTest(window, minimumSize: minimumSize, maximumSize: maximumSize);

    // Assert
    verify(() => window.minimumSize = minimumSize.toNative()).called(1);
    verify(() => window.maximumSize = maximumSize.toNative()).called(1);
    verifyNever(() => window.show());
  });

  group('restoring full screen', () {
    /// Makes the storage answer as if the window had been closed in full screen.
    void saveFullScreen({required bool isMaximized}) {
      final PersistentWindowManagerState savedState = PersistentWindowManagerState(
        windowSize: const Size(800, 600),
        windowPosition: const Offset(100, 100),
        isMaximized: isMaximized,
        isFullScreen: true,
      );
      when(() => storage.read(any())).thenReturn(savedState.toJson());
    }

    tearDown(() => debugDefaultTargetPlatformOverride = null);

    /// Entering full screen while the window is hidden avoids showing the transition to the user.
    test('on Windows the window enters full screen before being shown', () {
      // Arrange
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      saveFullScreen(isMaximized: false);

      // Act
      setupWindowManagerForTest(window);
      showWindowForTest(window);

      // Assert
      verifyInOrder([() => window.isFullScreen = true, () => window.show()]);
      verifyNever(() => window.isFullScreen = true);
    });

    /// macOS cannot do it with a hidden window: it forgets the previous bounds, or the app crashes.
    test('on macOS the window enters full screen only after being shown', () {
      // Arrange
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      saveFullScreen(isMaximized: false);

      // Act
      setupWindowManagerForTest(window);
      showWindowForTest(window);

      // Assert
      verifyInOrder([() => window.show(), () => window.isFullScreen = true]);
      verifyNever(() => window.isFullScreen = true);
    });

    /// The user expects to find the window as it was before full screen, even after a restart.
    test('a window that was maximized is maximized again when it leaves full screen, but only once', () async {
      // Arrange
      saveFullScreen(isMaximized: true);
      setupWindowManagerForTest(window);
      showWindowForTest(window);
      clearInteractions(window);

      // Act
      await window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));
      await window.sendEvent(const WindowExitedFullScreenEvent(windowId: 1));

      // Assert
      verify(() => window.maximize()).called(1);
    });
  });

  group('restoring the saved position', () {
    // The displays cannot be faked: these tests use the real ones, and are skipped where there are none.
    final Rect? workArea = DisplayManager.instance.getPrimary()?.workArea.toRect();
    const Size windowSize = Size(300, 200);

    /// Makes the storage answer as if the window had been left at [windowPosition].
    void saveWindowPosition(Offset windowPosition) {
      final PersistentWindowManagerState savedState = PersistentWindowManagerState(
        windowSize: windowSize,
        windowPosition: windowPosition,
      );
      when(() => storage.read(any())).thenReturn(savedState.toJson());
    }

    /// The everyday case: the window must go back exactly where it was.
    test('a reachable window goes back to its place', () {
      // Arrange
      final Offset savedPosition = workArea!.topLeft + const Offset(50, 50);
      saveWindowPosition(savedPosition);

      // Act
      setupWindowManagerForTest(window);

      // Assert
      verify(() => window.bounds = (savedPosition & windowSize).toNative()).called(1);
    });

    /// Restoring this position would open the window where nobody can see it.
    test('a window out of reach is centered on the primary display', () {
      // Arrange
      const Offset savedPosition = Offset(100000, 100000);
      saveWindowPosition(savedPosition);

      // Act
      setupWindowManagerForTest(window);

      // Assert
      final Rect centeredBounds = Alignment.center.inscribe(windowSize, workArea!);
      verify(() => window.bounds = centeredBounds.toNative()).called(1);
      verifyNever(() => window.bounds = (savedPosition & windowSize).toNative());
    });
  }, skip: DisplayManager.instance.getPrimary() == null ? 'No display connected' : false);

  group('isWindowReachable', () {
    // Two monitors side by side, in logical pixels: the secondary one is on the left of the primary one.
    const Rect primaryMonitor = Rect.fromLTWH(0, 0, 2752, 1104);
    const Rect secondaryMonitor = Rect.fromLTWH(-1920, 118, 1920, 1032);
    const List<Rect> bothMonitors = [primaryMonitor, secondaryMonitor];

    /// The everyday case: the window was left on the secondary monitor, and the monitor is still there.
    test('a window on a connected monitor is reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(-1800, 270, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, bothMonitors);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Same window as above, but its monitor was unplugged.
    test('a window whose monitor is gone is not reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(-1800, 270, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// A position far away from everything, on the other side.
    test('a window beyond the last monitor is not reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(7200, 240, 800, 600);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, bothMonitors);

      // Assert
      expect(isReachable, isFalse);
    });

    /// Windows gives a slightly negative position to a window snapped to the left edge: it must be respected.
    test('a window snapped to the left edge is reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(-7, 0, 1390, 1104);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Whoever keeps a window half out of the screen wants to find it there again.
    test('a window with 300 pixels of title bar visible is reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(2452, 200, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });

    /// Too little to be grabbed easily.
    test('a window with 100 pixels of title bar visible is not reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(2652, 200, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// The visible 148 pixels are the minimize, maximize and close buttons: there is nothing to drag.
    test('a window that shows only its buttons is not reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(-852, 200, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// Most of the window is visible, but not the part that is needed to move it.
    test('a window with the title bar above the screen is not reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(500, -40, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isFalse);
    });

    /// It can happen on Linux and in virtual machines.
    test('any window when no monitor is reported is not reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(500, 500, 1000, 700);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, []);

      // Assert
      expect(isReachable, isFalse);
    });

    /// Such a window can never show the 200 pixels that are normally required: being fully visible must be enough.
    test('a window narrower than 200 pixels, but fully visible, is reachable', () {
      // Arrange
      const Rect windowBounds = Rect.fromLTWH(500, 500, 120, 90);

      // Act
      final bool isReachable = isWindowReachable(windowBounds, [primaryMonitor]);

      // Assert
      expect(isReachable, isTrue);
    });
  });
}

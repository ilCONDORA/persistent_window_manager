import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:persistent_window_manager/src/cubit/pwm_cubit.dart';
import 'package:window_manager/window_manager.dart';

import 'test_utils.dart';

void main() {
  late MockStorage storage;
  late MockWindow window;
  late PersistentWindowManagerCubit cubit;

  setUpAll(registerWindowFallbackValues);

  setUp(() {
    storage = MockStorage();
    initializeMockStorage(storage);
    window = MockWindow();
    stubWindow(window);
    cubit = PersistentWindowManagerCubit.instance;
  });

  tearDown(() => cubit.close());

  /// Simulates a change of the window, then waits until it has been still long enough to be saved.
  void moveWindowAndWait(FakeAsync fake) {
    window.sendEvent(windowMovedEvent);
    fake.elapse(const Duration(milliseconds: 500));
  }

  /// All monitors share one coordinate space. Correcting the position by their scale, as 3.x had to do, would now move
  /// the window at every launch.
  test('saves the position exactly as the window reports it', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      when(() => window.position).thenReturn(const Offset(-1800, 270.4).toNative());
      cubit.startWindowTracking(window);

      // Act
      moveWindowAndWait(fake);

      // Assert
      expect(cubit.state.windowPosition, const Offset(-1800, 270.4));
    });
  });

  /// On Linux a hidden window has no title bar yet: with the title bar in its size, it would grow at every launch.
  test('saves the size without the title bar on Linux', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      debugDefaultTargetPlatformOverride = .linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      cubit.startWindowTracking(window);

      // Act
      moveWindowAndWait(fake);

      // Assert
      expect(cubit.state.windowSize, const Size(790, 566));
    });
  });

  group('startWindowTracking', () {
    /// While the window is moving nothing must be saved, otherwise every event would write to the disk.
    test('updates size, position, and flags only when the window is still', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        cubit.startWindowTracking(window);

        // Act
        window.sendEvent(windowMovedEvent);
        fake.elapse(const Duration(milliseconds: 400));
        final Size? sizeWhileMoving = cubit.state.windowSize;
        moveWindowAndWait(fake);

        // Assert
        expect(sizeWhileMoving, isNull);
        expect(cubit.state.windowSize, const Size(800, 600));
        expect(cubit.state.windowPosition, const Offset(100, 100));
        expect(cubit.state.isMaximized, isFalse);
        expect(cubit.state.isFullScreen, isFalse);
      });
    });

    /// Only the first call may listen, otherwise every event would be handled twice.
    test('duplicate call is a no-op (guard fires, logs warning)', () {
      // Arrange
      cubit.startWindowTracking(window);

      // Act
      cubit.startWindowTracking(window); // _trackedWindow != null → guard

      // Assert
      verify(() => window.addListener(any())).called(1);
    });
  });

  group('tracking skips size/position when window is', () {
    /// A maximized window is as big as the monitor: that is not the size to go back to.
    test('maximized', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        stubWindow(window, isMaximized: true);
        cubit.startWindowTracking(window);

        // Act
        moveWindowAndWait(fake);

        // Assert
        expect(cubit.state.windowSize, isNull);
        expect(cubit.state.windowPosition, isNull);
        expect(cubit.state.isMaximized, isTrue);
      });
    });

    /// A minimized window is parked off-screen: nothing it reports is worth saving.
    test('minimized', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        stubWindow(window, isMinimized: true);
        cubit.startWindowTracking(window);

        // Act
        moveWindowAndWait(fake);

        // Assert
        expect(cubit.state.windowSize, isNull);
        expect(cubit.state.windowPosition, isNull);
      });
    });

    /// Same reason as the maximized case.
    test('fullscreen', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        stubWindow(window, isFullScreen: true);
        cubit.startWindowTracking(window);

        // Act
        moveWindowAndWait(fake);

        // Assert
        expect(cubit.state.windowSize, isNull);
        expect(cubit.state.windowPosition, isNull);
        expect(cubit.state.isFullScreen, isTrue);
      });
    });
  });

  group('the bounds to go back to after a maximized window', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    /// Simulates a window that has just changed its bounds, without waiting for them to be saved.
    void changeWindow(Rect bounds, {bool isMaximized = false}) {
      when(() => window.isMaximized).thenReturn(isMaximized);
      when(() => window.bounds).thenReturn(bounds.toNative());
      when(() => window.size).thenReturn(bounds.size.toNative());
      when(() => window.position).thenReturn(bounds.topLeft.toNative());
      window.sendEvent(windowMovedEvent);
    }

    /// macOS enlarges the window step by step, and says that it is maximized only at the end. Without this check, the
    /// second to last step would be saved: a window just a few pixels smaller than the maximized one.
    test('are not a step of the animation on macOS', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        debugDefaultTargetPlatformOverride = .macOS;
        cubit.startWindowTracking(window);
        moveWindowAndWait(fake);

        // Act
        changeWindow(const Rect.fromLTWH(50, 60, 1300, 800));
        changeWindow(const Rect.fromLTWH(9, 29, 1717, 998));
        changeWindow(const Rect.fromLTWH(0, 25, 1728, 1002), isMaximized: true);
        fake.elapse(const Duration(milliseconds: 500));

        // Assert
        expect(cubit.state.isMaximized, isTrue);
        expect(cubit.state.windowPosition! & cubit.state.windowSize!, const Rect.fromLTWH(100, 100, 800, 600));
      });
    });

    /// With Win + arrows a window crosses several places in less than a second, too fast for them to be saved.
    test('are the last ones before maximizing on Windows, even if they lasted a moment', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        debugDefaultTargetPlatformOverride = .windows;
        cubit.startWindowTracking(window);
        moveWindowAndWait(fake);

        // Act
        changeWindow(const Rect.fromLTWH(-960, 0, 960, 540)); // a quarter of the monitor on the left
        fake.elapse(const Duration(milliseconds: 200));
        changeWindow(const Rect.fromLTWH(-1920, 0, 1920, 1080), isMaximized: true);
        fake.elapse(const Duration(milliseconds: 500));

        // Assert
        expect(cubit.state.isMaximized, isTrue);
        expect(cubit.state.windowPosition! & cubit.state.windowSize!, const Rect.fromLTWH(-960, 0, 960, 540));
      });
    });

    /// Win + Shift + arrow moves a maximized window without ever making it normal. The window is wider than the new
    /// monitor, so it must be reduced in width and centered in height.
    test('follow the window to another monitor', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        cubit.startWindowTracking(window);
        changeWindow(const Rect.fromLTWH(100, 100, 2400, 600));
        fake.elapse(const Duration(milliseconds: 500));

        // Act
        changeWindow(const Rect.fromLTWH(-1920, 0, 1920, 1080), isMaximized: true);
        fake.elapse(const Duration(milliseconds: 500));

        // Assert
        expect(cubit.state.windowPosition! & cubit.state.windowSize!, const Rect.fromLTWH(-1920, 240, 1920, 600));
      });
    });

    /// In the first half second nothing is saved yet. The last reading may be a step of the animation, but at least it
    /// tells on which monitor the window is.
    test('are the last ones on macOS too, when nothing is saved yet', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        debugDefaultTargetPlatformOverride = .macOS;
        cubit.startWindowTracking(window);

        // Act
        changeWindow(const Rect.fromLTWH(-1800, 100, 800, 600));
        changeWindow(const Rect.fromLTWH(-1920, 0, 1920, 1080), isMaximized: true);
        fake.elapse(const Duration(milliseconds: 500));

        // Assert
        expect(cubit.state.windowPosition! & cubit.state.windowSize!, const Rect.fromLTWH(-1800, 100, 800, 600));
      });
    });

    /// On the first launch the window may not send any event until it is maximized.
    test('are known even if maximizing is the first thing that happens', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        cubit.startWindowTracking(window);
        fake.elapse(const Duration(milliseconds: 500));

        // Act
        changeWindow(const Rect.fromLTWH(0, 0, 1920, 1080), isMaximized: true);
        fake.elapse(const Duration(milliseconds: 500));

        // Assert
        expect(cubit.state.windowPosition! & cubit.state.windowSize!, const Rect.fromLTWH(100, 100, 800, 600));
      });
    });
  });

  /// macOS reports every full-screen window as maximized too. Believing it would maximize, at the next launch, a window
  /// that the user never maximized.
  test('full screen does not change the maximized flag', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      cubit.startWindowTracking(window);
      moveWindowAndWait(fake); // the window is neither maximized nor full-screen
      stubWindow(window, isMaximized: true, isFullScreen: true);

      // Act
      moveWindowAndWait(fake);

      // Assert
      expect(cubit.state.isFullScreen, isTrue);
      expect(cubit.state.isMaximized, isFalse);
    });
  });

  /// An event that changes nothing, like the window getting the focus, must not write to the storage.
  test('tracking does not emit when the state is already up-to-date', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      cubit.startWindowTracking(window);
      moveWindowAndWait(fake); // first event sets state
      final PersistentWindowManagerState stateAfterFirstEvent = cubit.state;

      // Act
      moveWindowAndWait(fake); // second event completes with same values

      // Assert
      expect(cubit.state, same(stateAfterFirstEvent));
    });
  });

  /// One failed reading must not stop the following ones.
  test('tracking recovers after an error', () {
    fakeAsync((FakeAsync fake) {
      // Arrange
      cubit.startWindowTracking(window);
      when(() => window.isMinimized).thenThrow(Exception('native error'));
      moveWindowAndWait(fake); // first event: throws → catch
      when(() => window.isMinimized).thenReturn(false); // restore working mock

      // Act
      moveWindowAndWait(fake); // second event: succeeds

      // Assert
      expect(cubit.state.windowSize, const Size(800, 600));
    });
  });

  group('when the window is about to close', () {
    /// The half second of waiting must be skipped, otherwise the last change would be lost.
    test('the state is written before the listener completes', () async {
      // Arrange
      cubit.startWindowTracking(window);
      const PersistentWindowManagerState expectedState = PersistentWindowManagerState(
        windowSize: Size(800, 600),
        windowPosition: Offset(100, 100),
      );

      // Act
      await window.sendEvent(closeRequestedEvent);

      // Assert
      expect(cubit.state, expectedState);
      verify(() => storage.write('PersistentWindowManagerCubit', expectedState.toJson())).called(greaterThan(0));
    });

    /// A listener that fails counts as a veto: with an error here, the user could not close the window any more.
    test('a storage error does not keep the window open', () async {
      // Arrange
      cubit.startWindowTracking(window);
      when(() => storage.write(any(), any())).thenThrow(Exception('disk full'));

      // Act
      final Future<void> closing = Future<void>.value(window.sendEvent(closeRequestedEvent));

      // Assert
      await expectLater(closing, completes);
    });

    /// Same danger as the error: a storage that never answers would keep the window open forever.
    test('a storage that never answers keeps the window open for one second at most', () {
      fakeAsync((FakeAsync fake) {
        // Arrange
        cubit.startWindowTracking(window);
        when(() => storage.write(any(), any())).thenAnswer((_) => Completer<void>().future);
        bool isClosed = false;

        // Act
        Future<void>.value(window.sendEvent(closeRequestedEvent)).then((_) => isClosed = true);
        fake.elapse(const Duration(milliseconds: 900));
        final bool isClosedTooEarly = isClosed;
        fake.elapse(const Duration(milliseconds: 100));

        // Assert
        expect(isClosedTooEarly, isFalse);
        expect(isClosed, isTrue);
      });
    });
  });

  group('serialization', () {
    test('toJson / fromJson round-trip preserves all fields', () {
      const state = PersistentWindowManagerState(
        windowSize: Size(1280, 720),
        windowPosition: Offset(50, 75),
        isMaximized: true,
      );
      expect(cubit.fromJson(cubit.toJson(state)!), equals(state));
    });

    test('fromJson handles null optional fields', () {
      final state = cubit.fromJson({
        'windowSize': null,
        'windowPosition': null,
        'isMaximized': false,
        'isFullScreen': false,
      });
      expect(state?.windowSize, isNull);
      expect(state?.windowPosition, isNull);
    });
  });

  /// After close nothing may keep the window or the old instance alive.
  test('close stops the tracking and resets the singleton', () async {
    // Arrange
    cubit.startWindowTracking(window);

    // Act
    await cubit.close();

    // Assert
    verify(() => window.removeListener(1)).called(1);
    final PersistentWindowManagerCubit newCubit = PersistentWindowManagerCubit.instance;
    expect(newCubit, isNot(same(cubit)));
    cubit = newCubit; // hand off to tearDown
  });
}

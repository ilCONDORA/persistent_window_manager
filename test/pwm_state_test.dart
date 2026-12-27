import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:persistent_window_manager/src/cubit/pwm_cubit.dart';

void main() {
  group('PersistentWindowManagerState', () {
    // No field has its default value: one that is forgotten somewhere changes the result.
    const PersistentWindowManagerState state = PersistentWindowManagerState(
      windowSize: Size(800, 600),
      windowPosition: Offset(100, 200),
      isMaximized: true,
      isFullScreen: true,
    );

    /// Two states that are equal are saved only once: a field that is not compared would never be saved alone.
    test('is different when any of its fields changes', () {
      // Arrange
      final List<PersistentWindowManagerState> changedStates = [
        state.copyWith(windowSize: const Size(801, 600)),
        state.copyWith(windowPosition: const Offset(101, 200)),
        state.copyWith(isMaximized: false),
        state.copyWith(isFullScreen: false),
      ];

      // Act
      final Iterable<PersistentWindowManagerState> equalStates = changedStates.where(
        (PersistentWindowManagerState changedState) => changedState == state,
      );

      // Assert
      expect(equalStates, isEmpty);
    });

    /// The fields that are not mentioned must keep their value.
    test('copyWith changes only the given fields', () {
      // Act
      final PersistentWindowManagerState copiedState = state.copyWith(isMaximized: false);

      // Assert
      const PersistentWindowManagerState expectedState = PersistentWindowManagerState(
        windowSize: Size(800, 600),
        windowPosition: Offset(100, 200),
        isFullScreen: true,
      );
      expect(copiedState, expectedState);
    });

    /// What is read at the next launch must be what was saved.
    test('is the same after being converted to JSON and back', () {
      // Act
      final PersistentWindowManagerState readState = .fromJson(state.toJson());

      // Assert
      expect(readState, state);
    });

    /// On the first launch there is no size or position: they must not become zero, or the window would have no size.
    test('without size and position is the same after being converted to JSON and back', () {
      // Arrange
      const PersistentWindowManagerState initialState = PersistentWindowManagerState();

      // Act
      final PersistentWindowManagerState readState = .fromJson(initialState.toJson());

      // Assert
      expect(readState, initialState);
    });

    /// After an upgrade the window must reopen where the user left it. The scale factor was saved only by 3.0.
    test('is read from what version 3 saved', () {
      // Arrange
      const Map<String, dynamic> savedJson = {
        'positionScaleFactor': 1.25,
        'windowSize': {'width': 800.0, 'height': 600.0},
        'windowPosition': {'x': 100.0, 'y': 200.0},
        'isMaximized': true,
        'isFullScreen': true,
      };

      // Act
      final PersistentWindowManagerState readState = .fromJson(savedJson);

      // Assert
      expect(readState, state);
    });
  });
}

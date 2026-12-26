import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/center_window_in_area.dart';
import '../utils/logging_service.dart';
import '../utils/read_restorable_size.dart';

part 'pwm_state.dart';

/// Persists and restores desktop window size, position, maximized and full-screen state.
/// The window is read at every event it sends, and saved when it has been still for half a second or is about to close.
/// Window size and position are those to go back to: they are not refreshed while the window is minimized, maximized or
/// full-screen, except to follow it to another monitor.
///
/// Positions are logical pixels in the coordinate space that window_manager shares between all monitors, whatever their
/// scale. They must be saved and restored as they are: any conversion would move the window at every launch.
///
/// **IMPORTANT:** [HydratedBloc.storage] must be initialised before this cubit is instantiated.
class PersistentWindowManagerCubit extends HydratedCubit<PersistentWindowManagerState> {
  PersistentWindowManagerCubit()
    : assert(
        () {
          try {
            HydratedBloc.storage;
            return true;
            // coverage:ignore-start
          } catch (_) {
            return false;
          }
          // coverage:ignore-end
        }(),
        'HydratedBloc.storage is not initialized. Please ensure that HydratedBloc.storage is set using HydratedStorage.build() in the main().',
      ),
      super(PersistentWindowManagerInitial());

  static PersistentWindowManagerCubit? _instance;
  static PersistentWindowManagerCubit get instance => _instance ??= PersistentWindowManagerCubit();

  /// How long the window must be still before its state is saved.
  ///
  /// A window that is being dragged sends many events per second: without this pause, each one would write to the disk.
  static const Duration _saveDelay = Duration(milliseconds: 500);

  Window? _trackedWindow;
  ListenerId? _windowListenerId;
  Timer? _saveTimer;

  /// What the window reported at its last event. It becomes the [state], and is saved, only after [_saveDelay].
  late PersistentWindowManagerState _latestState = state;

  /// The key of the saved state.
  ///
  /// By default it is the name of this class, which changes in obfuscated apps and would change if the class was renamed:
  /// in both cases the saved state would be lost.
  @override
  String get storagePrefix => 'PersistentWindowManagerCubit';

  /// Starts tracking [window], to save its size, position, maximized and full-screen state when they change.
  /// Tracking stops automatically when the cubit is closed.
  void startWindowTracking(Window window) {
    LoggingService.instance.logInfo('Starting window tracking.');
    // If it is already tracking, do nothing.
    if (_trackedWindow != null) {
      LoggingService.instance.logWarning('Window tracking is already active.');
      return;
    }

    _trackedWindow = window;
    _windowListenerId = window.addListener((WindowEvent event) => _handleWindowEvent(window, event));
    // The first reading does not wait for an event: even a window maximized right away needs bounds to go back to.
    _saveTimer = Timer(_saveDelay, () {
      _readWindowState(window);
      _saveLatestState();
    });
  }

  /// Reads [window] at every event, but postpones saving until the events stop, unless the window is about to close.
  Future<void> _handleWindowEvent(Window window, WindowEvent event) async {
    _saveTimer?.cancel();
    _readWindowState(window);

    if (event is WindowCloseRequestedEvent) {
      await _saveBeforeClosing();
    } else {
      _saveTimer = Timer(_saveDelay, _saveLatestState);
    }
  }

  /// Reads the state of [window] into [_latestState].
  void _readWindowState(Window window) {
    try {
      // A minimized window is parked off-screen and no longer tells whether it was maximized: keep the last known state.
      if (window.isMinimized) {
        LoggingService.instance.logInfo('Window is minimized. Keeping the last known state.');
        return;
      }

      final bool fullScreen = window.isFullScreen;
      // In full screen macOS reports the window as maximized even if it was not: keep the last known value.
      final bool maximized = fullScreen ? _latestState.isMaximized : window.isMaximized;

      // A maximized or full-screen window is as big as the monitor: that is not the size to go back to.
      if (maximized || fullScreen) {
        _latestState = _findNormalState(window).copyWith(isMaximized: maximized, isFullScreen: fullScreen);
      } else {
        _latestState = PersistentWindowManagerState(
          windowSize: readRestorableSize(window),
          windowPosition: window.position.toOffset(),
        );
      }
      LoggingService.instance.logInfo(
        'Window state: maximized=$maximized, fullScreen=$fullScreen, '
        'size=${_latestState.windowSize}, position=${_latestState.windowPosition}',
      );
    } catch (e, stackTrace) {
      LoggingService.instance.logError('Error while reading window state.', error: e, stackTrace: stackTrace);
    }
  }

  /// The state with the size and position that [window], now maximized or in full screen, had before.
  PersistentWindowManagerState _findNormalState(Window window) {
    // Windows maximizes a window in one step, so what was read last is what the user left. macOS does it with an
    // animation, and reports each step of it: there, and on Linux to be safe, what was saved is preferred if it exists.
    final bool useLastReading = defaultTargetPlatform == .windows || state.windowPosition == null;
    final PersistentWindowManagerState normalState = useLastReading ? _latestState : state;
    final PersistentWindowManagerState(:Size? windowSize, :Offset? windowPosition) = normalState;
    if (windowSize == null || windowPosition == null) return normalState;

    // A window can change monitor while it stays maximized, for example with Win + Shift + arrow. The position to go
    // back to must follow it, because it also decides on which monitor the window is reopened.
    final Rect monitorBounds = window.bounds.toRect();
    if (monitorBounds.contains((windowPosition & windowSize).center)) return normalState;

    final Rect normalBounds = centerWindowInArea(windowSize, monitorBounds);
    return normalState.copyWith(windowSize: normalBounds.size, windowPosition: normalBounds.topLeft);
  }

  /// Emits [_latestState] if it has changed. Emitting it also writes it to the storage.
  void _saveLatestState() {
    final bool hasChanges = _latestState != state;
    LoggingService.instance.logInfo('Has window state changes: $hasChanges');

    if (hasChanges) {
      emit(_latestState);
      LoggingService.instance.logInfo('New window state emitted.');
    }
  }

  /// Saves the last state right away and waits for the storage, so that a change made right before closing is not lost.
  ///
  /// The window stays open until this completes, and a listener that fails counts as a veto. This is why every error is
  /// caught and the wait has a limit: losing a position is better than a window that cannot be closed.
  Future<void> _saveBeforeClosing() async {
    try {
      _saveLatestState();
      await HydratedBloc.storage.write(storageToken, toJson(state)).timeout(const Duration(seconds: 1));
      LoggingService.instance.logInfo('Window state saved before closing.');
    } catch (e, stackTrace) {
      LoggingService.instance.logError(
        'Error while saving window state before closing.',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<void> close() {
    _saveTimer?.cancel();
    if (_windowListenerId case final ListenerId listenerId) _trackedWindow?.removeListener(listenerId);
    _instance = null;
    return super.close();
  }

  @override
  PersistentWindowManagerState? fromJson(Map<String, dynamic> json) => PersistentWindowManagerState.fromJson(json);

  @override
  Map<String, dynamic>? toJson(PersistentWindowManagerState state) => state.toJson();
}

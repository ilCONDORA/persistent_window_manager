part of 'pwm_cubit.dart';

/// Immutable snapshot of the window, persisted by [PersistentWindowManagerCubit].
///
/// Size and position are those that the window has when it is neither maximized nor in full screen. They are null until
/// they are saved for the first time.
class const PersistentWindowManagerState({
  /// The size in logical pixels, without the title bar on Linux. See [readRestorableSize].
  final Size? windowSize,

  /// The position in logical pixels. With Wayland it is always zero, because apps cannot know where their windows are.
  final Offset? windowPosition,

  /// Whether the window is maximized, or will be again when it leaves full screen.
  final bool isMaximized = false,

  final bool isFullScreen = false,
}) extends Equatable {
  /// Returns a new instance with the specified fields replaced.
  PersistentWindowManagerState copyWith({
    Size? windowSize,
    Offset? windowPosition,
    bool? isMaximized,
    bool? isFullScreen,
  }) {
    return PersistentWindowManagerState(
      windowSize: windowSize ?? this.windowSize,
      windowPosition: windowPosition ?? this.windowPosition,
      isMaximized: isMaximized ?? this.isMaximized,
      isFullScreen: isFullScreen ?? this.isFullScreen,
    );
  }

  /// Converts this state to the JSON map that is saved.
  ///
  /// The keys must not change, otherwise the state saved by the previous versions is lost.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'windowSize': windowSize == null
          ? null
          : <String, double>{
              'width': windowSize!.width,
              'height': windowSize!.height,
            },
      'windowPosition': windowPosition == null
          ? null
          : <String, double>{
              'x': windowPosition!.dx,
              'y': windowPosition!.dy,
            },
      'isMaximized': isMaximized,
      'isFullScreen': isFullScreen,
    };
  }

  /// Creates a state from a map made by [toJson].
  static PersistentWindowManagerState fromJson(Map<String, dynamic> json) {
    return PersistentWindowManagerState(
      windowSize: json['windowSize'] == null
          ? null
          : Size(
              json['windowSize']['width'] as double,
              json['windowSize']['height'] as double,
            ),
      windowPosition: json['windowPosition'] == null
          ? null
          : Offset(
              json['windowPosition']['x'] as double,
              json['windowPosition']['y'] as double,
            ),
      isMaximized: json['isMaximized'] as bool? ?? false,
      isFullScreen: json['isFullScreen'] as bool? ?? false,
    );
  }

  /// The fields that make two states different. If one is missing here, a change of that field alone is not saved.
  @override
  List<Object?> get props => [windowSize, windowPosition, isMaximized, isFullScreen];
}

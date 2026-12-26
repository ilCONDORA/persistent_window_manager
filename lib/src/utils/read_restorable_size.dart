import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

/// The size of [window] that can be given back to it at the next launch, before it is shown.
///
/// On Linux it does not include the title bar, because a window has none until it is shown: with the title bar in the
/// saved size, the window would grow at every launch.
Size readRestorableSize(Window window) {
  return (defaultTargetPlatform == .linux ? window.contentSize : window.size).toSize();
}

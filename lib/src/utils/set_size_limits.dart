import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

/// Sets the limits within which the user can resize [window]. A limit that is null is left as it is.
void setSizeLimits(Window window, {Size? minimumSize, Size? maximumSize}) {
  if (minimumSize != null) window.minimumSize = minimumSize.toNative();
  if (maximumSize != null) window.maximumSize = maximumSize.toNative();
}

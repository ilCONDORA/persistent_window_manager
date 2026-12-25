import 'package:flutter/widgets.dart';

/// The bounds of a window of [windowSize] placed at the center of [area], which is usually a monitor.
///
/// The size is reduced if it does not fit, otherwise the title bar would end up above the top of the screen.
Rect centerWindowInArea(Size windowSize, Rect area) {
  final Size fittingSize = BoxConstraints.loose(area.size).constrain(windowSize);
  return Alignment.center.inscribe(fittingSize, area);
}

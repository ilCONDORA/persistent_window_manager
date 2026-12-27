import 'package:window_manager/window_manager.dart';

/// Calls [action] the first time that [window] sends an event accepted by [isExpected], then stops listening.
void listenOnce(Window window, bool Function(WindowEvent event) isExpected, void Function() action) {
  late final ListenerId listenerId;
  listenerId = window.addListener((WindowEvent event) {
    if (!isExpected(event)) return;

    window.removeListener(listenerId);
    action();
  });
}

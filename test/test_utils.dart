import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:window_manager/window_manager.dart';

class MockStorage extends Mock implements Storage {}

/// Stands in for the native window, so that the tests never touch a real one.
class MockWindow extends Mock implements Window {
  // Declared by hand because Mock cannot implement it: in Window its getter is nullable and its setter is not.
  @override
  String? title;

  /// The listeners registered by the code under test, by their id.
  final Map<ListenerId, FutureOr<void> Function(WindowEvent event)> listeners = {};

  /// Simulates a native event: calls the listeners in the order in which they were registered.
  Future<void> sendEvent(WindowEvent event) async {
    for (final FutureOr<void> Function(WindowEvent event) listener in [...listeners.values]) {
      await listener(event);
    }
  }
}

/// An event to send to the code under test, which only uses it as a signal and then reads the window itself.
final WindowEvent windowMovedEvent = WindowMovedEvent(windowId: 1, newPosition: Offset.zero.toNative());

/// The event sent when the user closes the window, which stays open until the listener has completed.
final WindowEvent closeRequestedEvent = WindowCloseRequestedEvent(windowId: 1, request: EventRequest.borrowed(0));

/// Registers the values that mocktail needs to match any listener or size of a window. Call it once, in setUpAll.
void registerWindowFallbackValues() {
  registerFallbackValue((WindowEvent event) {});
  registerFallbackValue(Size.zero.toNative());
}

/// Makes [window] report a size of 800x600, a position of (100, 100) and the given state flags.
void stubWindow(MockWindow window, {bool isMinimized = false, bool isMaximized = false, bool isFullScreen = false}) {
  when(() => window.isMinimized).thenReturn(isMinimized);
  when(() => window.isMaximized).thenReturn(isMaximized);
  when(() => window.isFullScreen).thenReturn(isFullScreen);
  when(() => window.size).thenReturn(const Size(800, 600).toNative());
  when(() => window.position).thenReturn(const Offset(100, 100).toNative());
  when(() => window.bounds).thenReturn(const Rect.fromLTWH(100, 100, 800, 600).toNative());
  when(() => window.contentSize).thenReturn(const Size(790, 566).toNative());
  when(() => window.addListener(any())).thenAnswer((Invocation invocation) {
    final ListenerId listenerId = window.listeners.length + 1;
    window.listeners[listenerId] = invocation.positionalArguments.single as FutureOr<void> Function(WindowEvent);
    return listenerId;
  });
  when(() => window.removeListener(any())).thenAnswer((Invocation invocation) {
    return window.listeners.remove(invocation.positionalArguments.single) != null;
  });
}

/// Initializes mock storage with default behavior.
/// All read operations return null, all write/delete/clear operations complete successfully.
void initializeMockStorage(MockStorage storage) {
  when(() => storage.read(any())).thenReturn(null);
  when(() => storage.write(any(), any())).thenAnswer((_) async {});
  when(() => storage.delete(any())).thenAnswer((_) async {});
  when(() => storage.clear()).thenAnswer((_) async {});
  HydratedBloc.storage = storage;
}

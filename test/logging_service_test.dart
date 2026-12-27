import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:persistent_window_manager/src/utils/logging_service.dart';

void main() {
  /// The console belongs to the app: the package can write there only if it is asked to.
  test('LoggingService prints nothing until it is enabled', () {
    // Arrange
    final List<Level> printedLevels = [];
    Logger.addLogListener((LogEvent event) => printedLevels.add(event.level));
    void logOnce() {
      LoggingService.instance.logInfo('info');
      LoggingService.instance.logWarning('warning');
      LoggingService.instance.logError('error');
    }

    // Act
    logOnce();
    final bool isSilentAtFirst = printedLevels.isEmpty;
    LoggingService.instance.enable();
    logOnce();

    // Assert
    expect(isSilentAtFirst, isTrue);
    expect(printedLevels, [Level.info, Level.warning, Level.error]);
  });
}

import 'package:logger/logger.dart';

/// Prints in the console what the package reads, restores and saves.
///
/// It is silent until [enable] is called, and always outside of debug mode, where [Logger] prints nothing.
class LoggingService._() {
  static final LoggingService instance = LoggingService._();

  bool _enabled = false;

  final Logger _logger = Logger(
    printer: PrettyPrinter(
      methodCount: 0,
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
  );

  void enable() {
    _enabled = true;
  }

  void logInfo(String message) {
    if (_enabled) _logger.i(message);
  }

  void logWarning(String message) {
    if (_enabled) _logger.w(message);
  }

  void logError(String message, {Object? error, StackTrace? stackTrace}) {
    if (_enabled) _logger.e(message, error: error, stackTrace: stackTrace);
  }
}

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';

/// Shorthand for a successful [Result] in fakes and tests.
Result<T> ok<T>(T value) => Ok<T>(value);

/// Shorthand for a successful `Result<void>`.
Result<void> okVoid() => const Ok<void>(null);

/// Shorthand for a failed [Result] carrying [error].
Result<T> err<T>(AppError error) => Err<T>(error);

/// Records calls made to a fake service so tests can assert on them.
///
/// Fakes call [record] with the method name and its arguments; tests read [calls].
class CallRecorder {
  final List<RecordedCall> _calls = [];

  /// Every call in the order it was made.
  List<RecordedCall> get calls => List.unmodifiable(_calls);

  /// Number of calls made to [method].
  int countOf(String method) => _calls.where((c) => c.method == method).length;

  void record(String method, [List<Object?> args = const []]) {
    _calls.add(RecordedCall(method, args));
  }
}

/// One recorded invocation: method name and positional arguments.
class RecordedCall {
  const RecordedCall(this.method, this.args);

  final String method;
  final List<Object?> args;
}

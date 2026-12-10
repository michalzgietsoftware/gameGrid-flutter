import 'app_error.dart';

/// Outcome of a service call: either a value ([Ok]) or an [AppError] ([Err]).
///
/// Services return this instead of throwing; controllers switch on it and never see raw Supabase exceptions.
/// Pure Dart: no Flutter or Supabase imports.
sealed class Result<T> {
  const Result();

  /// Runs [ok] for a success and [err] for a failure.
  R when<R>({
    required R Function(T value) ok,
    required R Function(AppError error) err,
  }) => switch (this) {
    Ok<T>(:final value) => ok(value),
    Err<T>(:final error) => err(error),
  };

  /// Transforms the value of an [Ok]; an [Err] passes through unchanged.
  Result<U> map<U>(U Function(T value) transform) => switch (this) {
    Ok<T>(:final value) => Ok<U>(transform(value)),
    Err<T>(:final error) => Err<U>(error),
  };

  /// The value for an [Ok], otherwise null.
  T? get valueOrNull => switch (this) {
    Ok<T>(:final value) => value,
    Err<T>() => null,
  };
}

/// Successful result carrying [value].
final class Ok<T> extends Result<T> {
  const Ok(this.value);

  final T value;
}

/// Failed result carrying a typed [error].
final class Err<T> extends Result<T> {
  const Err(this.error);

  final AppError error;
}

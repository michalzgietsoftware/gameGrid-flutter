import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';

/// Matches a [Conflict] of [kind]. `Conflict` has no value equality, so tests compare the kind.
Matcher isConflict(ConflictKind kind) =>
    isA<Conflict>().having((e) => e.kind, 'kind', kind);

/// Matches an [Ok] whose value equals [value].
Matcher isOk<T>(T value) => isA<Ok<T>>().having((r) => r.value, 'value', value);

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/services/profile_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [ProfileService]. Keeps the stored locale in [preferredLocale]; set [error] to make the
/// next call fail with that [AppError]. Every call is recorded in [recorder].
class FakeProfileService implements ProfileService {
  final CallRecorder recorder = CallRecorder();

  /// The last locale stored, or null when none was written.
  String? preferredLocale;

  AppError? error;

  @override
  Future<Result<void>> setPreferredLocale(String languageCode) async {
    recorder.record('setPreferredLocale', [languageCode]);
    if (error != null) return Err(error!);
    preferredLocale = languageCode;
    return okVoid();
  }
}

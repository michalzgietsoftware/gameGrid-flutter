import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/invitation_acceptance.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/invitation_accept_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [InvitationAcceptService]. [result] is returned by every call; [tokens] records the
/// tokens it was given, so tests can check that the controller sends the link's token once.
class FakeInvitationAcceptService implements InvitationAcceptService {
  FakeInvitationAcceptService({this.result});

  final CallRecorder recorder = CallRecorder();

  /// What [accept] returns. Defaults to a success into league `league-1` as viewer.
  Result<InvitationAcceptance>? result;

  /// The tokens passed to [accept], in order.
  final List<String> tokens = <String>[];

  @override
  Future<Result<InvitationAcceptance>> accept(String token) async {
    recorder.record('accept', [token]);
    tokens.add(token);
    return result ??
        const Ok(
          InvitationAcceptance(leagueId: 'league-1', role: LeagueRole.viewer),
        );
  }
}

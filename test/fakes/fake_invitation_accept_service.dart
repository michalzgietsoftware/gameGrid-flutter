import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/invitation_acceptance.dart';
import 'package:game_grid/models/invitation_answer.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/my_league_invitation.dart';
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

  /// What [myInvitations] returns: the invitations of the signed-in user.
  List<MyLeagueInvitation> invitations = <MyLeagueInvitation>[];

  /// The error [myInvitations] returns instead, when set.
  AppError? readError;

  /// What [respond] returns. Null means an answer: accepted or declined, as asked, into the invitation's league.
  Result<InvitationAnswer>? answerResult;

  /// The ids and decisions passed to [respond], in order.
  final List<({String id, bool accept})> answers = [];

  @override
  Future<Result<List<MyLeagueInvitation>>> myInvitations() async {
    recorder.record('myInvitations', const []);
    final error = readError;
    if (error != null) return Err(error);
    return Ok(List.unmodifiable(invitations));
  }

  @override
  Future<Result<InvitationAnswer>> respond(
    String invitationId, {
    required bool accept,
  }) async {
    recorder.record('respond', [invitationId, accept]);
    answers.add((id: invitationId, accept: accept));
    return answerResult ??
        Ok(
          InvitationAnswer(
            accepted: accept,
            leagueId: 'league-1',
            role: LeagueRole.viewer,
          ),
        );
  }
}

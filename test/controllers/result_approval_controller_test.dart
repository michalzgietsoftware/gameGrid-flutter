import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/league_revision.dart';
import 'package:game_grid/controllers/result_approval_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/result_proposal.dart';
import 'package:game_grid/models/set_scores.dart';

import '../fakes/fake_match_service.dart';

ResultProposal _proposal({String? name = 'Ann'}) => ResultProposal(
  homeScore: 3,
  awayScore: 1,
  setScores: const SetScores(
    sets: [
      SetScore(home: 25, away: 20),
      SetScore(home: 25, away: 22),
      SetScore(home: 20, away: 25),
      SetScore(home: 25, away: 18),
    ],
  ),
  submittedAt: DateTime.utc(2026, 12, 20, 18),
  refereeName: name,
);

void main() {
  late FakeMatchService matches;
  late LeagueRevision revision;
  late ResultApprovalController controller;

  setUp(() {
    matches = FakeMatchService();
    revision = LeagueRevision();
    controller = ResultApprovalController('m-1', matches, revision);
  });

  tearDown(() {
    controller.dispose();
    revision.dispose();
  });

  test('load reads the pending proposal of the match', () async {
    matches.proposalResult = Ok(_proposal());
    await controller.load();
    expect(controller.state, ViewState.ready);
    expect(controller.proposal?.refereeName, 'Ann');
    expect(matches.recorder.countOf('proposalFor'), 1);
  });

  test('load with nothing pending leaves the proposal null', () async {
    await controller.load();
    expect(controller.state, ViewState.ready);
    expect(controller.proposal, isNull);
  });

  test('load error is kept and the retry reads again', () async {
    matches.proposalResult = const Err(Forbidden());
    await controller.load();
    expect(controller.state, ViewState.error);
    expect(controller.error, isA<Forbidden>());

    matches.proposalResult = Ok(_proposal());
    await controller.load();
    expect(controller.state, ViewState.ready);
    expect(controller.proposal, isNotNull);
  });

  test('approve counts the result: bumps the revision once and clears the proposal', () async {
    matches.proposalResult = Ok(_proposal());
    await controller.load();
    var bumps = 0;
    revision.addListener(() => bumps++);

    final result = await controller.approve();

    expect(result, isA<Ok<void>>());
    expect(bumps, 1);
    expect(controller.proposal, isNull);
    expect(matches.recorder.countOf('approveProposal'), 1);
  });

  test('a refused approve keeps the proposal and the error, no bump', () async {
    matches.proposalResult = Ok(_proposal());
    await controller.load();
    matches.approveResult = const Err(Conflict(ConflictKind.resultNotPending));
    var bumps = 0;
    revision.addListener(() => bumps++);

    final result = await controller.approve();

    expect(result, isA<Err<void>>());
    expect(bumps, 0);
    expect(controller.proposal, isNotNull);
    expect(controller.actionError, isA<Conflict>());
  });

  test(
    'reject passes the trimmed reason; blank means none; no revision bump',
    () async {
      matches.proposalResult = Ok(_proposal());
      await controller.load();
      var bumps = 0;
      revision.addListener(() => bumps++);

      await controller.reject(reason: '  wrong set  ');
      expect(matches.recorder.calls.last.args, ['m-1', 'wrong set']);
      expect(controller.proposal, isNull);

      await controller.reject(reason: '   ');
      expect(matches.recorder.calls.last.args, ['m-1', null]);
      expect(bumps, 0);
    },
  );

  test('a second decision while one is in flight makes no call', () async {
    matches.proposalResult = Ok(_proposal());
    await controller.load();
    final gate = Completer<void>();
    final slow = _GatedMatchService(matches, gate);
    final gated = ResultApprovalController('m-1', slow, revision);
    addTearDown(gated.dispose);
    await gated.load();

    final first = gated.approve();
    final second = await gated.reject();

    expect(
      second,
      const Err<void>(Conflict(ConflictKind.businessRuleViolation)),
    );
    expect(gated.isActing, isTrue);
    gate.complete();
    expect(await first, isA<Ok<void>>());
    expect(matches.recorder.countOf('rejectProposal'), 0);
  });
}

/// Holds approveProposal until [gate] completes, so the test can observe the in-flight state.
class _GatedMatchService extends FakeMatchService {
  _GatedMatchService(this._inner, this._gate);

  final FakeMatchService _inner;
  final Completer<void> _gate;

  @override
  Future<Result<ResultProposal?>> proposalFor(String matchId) =>
      _inner.proposalFor(matchId);

  @override
  Future<Result<void>> approveProposal(String matchId) async {
    await _gate.future;
    return _inner.approveProposal(matchId);
  }

  @override
  Future<Result<void>> rejectProposal(String matchId, {String? reason}) =>
      _inner.rejectProposal(matchId, reason: reason);
}

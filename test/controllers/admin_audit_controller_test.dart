import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/admin_audit_controller.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/admin_audit_entry.dart';

import '../fakes/fake_admin_service.dart';

AdminAuditEntry _entry(int n) => AdminAuditEntry(
  id: 'a$n',
  createdAt: DateTime.utc(2026, 12, 29, 12).subtract(Duration(minutes: n)),
  actorEmail: 'admin@example.com',
  action: 'role_granted',
  targetEmail: 'user$n@example.com',
  details: const {'role': 'referee'},
);

void main() {
  late FakeAdminService service;
  late AdminAuditController controller;

  setUp(() {
    // newest first, as the server answers
    service = FakeAdminService(
      entries: [for (var n = 1; n <= 5; n++) _entry(n)],
    );
    controller = AdminAuditController(service, pageSize: 3);
  });

  tearDown(() => controller.dispose());

  test('load reads the first page, newest first', () async {
    await controller.load();

    expect(controller.state, ViewState.ready);
    expect(controller.entries.map((e) => e.id), ['a1', 'a2', 'a3']);
    expect(controller.hasMore, isTrue);
    expect(service.recorder.calls.single.args, [3, 0]);
  });

  test('loadMore appends the next page and ends on a short page', () async {
    await controller.load();

    await controller.loadMore();

    expect(controller.entries.map((e) => e.id), ['a1', 'a2', 'a3', 'a4', 'a5']);
    expect(controller.hasMore, isFalse);
    expect(service.recorder.calls.last.args, [3, 3]);
  });

  test('an empty log is ready without more', () async {
    service.entries = [];

    await controller.load();

    expect(controller.state, ViewState.ready);
    expect(controller.entries, isEmpty);
    expect(controller.hasMore, isFalse);
  });

  test('a failed load is an error state, retried by load', () async {
    service.auditError = const Forbidden();

    await controller.load();

    expect(controller.state, ViewState.error);
    expect(controller.error, isA<Forbidden>());

    service.auditError = null;
    await controller.load();
    expect(controller.state, ViewState.ready);
  });

  test('a failed loadMore keeps the entries and reports the error', () async {
    await controller.load();
    service.auditError = const Network();

    await controller.loadMore();

    expect(controller.entries, hasLength(3));
    expect(controller.loadMoreError, isA<Network>());
    expect(controller.state, ViewState.ready);
  });
}

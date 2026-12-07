import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Structural checks for the S82 demo data: `supabase/demo_data.sql` (fixed ids, idempotency
/// markers, no hosted URLs or keys, not wired into `config.toml`) and `scripts/demo_data.sh`
/// (executable; run against stubbed `docker` / `supabase` on a throwaway PATH, so no real stack
/// is touched). The stubs record what the script passes to `docker exec` and never print secrets.
void main() {
  final sqlFile = File('supabase/demo_data.sql');
  final script = File('scripts/demo_data.sh').absolute.path;

  group('supabase/demo_data.sql', () {
    test('exists and uses fixed ids outside the seed ranges', () {
      expect(sqlFile.existsSync(), isTrue);
      final sql = sqlFile.readAsStringSync();
      expect(sql, contains('d0000000-0000-0000-0000-'));
      expect(sql, contains('e0000000-0000-0000-0000-'));
      expect(sql, contains('f0000000-0000-0000-0000-'));
      expect(sql, contains('5eed0000-0000-0000-0000-000000000201'));
      expect(sql, contains('5eed0000-0000-0000-0000-000000000202'));
      expect(sql, isNot(contains('a0000000-0000-0000-0000-000000000')));
      expect(sql, isNot(contains('b0000000-0000-0000-0000-000000000')));
      expect(sql, isNot(contains('c0000000-0000-0000-0000-000000000')));
    });

    test(
      'is idempotent: deletes the demo leagues by id and uses on conflict',
      () {
        final sql = sqlFile.readAsStringSync();
        expect(sql, contains('delete from leagues'));
        expect(sql, contains('on conflict'));
        expect(sql, contains('begin;'));
        expect(sql, contains('commit;'));
      },
    );

    test('ends with a verification block that raises on mismatch', () {
      final sql = sqlFile.readAsStringSync();
      expect(sql, contains('do \$\$'));
      expect(sql, contains('raise exception'));
    });

    test('contains no hosted URL, JWT or service-role reference', () {
      final sql = sqlFile.readAsStringSync();
      expect(sql, isNot(contains('http://')));
      expect(sql, isNot(contains('https://')));
      expect(sql, isNot(contains('supabase.co')));
      expect(sql, isNot(contains('eyJ')));
      expect(sql, isNot(contains('service_role')));
      expect(sql, isNot(contains('sb_secret_')));
    });

    test(
      'is not referenced by supabase/config.toml (never part of db reset)',
      () {
        final config = File('supabase/config.toml').readAsStringSync();
        expect(config, isNot(contains('demo_data')));
      },
    );

    test('is not in the migrations or the pgTAP suite', () {
      final migrations = Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .map((f) => f.readAsStringSync());
      for (final sql in migrations) {
        expect(sql, isNot(contains('demo_data')));
      }
      final tests = Directory('supabase/tests')
          .listSync()
          .whereType<File>()
          .map((f) => f.readAsStringSync());
      for (final sql in tests) {
        expect(sql, isNot(contains('demo_data')));
      }
    });
  });

  group('scripts/demo_data.sh', () {
    test('is an executable file', () {
      final stat = FileStat.statSync(script);
      expect(stat.type, FileSystemEntityType.file);
      expect(stat.modeString(), contains('x'));
    }, skip: _onPosix ? null : 'POSIX permissions only');

    late Directory tmp;
    late Directory tools;
    late Directory stubs;
    late String logFile;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('demo_data_test_');
      tools = Directory('${tmp.path}/tools')..createSync();
      stubs = Directory('${tmp.path}/stubs')..createSync();
      logFile = '${tmp.path}/docker.log';
      _linkTools(tools);
    });

    tearDown(() {
      tmp.deleteSync(recursive: true);
    });

    test('fails with a clear message when docker is missing', () async {
      _writeStub(stubs, 'supabase', 'exit 0');
      final result = await _run(script, path: [tools, stubs], logFile: logFile);

      expect(result.exitCode, 1);
      expect(result.stderr, contains('docker not found'));
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test(
      'fails with a clear message when the supabase CLI is missing',
      () async {
        _writeDockerStub(stubs);
        final result = await _run(
          script,
          path: [tools, stubs],
          logFile: logFile,
        );

        expect(result.exitCode, 1);
        expect(result.stderr, contains('supabase CLI not found'));
      },
      skip: _onPosix ? null : 'POSIX stubs only',
    );

    test('fails with a clear message when the stack is down', () async {
      _writeStub(stubs, 'supabase', 'exit 0');
      _writeDockerStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {},
      );

      expect(result.exitCode, 1);
      expect(result.stderr, contains('not running'));
      expect(result.stderr, contains('mise run db-start'));
      expect(_readLog(logFile), isEmpty, reason: 'docker exec must not run');
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test(
      'pipes the SQL into psql in the DB container when the stack is up',
      () async {
        _writeStub(stubs, 'supabase', 'exit 0');
        _writeDockerStub(stubs);
        final result = await _run(
          script,
          path: [tools, stubs],
          logFile: logFile,
          env: {'STUB_STACK_UP': '1'},
        );

        expect(result.exitCode, 0, reason: result.stderr.toString());
        final log = _readLog(logFile);
        expect(
          log,
          contains(
            'exec -i supabase_db_gamegrid psql -U postgres -d postgres '
            '-v ON_ERROR_STOP=1',
          ),
        );
        final stdin = File('$logFile.stdin').readAsStringSync();
        expect(stdin, sqlFile.readAsStringSync());
      },
      skip: _onPosix ? null : 'POSIX stubs only',
    );

    test('prints the accounts and never a key or token', () async {
      _writeStub(stubs, 'supabase', 'exit 0');
      _writeDockerStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {'STUB_STACK_UP': '1'},
      );

      final output = '${result.stdout}${result.stderr}';
      expect(output, contains('demo-owner@example.com'));
      expect(output, contains('demo-empty@example.com'));
      expect(output, contains('dev-owner@example.com'));
      expect(
        output,
        contains('Run the app against the local stack:  mise run run-local\n'),
      );
      expect(output, isNot(contains('eyJ')));
      expect(output, isNot(contains('ANON')));
      expect(output, isNot(contains('SERVICE')));
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test('exits 1 with a message when psql fails', () async {
      _writeStub(stubs, 'supabase', 'exit 0');
      _writeDockerStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {'STUB_STACK_UP': '1', 'STUB_EXEC_FAIL': '1'},
      );

      expect(result.exitCode, 1);
      expect(result.stderr, contains('applying the demo data failed'));
    }, skip: _onPosix ? null : 'POSIX stubs only');
  });
}

final _onPosix = !Platform.isWindows;

/// Tools the script needs, symlinked from the system so that docker and supabase stay absent
/// unless a test stubs them.
void _linkTools(Directory dir) {
  for (final name in const [
    'bash',
    'env',
    'sed',
    'grep',
    'head',
    'dirname',
    'cat',
    'git',
  ]) {
    final which = Process.runSync('which', [name]);
    if (which.exitCode != 0) continue;
    final path = (which.stdout as String).trim();
    if (path.isNotEmpty) Link('${dir.path}/$name').createSync(path);
  }
}

void _writeStub(Directory dir, String name, String body) {
  final file = File('${dir.path}/$name')
    ..writeAsStringSync('#!/usr/bin/env bash\n$body\n');
  Process.runSync('chmod', ['+x', file.path]);
}

/// docker stub: `ps` lists the DB container only when STUB_STACK_UP=1; `exec` records its
/// arguments and stdin (the SQL) and fails with STUB_EXEC_FAIL=1.
void _writeDockerStub(Directory dir) {
  _writeStub(dir, 'docker', r'''
case "$1" in
  ps)
    [ "${STUB_STACK_UP:-0}" = 1 ] && echo supabase_db_gamegrid
    exit 0 ;;
  exec)
    printf '%s\n' "$*" >> "$STUB_LOG"
    cat > "$STUB_LOG.stdin"
    [ "${STUB_EXEC_FAIL:-0}" = 1 ] && exit 3
    exit 0 ;;
  *) exit 0 ;;
esac''');
}

String _readLog(String logFile) {
  final file = File(logFile);
  return file.existsSync() ? file.readAsStringSync() : '';
}

/// Runs the script with PATH = the given directories only and a hermetic environment.
Future<ProcessResult> _run(
  String script, {
  required List<Directory> path,
  required String logFile,
  Map<String, String> env = const {},
}) {
  return Process.run(
    script,
    [],
    workingDirectory: File(script).parent.parent.path,
    environment: {
      'PATH': path.map((d) => d.path).join(':'),
      'HOME': path.first.parent.path,
      'STUB_LOG': logFile,
      ...env,
    },
    includeParentEnvironment: false,
  );
}

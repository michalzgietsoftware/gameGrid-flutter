import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks for `scripts/run_referee_local.sh` (S85): executable, valid bash, and its argument and failure
/// handling. `supabase` and `flutter` are stubs on a throwaway PATH, so no stack is started, no Docker is
/// used and the referee app is never run. The `flutter` stub records its arguments and a copy of the
/// `--dart-define-from-file` JSON, which the script must delete again on exit. No real key is used.
void main() {
  final script = File('scripts/run_referee_local.sh').absolute.path;

  test('is an executable file that bash parses', () async {
    if (!_onPosix) return;
    final stat = FileStat.statSync(script);
    expect(stat.type, FileSystemEntityType.file);
    expect(stat.modeString(), contains('x'));
    final check = await Process.run('bash', ['-n', script]);
    expect(check.exitCode, 0, reason: '${check.stderr}');
  }, skip: _onPosix ? null : 'POSIX permissions only');

  group('scripts/run_referee_local.sh with stubs', () {
    late Directory tmp;
    late Directory tools;
    late Directory stubs;
    late Directory referee;
    late String logFile;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('run_referee_test_');
      tools = Directory('${tmp.path}/tools')..createSync();
      stubs = Directory('${tmp.path}/stubs')..createSync();
      referee = Directory('${tmp.path}/refereeApp')..createSync();
      File('${referee.path}/pubspec.yaml').writeAsStringSync('name: referee\n');
      logFile = '${tmp.path}/calls.log';
      _linkTools(tools);
    });

    tearDown(() {
      tmp.deleteSync(recursive: true);
    });

    test(
      'fails with a clear message when the referee app is missing',
      () async {
        _writeSupabaseStub(stubs);
        final result = await _run(
          script,
          path: [tools, stubs],
          logFile: logFile,
          env: {'REFEREE_APP_DIR': '${tmp.path}/nowhere'},
        );

        expect(result.exitCode, 1);
        expect(result.stderr, contains('referee app not found'));
        expect(result.stderr, contains('REFEREE_APP_DIR'));
        expect(
          _readLog(logFile),
          isEmpty,
          reason: 'no supabase or flutter call',
        );
      },
      skip: _onPosix ? null : 'POSIX stubs only',
    );

    test('fails when the referee directory has no pubspec.yaml', () async {
      _writeSupabaseStub(stubs);
      final empty = Directory('${tmp.path}/empty')..createSync();
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {'REFEREE_APP_DIR': empty.path},
      );

      expect(result.exitCode, 1);
      expect(result.stderr, contains('referee app not found'));
      expect(_readLog(logFile), isEmpty);
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test(
      'fails with a clear message when the supabase CLI is missing',
      () async {
        final result = await _run(
          script,
          path: [tools],
          logFile: logFile,
          env: {'REFEREE_APP_DIR': referee.path},
        );

        expect(result.exitCode, 1);
        expect(result.stderr, contains('supabase CLI not found'));
        expect(result.stderr, contains('mise run db-start'));
      },
      skip: _onPosix ? null : 'POSIX stubs only',
    );

    test('starts the local stack when it is down, then runs flutter', () async {
      _writeSupabaseStub(stubs);
      _writeFlutterStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {'REFEREE_APP_DIR': referee.path},
      );

      expect(result.exitCode, 0, reason: '${result.stderr}');
      final calls = _readLog(logFile).split('\n');
      expect(calls, contains('supabase start'));
      expect(result.stderr, contains('starting it (supabase start)'));
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test('passes the local URL, anon key, SITE_URL and ENV_NAME to flutter run, then removes the file', () async {
      _writeSupabaseStub(stubs);
      _writeFlutterStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {'REFEREE_APP_DIR': referee.path, 'STUB_STACK_UP': '1'},
        args: ['-d', 'emulator-5554'],
      );

      expect(result.exitCode, 0, reason: '${result.stderr}');
      final log = _readLog(logFile);
      expect(
        log,
        isNot(contains('supabase start')),
        reason: 'a running stack is reused',
      );
      expect(log, contains('run --dart-define-from-file='));
      expect(log, contains('-d emulator-5554'));
      expect(
        log.split('\n').firstWhere((l) => l.startsWith('cwd=')),
        'cwd=${referee.resolveSymbolicLinksSync()}',
        reason: 'flutter runs inside the referee repository',
      );

      final defineFile = log
          .split('\n')
          .firstWhere((l) => l.startsWith('defines='))
          .substring('defines='.length);
      final defines = File('$logFile.defines').readAsStringSync();
      expect(defines, contains('"SUPABASE_URL": "http://127.0.0.1:54321"'));
      expect(defines, contains('"SUPABASE_ANON_KEY": "test-anon-key"'));
      expect(defines, contains('"SITE_URL": "http://127.0.0.1:3000"'));
      expect(defines, contains('"ENV_NAME": "local"'));
      expect(defines, isNot(contains('service')));
      expect(
        File(defineFile).existsSync(),
        isFalse,
        reason: 'the temp define file is removed on exit',
      );
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test('uses LOCAL_WEB_PORT for SITE_URL', () async {
      _writeSupabaseStub(stubs);
      _writeFlutterStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {
          'REFEREE_APP_DIR': referee.path,
          'STUB_STACK_UP': '1',
          'LOCAL_WEB_PORT': '3001',
        },
      );

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
        File('$logFile.defines').readAsStringSync(),
        contains('"SITE_URL": "http://127.0.0.1:3001"'),
      );
    }, skip: _onPosix ? null : 'POSIX stubs only');

    test('exits with the exit code of flutter run and prints no key', () async {
      _writeSupabaseStub(stubs);
      _writeFlutterStub(stubs);
      final result = await _run(
        script,
        path: [tools, stubs],
        logFile: logFile,
        env: {
          'REFEREE_APP_DIR': referee.path,
          'STUB_STACK_UP': '1',
          'STUB_FLUTTER_EXIT': '7',
        },
      );

      expect(result.exitCode, 7);
      final output = '${result.stdout}${result.stderr}';
      expect(output, isNot(contains('test-anon-key')));
    }, skip: _onPosix ? null : 'POSIX stubs only');
  });
}

final _onPosix = !Platform.isWindows;

/// Tools the script and the stubs need, symlinked from the system so that docker, adb and the real
/// supabase or flutter stay absent unless a test stubs them.
void _linkTools(Directory dir) {
  for (final name in const [
    'bash',
    'env',
    'sed',
    'grep',
    'head',
    'tail',
    'dirname',
    'cat',
    'cp',
    'chmod',
    'touch',
    'rm',
    'mktemp',
    'tr',
    'cut',
    'awk',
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

/// supabase stub: `status -o env` prints fake local values when the stack is up (STUB_STACK_UP=1 or after
/// `start`, which creates a marker file); `start` records itself. The anon key is a fake test value.
void _writeSupabaseStub(Directory dir) {
  _writeStub(dir, 'supabase', r'''
case "$1" in
  status)
    if [ "${STUB_STACK_UP:-0}" = 1 ] || [ -f "$STUB_LOG.started" ]; then
      printf 'API_URL="http://127.0.0.1:54321"\n'
      printf 'ANON_KEY="test-anon-key"\n'
      printf 'SERVICE_ROLE_KEY="must-never-be-read"\n'
      exit 0
    fi
    exit 1 ;;
  start)
    echo "supabase start" >> "$STUB_LOG"
    touch "$STUB_LOG.started"
    exit 0 ;;
  *) exit 0 ;;
esac''');
}

/// flutter stub: records the working directory and the arguments, copies the define file to
/// `<log>.defines` and exits with STUB_FLUTTER_EXIT (default 0). The referee app is never run.
void _writeFlutterStub(Directory dir) {
  _writeStub(dir, 'flutter', r'''
echo "cwd=$(pwd -P)" >> "$STUB_LOG"
echo "run $*" >> "$STUB_LOG"
for arg in "$@"; do
  case "$arg" in
    --dart-define-from-file=*)
      file=${arg#--dart-define-from-file=}
      cp "$file" "$STUB_LOG.defines"
      echo "defines=$file" >> "$STUB_LOG" ;;
  esac
done
exit "${STUB_FLUTTER_EXIT:-0}"''');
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
  List<String> args = const [],
}) {
  final tmp = path.first.parent.path;
  return Process.run(
    script,
    args,
    workingDirectory: File(script).parent.parent.path,
    environment: {
      'PATH': path.map((d) => d.path).join(':'),
      'HOME': tmp,
      'TMPDIR': tmp,
      'STUB_LOG': logFile,
      ...env,
    },
    includeParentEnvironment: false,
  );
}

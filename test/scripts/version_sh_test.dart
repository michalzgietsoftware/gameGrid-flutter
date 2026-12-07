import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs `scripts/version.sh` (executable, from the package root) inside a throwaway git repo.
/// Skipped when git is not installed. Git runs with a hermetic environment: repository
/// variables from the parent process (GIT_DIR and friends) and the user's global or system
/// config are ignored, and hooks are disabled.
void main() {
  final script = File('scripts/version.sh').absolute.path;
  final gitAvailable = _gitAvailable();

  late Directory repo;

  setUp(() {
    repo = Directory.systemTemp.createTempSync('version_sh_test_');
  });

  tearDown(() {
    repo.deleteSync(recursive: true);
  });

  group('scripts/version.sh', () {
    test('is an executable file', () {
      final stat = FileStat.statSync(script);
      expect(stat.type, FileSystemEntityType.file);
      expect(stat.modeString(), contains('x'));
    }, skip: gitAvailable ? null : 'git not installed');

    test('prints unknown in a repository without commits', () async {
      await _git(repo, ['init', '-q']);

      expect(await _version(repo, script), 'unknown');
    }, skip: gitAvailable ? null : 'git not installed');

    test('exact tag, then ahead of it, then dirty', () async {
      await _git(repo, ['init', '-q']);
      await _commit(repo, 'a.txt', 'one');
      await _git(repo, ['tag', '-a', 'v0.1.2', '-m', 'release']);

      expect(await _version(repo, script), 'v0.1.2');

      await _commit(repo, 'a.txt', 'two');
      final ahead = await _version(repo, script);
      expect(ahead, matches(RegExp(r'^v0\.1\.2-1-g[0-9a-f]+$')));

      File('${repo.path}/a.txt').writeAsStringSync('three');
      expect(await _version(repo, script), '$ahead-dirty');
    }, skip: gitAvailable ? null : 'git not installed');

    test('bare sha when no tag is reachable', () async {
      await _git(repo, ['init', '-q']);
      await _commit(repo, 'a.txt', 'one');

      expect(await _version(repo, script), matches(RegExp(r'^[0-9a-f]{7,}$')));
    }, skip: gitAvailable ? null : 'git not installed');
  });
}

bool _gitAvailable() {
  try {
    return Process.runSync('git', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// Git variables that point git at another repository or index; removed from the child env.
const _repoVars = [
  'GIT_DIR',
  'GIT_WORK_TREE',
  'GIT_INDEX_FILE',
  'GIT_PREFIX',
  'GIT_COMMON_DIR',
];

/// The parent environment minus repository-pointing git variables, with the global and system
/// git config switched off.
Map<String, String> _hermeticEnv() {
  final env = Map<String, String>.from(Platform.environment);
  for (final name in _repoVars) {
    env.remove(name);
  }
  env['GIT_CONFIG_GLOBAL'] = '/dev/null';
  env['GIT_CONFIG_NOSYSTEM'] = '1';
  return env;
}

Future<void> _git(Directory dir, List<String> args) async {
  final result = await Process.run(
    'git',
    [
      '-c',
      'core.hooksPath=/dev/null',
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.com',
      '-c',
      'tag.gpgSign=false',
      '-c',
      'commit.gpgSign=false',
      ...args,
    ],
    workingDirectory: dir.path,
    environment: _hermeticEnv(),
    includeParentEnvironment: false,
  );
  if (result.exitCode != 0) {
    fail('git ${args.join(' ')} failed: ${result.stderr}');
  }
}

Future<void> _commit(Directory dir, String file, String content) async {
  File('${dir.path}/$file').writeAsStringSync(content);
  await _git(dir, ['add', file]);
  await _git(dir, ['commit', '-q', '-m', 'change $content']);
}

Future<String> _version(Directory dir, String script) async {
  final result = await Process.run(
    script,
    [],
    workingDirectory: dir.path,
    environment: _hermeticEnv(),
    includeParentEnvironment: false,
  );
  expect(result.exitCode, 0, reason: result.stderr.toString());
  return (result.stdout as String).trim();
}

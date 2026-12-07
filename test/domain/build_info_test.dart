import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';

BuildInfo _info(String version, {String env = 'local'}) =>
    BuildInfo(version: version, envName: env);

void main() {
  test('exactly on a tag', () {
    final i = _info('v0.1.2');
    expect(i.tag, 'v0.1.2');
    expect(i.commitsAhead, 0);
    expect(i.shortSha, isNull);
    expect(i.dirty, isFalse);
    expect(i.label, 'v0.1.2 · local');
  });

  test('ahead of a tag keeps tag, count and short sha', () {
    final i = _info('v0.1.1-3-gabc1234');
    expect(i.tag, 'v0.1.1');
    expect(i.commitsAhead, 3);
    expect(i.shortSha, 'abc1234');
    expect(i.dirty, isFalse);
  });

  test(
    'a pre-release tag with a hyphen is split at the last describe suffix',
    () {
      final i = _info('v0.1.1-dev.3-5-gdeadbee');
      expect(i.tag, 'v0.1.1-dev.3');
      expect(i.commitsAhead, 5);
      expect(i.shortSha, 'deadbee');
    },
  );

  test('dirty after a tag', () {
    final i = _info('v0.1.2-dirty');
    expect(i.tag, 'v0.1.2');
    expect(i.dirty, isTrue);
    expect(i.commitsAhead, 0);
  });

  test('dirty ahead of a tag', () {
    final i = _info('v0.1.1-3-gabc1234-dirty');
    expect(i.tag, 'v0.1.1');
    expect(i.commitsAhead, 3);
    expect(i.shortSha, 'abc1234');
    expect(i.dirty, isTrue);
  });

  test('bare short sha when no tag is reachable', () {
    final i = _info('abc1234');
    expect(i.tag, isNull);
    expect(i.shortSha, 'abc1234');
    expect(i.commitsAhead, 0);
  });

  test('dirty bare sha', () {
    final i = _info('abc1234-dirty');
    expect(i.tag, isNull);
    expect(i.shortSha, 'abc1234');
    expect(i.dirty, isTrue);
  });

  test('unknown has no tag and no sha', () {
    final i = _info('unknown');
    expect(i.tag, isNull);
    expect(i.shortSha, isNull);
    expect(i.displayVersion, 'unknown');
    expect(i.label, 'unknown · local');
  });

  test('empty version and env are shown as unknown', () {
    final i = _info('  ', env: '');
    expect(i.displayVersion, 'unknown');
    expect(i.displayEnv, 'unknown');
    expect(i.tag, isNull);
    expect(i.label, 'unknown · unknown');
  });
}

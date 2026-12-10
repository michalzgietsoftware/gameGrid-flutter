/// What is being checked: the version string from `scripts/version.sh` (`git describe`) and the
/// environment name. Pure Dart: parsing only, no I/O.
///
/// Accepted version forms:
///   `v0.1.2`                 exactly on a tag
///   `v0.1.1-3-gabc1234`      three commits ahead of tag `v0.1.1`
///   `abc1234`                no tag reachable: bare short sha
///   any form plus `-dirty`   uncommitted changes
///   `unknown`, empty         git unavailable
class BuildInfo {
  const BuildInfo({required this.version, required this.envName});

  /// Raw `APP_VERSION` define as given (`describe` output, or `unknown`).
  final String version;

  /// Raw `ENV_NAME` define.
  final String envName;

  static final _ahead = RegExp(r'^(.+)-(\d+)-g([0-9a-f]+)$');
  static final _sha = RegExp(r'^[0-9a-f]{4,}$');
  static const _unknown = 'unknown';
  static const _dirtySuffix = '-dirty';

  /// [version] trimmed, `unknown` when empty.
  String get displayVersion {
    final v = version.trim();
    return v.isEmpty ? _unknown : v;
  }

  /// [envName] trimmed, `unknown` when empty.
  String get displayEnv {
    final e = envName.trim();
    return e.isEmpty ? _unknown : e;
  }

  /// True when the describe output ends with `-dirty` (uncommitted changes).
  bool get dirty => displayVersion.endsWith(_dirtySuffix);

  /// [displayVersion] without the `-dirty` suffix.
  String get _base {
    final v = displayVersion;
    return dirty ? v.substring(0, v.length - _dirtySuffix.length) : v;
  }

  /// The tag name, or null when no tag is reachable.
  String? get tag {
    final base = _base;
    final ahead = _ahead.firstMatch(base);
    if (ahead != null) return ahead.group(1);
    if (base == _unknown || _sha.hasMatch(base)) return null;
    return base;
  }

  /// Commits since [tag]; 0 when exactly on the tag or when no tag is reachable.
  int get commitsAhead {
    final ahead = _ahead.firstMatch(_base);
    return ahead == null ? 0 : int.parse(ahead.group(2)!);
  }

  /// Short commit id, or null when the version has none (tag only or `unknown`).
  String? get shortSha {
    final base = _base;
    final ahead = _ahead.firstMatch(base);
    if (ahead != null) return ahead.group(3);
    return _sha.hasMatch(base) ? base : null;
  }

  /// One line for the footer: `<version> · <env>`.
  String get label => '$displayVersion · $displayEnv';
}

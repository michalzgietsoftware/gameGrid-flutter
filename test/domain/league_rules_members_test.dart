import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/models/league_member.dart';

void main() {
  final rules = LeagueRules(const FeatureFlags.allOn());

  test('the Members tab is for the owner and admin only (S123)', () {
    expect(rules.canViewMembersAsRole(LeagueRole.owner), isTrue);
    expect(rules.canViewMembersAsRole(LeagueRole.admin), isTrue);
    expect(rules.canViewMembersAsRole(LeagueRole.viewer), isFalse);
    expect(rules.canViewMembersAsRole(null), isFalse);
  });

  test('linking and unlinking teams is owner and admin (S98)', () {
    expect(rules.canManageTeamLinksAsRole(LeagueRole.owner), isTrue);
    expect(rules.canManageTeamLinksAsRole(LeagueRole.admin), isTrue);
    expect(rules.canManageTeamLinksAsRole(LeagueRole.viewer), isFalse);
    expect(rules.canManageTeamLinksAsRole(null), isFalse);
  });

  test('adding, re-roling and removing members is owner only (S123)', () {
    expect(rules.canManageMembersAsRole(LeagueRole.owner), isTrue);
    expect(rules.canManageMembersAsRole(LeagueRole.admin), isFalse);
    expect(rules.canManageMembersAsRole(LeagueRole.viewer), isFalse);
    expect(rules.canManageMembersAsRole(null), isFalse);
  });
}

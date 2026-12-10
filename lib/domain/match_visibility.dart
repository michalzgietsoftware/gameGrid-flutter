import '../models/match_detail.dart';

/// Who may see a match page (S42, legacy DB-RLS visibility matrix). A public league is visible to
/// everyone, a private one only to its owner. [viewerId] is null for a signed-out visitor.
bool canView(LeagueInfo league, String? viewerId) =>
    league.isPublic || isOwner(league, viewerId);

/// True when [viewerId] is the owner of [league]. Never true for a signed-out visitor.
bool isOwner(LeagueInfo league, String? viewerId) =>
    viewerId != null && viewerId == league.ownerId;

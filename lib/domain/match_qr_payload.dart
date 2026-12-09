import 'dart:convert';

import '../models/match_detail.dart';
import 'match_public_url.dart';

/// Path of the referee link, `<siteUrl>/referee/<matchId>` (S86). The web fallback page and the
/// Android/iOS app link association both serve this path (`web/referee/`, phase A3).
const String refereeLinkPath = '/referee/';

/// Only base64url characters: the claim token (S86) is 16 random bytes encoded as base64url.
final RegExp _base64UrlToken = RegExp(r'^[A-Za-z0-9_-]+$');

/// The version-1 QR payload (S44, legacy `MatchQRData`): compact JSON, keys in the legacy order.
///
/// Since S86 it is no longer shown on the match page (the referee code is [matchQrPayloadV2]). It stays
/// as a contract: its golden test must keep passing. Do not change keys, order or nesting.
String matchQrPayloadV1(MatchDetail detail) {
  final match = detail.match;
  return jsonEncode(<String, Object>{
    'league_uuid': detail.league.id,
    'match_uuid': match.id,
    'teams': <String, String>{
      'home_team_id': match.homeTeam.id,
      'away_team_id': match.awayTeam.id,
    },
  });
}

/// The referee QR payload, version 2 (S86): an absolute URL that opens VolleyRef through a universal link.
///
/// Format: `<siteUrl>/referee/<matchId>#t=<token>&v=2`. The token sits in the fragment, so web servers
/// and logs never see it. `v=2` is the payload version: GameGrid never changes its meaning.
///
/// [token] must be a non-empty base64url string (the server returns 22 characters); anything else is an
/// [ArgumentError], so a malformed token never reaches a printed code.
String matchQrPayloadV2(String siteUrl, String matchId, String token) {
  if (!_base64UrlToken.hasMatch(token)) {
    throw ArgumentError.value(token, 'token', 'must be non-empty base64url');
  }
  return '${siteBaseUrl(siteUrl)}$refereeLinkPath'
      '${Uri.encodeComponent(matchId)}#t=$token&v=2';
}

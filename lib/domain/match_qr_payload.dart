import 'dart:convert';

import '../models/match_detail.dart';

/// The QR payload for the referee app (S44, legacy `MatchQRData`): compact JSON, keys in the legacy
/// order. This string is a contract with the referee app; do not change keys, order or nesting.
String matchQrPayload(MatchDetail detail) {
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

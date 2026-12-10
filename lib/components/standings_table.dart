import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../domain/standings/standing_row.dart';
import '../l10n/generated/app_localizations.dart';
import 'breakpoints.dart';

/// Standings table (S40): columns #, Team, M, W, L, SW, SL, Pts for [rows], already in table order.
/// The rank is the 1-based position in [rows] (ranks are unique, see S39).
///
/// The rank and team cells are pinned on narrow screens: only the numeric columns scroll
/// horizontally. By default the whole table scrolls vertically (always, so a parent RefreshIndicator
/// works). With [scrollVertically] false the table has no vertical scroll of its own, so a parent
/// scroll view (the league tabs, S51) scrolls it: an inner vertical scrollable would take every drag
/// and rows below the viewport could not be reached.
/// On wide screens the team column takes the free width and nothing scrolls. Every row has one
/// height that grows with the text scale (so a team name can wrap to two lines), and the pinned
/// part and the numeric part use the same height, so they stay aligned.
///
/// Header cells show the abbreviation with a [Tooltip] and a [Semantics] label with the full name
/// (Matches, Wins, ...). No team logos. Numbers use tabular figures. Odd rows get the surface
/// variant colour as zebra striping; both themes come from `AppColors`.
class StandingsTable extends StatelessWidget {
  const StandingsTable({
    super.key,
    required this.rows,
    this.scrollVertically = true,
  });

  final List<StandingRow> rows;

  /// Whether the table scrolls vertically itself (the default). False when a parent scroll view
  /// scrolls it.
  final bool scrollVertically;

  static const double _rankWidthNarrow = 40;
  static const double _teamWidthNarrow = 128;
  static const double _numberWidthNarrow = 56;
  static const double _rankWidthWide = 48;
  static const double _numberWidthWide = 64;
  static const double _minRowHeight = 56;
  static const double _minHeaderHeight = 40;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wide = isWide(context);
    final style = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    final lineHeight = _lineHeight(context, style);
    final rowHeight = _max(_minRowHeight, lineHeight * 2 + AppSpacing.sm * 2);
    final headerHeight = _max(_minHeaderHeight, lineHeight + AppSpacing.sm * 2);
    final rankWidth = wide ? _rankWidthWide : _rankWidthNarrow;
    final numberWidth = wide ? _numberWidthWide : _numberWidthNarrow;

    final pinned = <Widget>[
      _PinnedRow(
        height: headerHeight,
        rankWidth: rankWidth,
        header: true,
        rank: Semantics(
          label: l10n.standingsRankFull,
          excludeSemantics: true,
          child: Tooltip(
            message: l10n.standingsRankFull,
            child: _HeaderText(l10n.standingsRank),
          ),
        ),
        team: _HeaderText(l10n.standingsTeam, align: Alignment.centerLeft),
      ),
      for (var i = 0; i < rows.length; i++)
        _PinnedRow(
          height: rowHeight,
          rankWidth: rankWidth,
          zebra: i.isOdd,
          rank: Text('${i + 1}', style: style),
          team: Text(
            rows[i].teamName,
            style: style,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    final columns = [
      _NumberColumn(
        abbreviation: l10n.standingsPlayed,
        fullName: l10n.standingsPlayedFull,
        value: (r) => r.played,
      ),
      _NumberColumn(
        abbreviation: l10n.standingsWins,
        fullName: l10n.standingsWinsFull,
        value: (r) => r.wins,
      ),
      _NumberColumn(
        abbreviation: l10n.standingsLosses,
        fullName: l10n.standingsLossesFull,
        value: (r) => r.losses,
      ),
      _NumberColumn(
        abbreviation: l10n.standingsSetsWon,
        fullName: l10n.standingsSetsWonFull,
        value: (r) => r.setsWon,
      ),
      _NumberColumn(
        abbreviation: l10n.standingsSetsLost,
        fullName: l10n.standingsSetsLostFull,
        value: (r) => r.setsLost,
      ),
      _NumberColumn(
        abbreviation: l10n.standingsPoints,
        fullName: l10n.standingsPointsFull,
        value: (r) => r.points,
        bold: true,
      ),
    ];
    final numbers = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final column in columns)
              _NumberCell(
                width: numberWidth,
                height: headerHeight,
                header: true,
                child: Semantics(
                  label: column.fullName,
                  excludeSemantics: true,
                  child: Tooltip(
                    message: column.fullName,
                    child: _HeaderText(column.abbreviation),
                  ),
                ),
              ),
          ],
        ),
        for (var i = 0; i < rows.length; i++)
          Row(
            children: [
              for (final column in columns)
                _NumberCell(
                  width: numberWidth,
                  height: rowHeight,
                  zebra: i.isOdd,
                  child: Text(
                    '${column.value(rows[i])}',
                    style: style.copyWith(
                      fontWeight: column.bold ? FontWeight.bold : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );

    final pinnedWidth = rankWidth + (wide ? 0 : _teamWidthNarrow);
    final pinnedColumn = wide
        ? Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: pinned,
            ),
          )
        : SizedBox(
            width: pinnedWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: pinned,
            ),
          );
    final numericPart = wide
        ? numbers
        : Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: numbers,
            ),
          );

    final body = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [pinnedColumn, numericPart],
    );
    if (!scrollVertically) return body;
    // Always scrollable: a short table still takes the overscroll that pull to refresh needs.
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: body,
    );
  }

  static double _max(double a, double b) => a > b ? a : b;

  /// Height of one line of [style] at the active text scale.
  static double _lineHeight(BuildContext context, TextStyle style) {
    final fontSize = style.fontSize ?? 14;
    final height = style.height ?? 1.2;
    return MediaQuery.textScalerOf(context).scale(fontSize) * height;
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.text, {this.align = Alignment.center});

  final String text;
  final AlignmentGeometry align;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: align,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary(context),
        ),
      ),
    );
  }
}

/// Background of one cell: zebra fill for odd rows, a rule under the header.
BoxDecoration _cellDecoration(
  BuildContext context, {
  required bool zebra,
  required bool header,
}) {
  return BoxDecoration(
    color: zebra ? AppColors.surfaceVariant(context) : null,
    border: header
        ? Border(bottom: BorderSide(color: AppColors.divider(context)))
        : null,
  );
}

/// Rank and team cells of one row (or the header row), pinned on narrow screens.
class _PinnedRow extends StatelessWidget {
  const _PinnedRow({
    required this.height,
    required this.rankWidth,
    required this.rank,
    required this.team,
    this.zebra = false,
    this.header = false,
  });

  final double height;
  final double rankWidth;
  final Widget rank;
  final Widget team;
  final bool zebra;
  final bool header;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: _cellDecoration(context, zebra: zebra, header: header),
      child: Row(
        children: [
          SizedBox(
            width: rankWidth,
            child: Center(child: rank),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: team,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NumberColumn {
  const _NumberColumn({
    required this.abbreviation,
    required this.fullName,
    required this.value,
    this.bold = false,
  });

  final String abbreviation;
  final String fullName;
  final int Function(StandingRow row) value;
  final bool bold;
}

/// One cell of a numeric column, centred.
class _NumberCell extends StatelessWidget {
  const _NumberCell({
    required this.width,
    required this.height,
    required this.child,
    this.zebra = false,
    this.header = false,
  });

  final double width;
  final double height;
  final Widget child;
  final bool zebra;
  final bool header;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    alignment: Alignment.center,
    decoration: _cellDecoration(context, zebra: zebra, header: header),
    child: child,
  );
}

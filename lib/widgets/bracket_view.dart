import 'dart:math';
import 'package:flutter/material.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class BracketView extends StatefulWidget {
  final Tournament tournament;
  final ValueChanged<MatchRecord> onMatchTap;
  final GlobalKey? captureKey;

  const BracketView({
    super.key,
    required this.tournament,
    required this.onMatchTap,
    this.captureKey,
  });

  @override
  State<BracketView> createState() => _BracketViewState();
}

class _BracketViewState extends State<BracketView> {
  final TransformationController _transformController = TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Map<String, String> _buildFeederLabels() {
    final labels = <String, String>{};
    for (final m in widget.tournament.matches) {
      final shortRound = _shortMatchCode(m);
      if (m.nextWinMatchId != null) {
        labels['${m.nextWinMatchId}:${m.nextWinAsHome ? 'H' : 'A'}'] =
            'Gan. $shortRound';
      }
      if (m.nextLoseMatchId != null) {
        labels['${m.nextLoseMatchId}:${m.nextLoseAsHome ? 'H' : 'A'}'] =
            'Perd. $shortRound';
      }
    }
    return labels;
  }

  String _shortMatchCode(MatchRecord m) {
    final num = m.orderInRound + 1;
    switch (m.stage) {
      case MatchStage.winners:
        final lbl = m.roundLabel ?? 'R${m.round}';
        if (lbl.contains('Semifinal')) return 'SF$num';
        if (lbl.contains('Cuartos')) return 'CF$num';
        if (lbl.contains('Octavos')) return 'OF$num';
        if (lbl.contains('Final')) return 'Fin';
        return 'G${m.round}-$num';
      case MatchStage.losers:
        return 'P${m.round}-$num';
      case MatchStage.grandFinal:
        return 'GF1';
      default:
        return 'R${m.round}-$num';
    }
  }

  @override
  Widget build(BuildContext context) {
    final winnersMatches = widget.tournament.matches
        .where((m) => m.stage == MatchStage.winners)
        .toList();
    final losersMatches = widget.tournament.matches
        .where((m) => m.stage == MatchStage.losers)
        .toList();
    final grandFinals = widget.tournament.matches
        .where(
          (m) =>
              m.stage == MatchStage.grandFinal ||
              m.stage == MatchStage.grandFinalReset,
        )
        .toList();
    final thirdPlace = widget.tournament.matches
        .where((m) => m.stage == MatchStage.thirdPlace)
        .toList();

    if (winnersMatches.isEmpty && losersMatches.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Aún no hay llaves eliminatorias generadas.'),
        ),
      );
    }

    final feederLabels = _buildFeederLabels();

    final content = Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (winnersMatches.isNotEmpty) ...[
            _SectionHeading(
              title: widget.tournament.format == TournamentFormat.doubleElimination
                  ? 'Cuadro de Ganadores'
                  : 'Llave Eliminatoria',
              color: widget.tournament.sport.accentColor,
            ),
            const SizedBox(height: 12),
            _BracketColumns(
              tournament: widget.tournament,
              matches: winnersMatches,
              feederLabels: feederLabels,
              onMatchTap: widget.onMatchTap,
            ),
          ],
          if (thirdPlace.isNotEmpty) ...[
            const SizedBox(height: 20),
            const _SectionHeading(
              title: 'Partido por el 3er Puesto',
              color: Colors.amber,
            ),
            const SizedBox(height: 8),
            _BracketMatchCard(
              tournament: widget.tournament,
              match: thirdPlace.first,
              feederLabels: feederLabels,
              onTap: () => widget.onMatchTap(thirdPlace.first),
            ),
          ],
          if (losersMatches.isNotEmpty) ...[
            const SizedBox(height: 28),
            const _SectionHeading(
              title: 'Cuadro de Perdedores',
              color: Colors.orangeAccent,
            ),
            const SizedBox(height: 12),
            _BracketColumns(
              tournament: widget.tournament,
              matches: losersMatches,
              feederLabels: feederLabels,
              onMatchTap: widget.onMatchTap,
            ),
          ],
          if (grandFinals.isNotEmpty) ...[
            const SizedBox(height: 28),
            const _SectionHeading(
              title: 'Gran Final',
              color: Colors.amber,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final gf in grandFinals)
                  Padding(
                    padding: const EdgeInsets.only(right: 20),
                    child: _BracketMatchCard(
                      tournament: widget.tournament,
                      match: gf,
                      feederLabels: feederLabels,
                      onTap: () => widget.onMatchTap(gf),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    return Stack(
      children: [
        InteractiveViewer(
          transformationController: _transformController,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(60),
          minScale: 0.45,
          maxScale: 2.0,
          child: widget.captureKey != null
              ? RepaintBoundary(key: widget.captureKey, child: content)
              : content,
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: FloatingActionButton.small(
            heroTag: 'bracket_reset_zoom',
            tooltip: 'Centrar vista',
            onPressed: () {
              setState(() {
                _transformController.value = Matrix4.identity();
              });
            },
            child: const Icon(Icons.center_focus_strong),
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final Color color;

  const _SectionHeading({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }
}

class _BracketEdge {
  final Offset from;
  final Offset to;
  const _BracketEdge(this.from, this.to);
}

class _BracketColumns extends StatelessWidget {
  static const double _cardWidth = 216;
  static const double _cardHeight = 82;
  static const double _colGap = 36;
  static const double _rowGap = 16;
  static const double _headerHeight = 28;

  final Tournament tournament;
  final List<MatchRecord> matches;
  final Map<String, String> feederLabels;
  final ValueChanged<MatchRecord> onMatchTap;

  const _BracketColumns({
    required this.tournament,
    required this.matches,
    required this.feederLabels,
    required this.onMatchTap,
  });

  @override
  Widget build(BuildContext context) {
    final rounds = <int, List<MatchRecord>>{};
    for (final m in matches) {
      rounds.putIfAbsent(m.round, () => []).add(m);
    }
    final sortedRounds = rounds.keys.toList()..sort();
    for (final r in sortedRounds) {
      rounds[r]!.sort((a, b) => a.orderInRound.compareTo(b.orderInRound));
    }

    // Compute exact (x, y) top-left position for every match card in this tree
    final positions = <String, Offset>{};
    final yPositionsByRound = <int, List<double>>{};
    var maxBottom = 0.0;

    for (var rIdx = 0; rIdx < sortedRounds.length; rIdx++) {
      final roundKey = sortedRounds[rIdx];
      final roundMatches = rounds[roundKey]!;
      final x = rIdx * (_cardWidth + _colGap);
      final currentYs = <double>[];

      if (rIdx == 0) {
        for (var i = 0; i < roundMatches.length; i++) {
          final y = _headerHeight + i * (_cardHeight + _rowGap);
          currentYs.add(y);
          positions[roundMatches[i].id] = Offset(x, y);
          maxBottom = max(maxBottom, y + _cardHeight);
        }
      } else {
        final prevYs = yPositionsByRound[rIdx - 1]!;
        final sameCount = roundMatches.length == prevYs.length;
        for (var i = 0; i < roundMatches.length; i++) {
          double y;
          if (sameCount && i < prevYs.length) {
            // Double elimination Losers odd->even round preserves vertical alignment
            y = prevYs[i];
          } else {
            final idx1 = i * 2;
            final idx2 = i * 2 + 1;
            if (idx2 < prevYs.length) {
              y = (prevYs[idx1] + prevYs[idx2]) / 2;
            } else if (idx1 < prevYs.length) {
              y = prevYs[idx1];
            } else {
              y = _headerHeight + i * (_cardHeight + _rowGap);
            }
          }
          currentYs.add(y);
          positions[roundMatches[i].id] = Offset(x, y);
          maxBottom = max(maxBottom, y + _cardHeight);
        }
      }
      yPositionsByRound[rIdx] = currentYs;
    }

    // Collect orthogonal connector edges between matches within this bracket view
    final edges = <_BracketEdge>[];
    for (final m in matches) {
      final fromPos = positions[m.id];
      final targetPos = m.nextWinMatchId != null ? positions[m.nextWinMatchId!] : null;
      if (fromPos != null && targetPos != null) {
        final start = Offset(fromPos.dx + _cardWidth, fromPos.dy + _cardHeight / 2);
        final end = Offset(targetPos.dx, targetPos.dy + _cardHeight / 2);
        edges.add(_BracketEdge(start, end));
      }
    }

    final totalWidth = sortedRounds.length * _cardWidth +
        max(0, sortedRounds.length - 1) * _colGap;
    final totalHeight = max(120.0, maxBottom + 12);

    return SizedBox(
      width: totalWidth,
      height: totalHeight,
      child: Stack(
        children: [
          CustomPaint(
            size: Size(totalWidth, totalHeight),
            painter: _BracketConnectorPainter(
              edges: edges,
              color: Colors.grey.withValues(alpha: 0.45),
            ),
          ),
          for (var rIdx = 0; rIdx < sortedRounds.length; rIdx++) ...[
            Positioned(
              left: rIdx * (_cardWidth + _colGap),
              top: 0,
              width: _cardWidth,
              child: Text(
                rounds[sortedRounds[rIdx]]!.first.roundLabel ??
                    'Ronda ${sortedRounds[rIdx]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            for (final m in rounds[sortedRounds[rIdx]]!)
              Positioned(
                left: positions[m.id]!.dx,
                top: positions[m.id]!.dy,
                child: _BracketMatchCard(
                  tournament: tournament,
                  match: m,
                  feederLabels: feederLabels,
                  width: _cardWidth,
                  onTap: () => onMatchTap(m),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _BracketConnectorPainter extends CustomPainter {
  final List<_BracketEdge> edges;
  final Color color;

  const _BracketConnectorPainter({
    required this.edges,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    for (final e in edges) {
      final midX = (e.from.dx + e.to.dx) / 2;
      final path = Path()
        ..moveTo(e.from.dx, e.from.dy)
        ..lineTo(midX, e.from.dy)
        ..lineTo(midX, e.to.dy)
        ..lineTo(e.to.dx, e.to.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BracketConnectorPainter oldDelegate) {
    return oldDelegate.edges != edges || oldDelegate.color != color;
  }
}

class _BracketMatchCard extends StatelessWidget {
  final Tournament tournament;
  final MatchRecord match;
  final Map<String, String> feederLabels;
  final double width;
  final VoidCallback onTap;

  const _BracketMatchCard({
    required this.tournament,
    required this.match,
    required this.feederLabels,
    this.width = 216,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final homeName = match.homeId != null
        ? (tournament.participantById(match.homeId)?.name ?? 'TBD')
        : (match.isBye
            ? 'BYE'
            : (feederLabels['${match.id}:H'] ?? 'Por definir'));
    final awayName = match.awayId != null
        ? (tournament.participantById(match.awayId)?.name ?? 'TBD')
        : (match.isBye
            ? 'BYE'
            : (feederLabels['${match.id}:A'] ?? 'Por definir'));

    final canEdit = match.isPlayable;
    final accent = tournament.sport.accentColor;

    return InkWell(
      onTap: canEdit ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: match.isCompleted
                ? accent.withValues(alpha: 0.6)
                : (canEdit
                    ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)
                    : Colors.grey.withValues(alpha: 0.25)),
            width: match.isCompleted ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SlotRow(
              name: homeName,
              score: _formatSlotScore(match, true),
              isWinner: match.isCompleted && match.winnerId == match.homeId,
              isBye: match.homeId == null && match.isBye,
              isPlaceholder: match.homeId == null && !match.isBye,
              accent: accent,
            ),
            Divider(
              height: 1,
              color: Colors.grey.withValues(alpha: 0.2),
            ),
            _SlotRow(
              name: awayName,
              score: _formatSlotScore(match, false),
              isWinner: match.isCompleted && match.winnerId == match.awayId,
              isBye: match.awayId == null && match.isBye,
              isPlaceholder: match.awayId == null && !match.isBye,
              accent: accent,
            ),
            if (match.isWalkover || match.hasFirstLegOnly)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(11),
                  ),
                ),
                child: Text(
                  match.isWalkover
                      ? 'W.O.'
                      : 'Ida: ${match.sets.first.home}-${match.sets.first.away} · Falta Vuelta',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatSlotScore(MatchRecord m, bool isHome) {
    if (m.isBye) return 'BYE';
    if (m.hasFirstLegOnly) {
      final v = isHome ? m.sets.first.home : m.sets.first.away;
      return '$v*';
    }
    if (!m.isCompleted) return '-';
    if (tournament.sport.scoreInputMode == ScoreInputMode.chessOutcome) {
      if (m.isDraw) return '½';
      final won = (isHome && m.winnerId == m.homeId) ||
          (!isHome && m.winnerId == m.awayId);
      return won ? '1' : '0';
    }
    final val = isHome ? m.homeScore : m.awayScore;
    if (val == null) return '-';
    return val == val.roundToDouble() ? val.toInt().toString() : val.toString();
  }
}

class _SlotRow extends StatelessWidget {
  final String name;
  final String score;
  final bool isWinner;
  final bool isBye;
  final bool isPlaceholder;
  final Color accent;

  const _SlotRow({
    required this.name,
    required this.score,
    required this.isWinner,
    required this.isBye,
    this.isPlaceholder = false,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isWinner ? accent.withValues(alpha: 0.14) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isWinner ? FontWeight.w800 : FontWeight.w500,
                color: (isBye || isPlaceholder) ? Colors.grey : null,
                fontStyle:
                    (isBye || isPlaceholder) ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            score,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: isWinner ? accent : null,
            ),
          ),
        ],
      ),
    );
  }
}

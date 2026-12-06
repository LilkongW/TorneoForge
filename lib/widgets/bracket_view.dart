import 'package:flutter/material.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class BracketView extends StatelessWidget {
  final Tournament tournament;
  final ValueChanged<MatchRecord> onMatchTap;

  const BracketView({
    super.key,
    required this.tournament,
    required this.onMatchTap,
  });

  @override
  Widget build(BuildContext context) {
    final winnersMatches = tournament.matches
        .where((m) => m.stage == MatchStage.winners)
        .toList();
    final losersMatches = tournament.matches
        .where((m) => m.stage == MatchStage.losers)
        .toList();
    final grandFinals = tournament.matches
        .where(
          (m) =>
              m.stage == MatchStage.grandFinal ||
              m.stage == MatchStage.grandFinalReset,
        )
        .toList();
    final thirdPlace = tournament.matches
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

    return InteractiveViewer(
      constrained: false,
      boundaryMargin: const EdgeInsets.all(60),
      minScale: 0.55,
      maxScale: 1.8,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (winnersMatches.isNotEmpty) ...[
              _SectionHeading(
                title: tournament.format == TournamentFormat.doubleElimination
                    ? 'Cuadro de Ganadores'
                    : 'Llave Eliminatoria',
                color: tournament.sport.accentColor,
              ),
              const SizedBox(height: 12),
              _BracketColumns(
                tournament: tournament,
                matches: winnersMatches,
                onMatchTap: onMatchTap,
              ),
            ],
            if (thirdPlace.isNotEmpty) ...[
              const SizedBox(height: 20),
              _SectionHeading(
                title: 'Partido por el 3er Puesto',
                color: Colors.amber,
              ),
              const SizedBox(height: 8),
              _BracketMatchCard(
                tournament: tournament,
                match: thirdPlace.first,
                onTap: () => onMatchTap(thirdPlace.first),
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
                tournament: tournament,
                matches: losersMatches,
                onMatchTap: onMatchTap,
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
                children: [
                  for (final gf in grandFinals)
                    Padding(
                      padding: const EdgeInsets.only(right: 20),
                      child: _BracketMatchCard(
                        tournament: tournament,
                        match: gf,
                        onTap: () => onMatchTap(gf),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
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

class _BracketColumns extends StatelessWidget {
  final Tournament tournament;
  final List<MatchRecord> matches;
  final ValueChanged<MatchRecord> onMatchTap;

  const _BracketColumns({
    required this.tournament,
    required this.matches,
    required this.onMatchTap,
  });

  @override
  Widget build(BuildContext context) {
    final rounds = <int, List<MatchRecord>>{};
    for (final m in matches) {
      rounds.putIfAbsent(m.round, () => []).add(m);
    }
    final sortedRounds = rounds.keys.toList()..sort();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var rIdx = 0; rIdx < sortedRounds.length; rIdx++) ...[
          Builder(
            builder: (context) {
              final roundMatches = rounds[sortedRounds[rIdx]]!
                ..sort((a, b) => a.orderInRound.compareTo(b.orderInRound));
              final label = roundMatches.first.roundLabel ??
                  'Ronda ${sortedRounds[rIdx]}';
              // Increase vertical spacing exponentially per round for visual tree alignment
              final spacingMultiplier = (1 << rIdx).toDouble().clamp(1, 8);
              final gap = 14.0 * spacingMultiplier;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  for (final m in roundMatches)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: gap / 2),
                      child: _BracketMatchCard(
                        tournament: tournament,
                        match: m,
                        onTap: () => onMatchTap(m),
                      ),
                    ),
                ],
              );
            },
          ),
          if (rIdx < sortedRounds.length - 1)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Icon(Icons.arrow_forward, size: 18, color: Colors.grey),
            ),
        ],
      ],
    );
  }
}

class _BracketMatchCard extends StatelessWidget {
  final Tournament tournament;
  final MatchRecord match;
  final VoidCallback onTap;

  const _BracketMatchCard({
    required this.tournament,
    required this.match,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final homeName = match.homeId != null
        ? (tournament.participantById(match.homeId)?.name ?? 'TBD')
        : (match.isBye ? 'BYE' : 'Por definir');
    final awayName = match.awayId != null
        ? (tournament.participantById(match.awayId)?.name ?? 'TBD')
        : (match.isBye ? 'BYE' : 'Por definir');

    final canEdit = match.isPlayable;
    final accent = tournament.sport.accentColor;

    return InkWell(
      onTap: canEdit ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 215,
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
              accent: accent,
            ),
          ],
        ),
      ),
    );
  }

  String _formatSlotScore(MatchRecord m, bool isHome) {
    if (m.isBye) return 'BYE';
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
  final Color accent;

  const _SlotRow({
    required this.name,
    required this.score,
    required this.isWinner,
    required this.isBye,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                fontSize: 13,
                fontWeight: isWinner ? FontWeight.w800 : FontWeight.w500,
                color: isBye ? Colors.grey : null,
                fontStyle: isBye ? FontStyle.italic : FontStyle.normal,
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

import 'package:uuid/uuid.dart';
import '../models/sport_config.dart';
import '../models/tournament_event.dart';
import '../models/tournament_models.dart';
import 'tournament_engine.dart';

/// Compares two snapshots of the same tournament (e.g. from online sync or an
/// updated `.torneo` file) and produces user-facing change notifications.
class TournamentDiffEngine {
  static const _uuid = Uuid();

  static List<TournamentEvent> diff({
    required Tournament previous,
    required Tournament incoming,
  }) {
    final events = <TournamentEvent>[];
    final now = DateTime.now();
    final prevById = {for (final m in previous.matches) m.id: m};

    for (final m in incoming.matches) {
      if (m.isBye) continue;
      final old = prevById[m.id];

      final home = incoming.participantById(m.homeId)?.name ?? 'Por definir';
      final away = incoming.participantById(m.awayId)?.name ?? 'Por definir';
      final roundTag = m.roundLabel ?? 'Ronda ${m.round}';

      // 1. Newly completed or updated match score
      if (m.isCompleted && (old == null || !old.isCompleted)) {
        final scoreText = _formatScore(incoming.sport, m);
        events.add(
          TournamentEvent(
            id: _uuid.v4(),
            tournamentId: incoming.id,
            tournamentName: incoming.name,
            shareCode: incoming.shareCode,
            type: TournamentEventType.newResult,
            title: 'Nuevo resultado · ${incoming.name}',
            body: '$home $scoreText $away ($roundTag)',
            createdAt: now,
          ),
        );
      } else if (m.isCompleted &&
          old != null &&
          old.isCompleted &&
          (old.homeScore != m.homeScore ||
              old.awayScore != m.awayScore ||
              old.winnerId != m.winnerId ||
              old.isDraw != m.isDraw)) {
        final scoreText = _formatScore(incoming.sport, m);
        events.add(
          TournamentEvent(
            id: _uuid.v4(),
            tournamentId: incoming.id,
            tournamentName: incoming.name,
            shareCode: incoming.shareCode,
            type: TournamentEventType.resultUpdated,
            title: 'Resultado actualizado · ${incoming.name}',
            body: '$home $scoreText $away ($roundTag)',
            createdAt: now,
          ),
        );
      }

      // 2. Schedule / venue change on a pending match
      if (!m.isCompleted &&
          m.scheduledAt != null &&
          (old == null ||
              old.scheduledAt != m.scheduledAt ||
              old.venue != m.venue)) {
        final dt = m.scheduledAt!;
        final dd = dt.day.toString().padLeft(2, '0');
        final mo = dt.month.toString().padLeft(2, '0');
        final hh = dt.hour.toString().padLeft(2, '0');
        final mi = dt.minute.toString().padLeft(2, '0');
        final venue =
            (m.venue != null && m.venue!.isNotEmpty) ? ' · ${m.venue}' : '';
        events.add(
          TournamentEvent(
            id: _uuid.v4(),
            tournamentId: incoming.id,
            tournamentName: incoming.name,
            shareCode: incoming.shareCode,
            type: TournamentEventType.scheduleChanged,
            title: 'Horario programado · ${incoming.name}',
            body: '$home vs $away · $dd/$mo $hh:$mi$venue',
            createdAt: now,
          ),
        );
      }
    }

    // 3. Playoffs generated or new Swiss round added
    if (!previous.playoffsGenerated && incoming.playoffsGenerated) {
      events.add(
        TournamentEvent(
          id: _uuid.v4(),
          tournamentId: incoming.id,
          tournamentName: incoming.name,
          shareCode: incoming.shareCode,
          type: TournamentEventType.newRoundOrPlayoffs,
          title: '¡Llaves finales listas! · ${incoming.name}',
          body: 'Ya se generaron los cruces eliminatorios tras la fase de grupos.',
          createdAt: now,
        ),
      );
    } else if (incoming.format == TournamentFormat.swiss) {
      final prevRound = previous.matches.fold<int>(
        0,
        (maxR, m) => m.round > maxR ? m.round : maxR,
      );
      final nextRound = incoming.matches.fold<int>(
        0,
        (maxR, m) => m.round > maxR ? m.round : maxR,
      );
      if (nextRound > prevRound) {
        events.add(
          TournamentEvent(
            id: _uuid.v4(),
            tournamentId: incoming.id,
            tournamentName: incoming.name,
            shareCode: incoming.shareCode,
            type: TournamentEventType.newRoundOrPlayoffs,
            title: 'Nueva ronda suiza · ${incoming.name}',
            body: 'Ya están publicados los emparejamientos de la Ronda $nextRound.',
            createdAt: now,
          ),
        );
      }
    }

    // 4. Champion crowned
    final prevChamp = TournamentEngine.detectChampion(previous);
    final newChamp = TournamentEngine.detectChampion(incoming);
    if (newChamp != null && prevChamp?.id != newChamp.id) {
      events.add(
        TournamentEvent(
          id: _uuid.v4(),
          tournamentId: incoming.id,
          tournamentName: incoming.name,
          shareCode: incoming.shareCode,
          type: TournamentEventType.championCrowned,
          title: '🏆 ¡Campeón definido! · ${incoming.name}',
          body: '${newChamp.name} se coronó campeón del torneo.',
          createdAt: now,
        ),
      );
    }

    return events;
  }

  static String _formatScore(SportConfig sport, MatchRecord m) {
    if (sport.scoreInputMode == ScoreInputMode.chessOutcome) {
      if (m.isDraw) return '½ - ½';
      return m.winnerId == m.homeId ? '1 - 0' : '0 - 1';
    }
    final h = m.homeScore ?? 0;
    final a = m.awayScore ?? 0;
    final hStr = h == h.roundToDouble() ? h.toInt().toString() : h.toString();
    final aStr = a == a.roundToDouble() ? a.toInt().toString() : a.toString();
    if (sport.scoreInputMode == ScoreInputMode.sets && m.sets.isNotEmpty) {
      final setStr = m.sets.map((s) => '${s.home}-${s.away}').join(', ');
      return '$hStr-$aStr ($setStr)';
    }
    return '$hStr - $aStr';
  }
}

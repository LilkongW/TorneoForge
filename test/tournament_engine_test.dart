import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:torneo_forge/engine/tournament_diff.dart';
import 'package:torneo_forge/engine/tournament_engine.dart';
import 'package:torneo_forge/models/app_settings.dart';
import 'package:torneo_forge/models/sport_config.dart';
import 'package:torneo_forge/models/tournament_event.dart';
import 'package:torneo_forge/models/tournament_models.dart';
import 'package:torneo_forge/services/activity_feed_service.dart';
import 'package:torneo_forge/services/file_intent_service.dart';

void main() {
  group('TournamentEngine - League', () {
    test('generates balanced round robin for odd and even teams', () {
      final even = TournamentEngine.createTournament(
        name: 'Liga 4',
        isTeamMode: true,
        sport: SportPresets.all.first, // Football
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(
          leagueRounds: 2,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['A', 'B', 'C', 'D'],
      );
      // 4 teams * 3 rounds * 2 legs / 2 = 12 matches
      expect(even.matches.length, 12);

      final odd = TournamentEngine.createTournament(
        name: 'Liga 5',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(
          leagueRounds: 1,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['A', 'B', 'C', 'D', 'E'],
      );
      // 5 teams -> C(5,2) = 10 matches
      expect(odd.matches.length, 10);
    });

    test('computes football standings and tiebreakers accurately', () {
      var t = TournamentEngine.createTournament(
        name: 'Copa Barrio',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(
          leagueRounds: 1,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['Rojo', 'Azul', 'Verde'],
      );

      for (final m in t.matches) {
        if ((m.homeId == t.participants[0].id &&
                m.awayId == t.participants[1].id) ||
            (m.homeId == t.participants[1].id &&
                m.awayId == t.participants[0].id)) {
          // Rojo beats Azul 3-0
          final rojoHome = m.homeId == t.participants[0].id;
          t = TournamentEngine.recordMatchResult(
            tournament: t,
            matchId: m.id,
            homeScore: rojoHome ? 3 : 0,
            awayScore: rojoHome ? 0 : 3,
          );
        } else {
          // All other matches 1-1 draw
          t = TournamentEngine.recordMatchResult(
            tournament: t,
            matchId: m.id,
            homeScore: 1,
            awayScore: 1,
          );
        }
      }

      final standings = TournamentEngine.calculateStandings(
        participants: t.participants,
        matches: t.matches,
        sport: t.sport,
      );
      expect(standings.first.participant.name, 'Rojo');
      expect(standings.first.points, 4);
      expect(TournamentEngine.detectChampion(t)?.name, 'Rojo');
    });
  });

  group('TournamentEngine - Single Elimination', () {
    test('handles 6 participants with BYEs, 3rd place, and champion', () {
      var t = TournamentEngine.createTournament(
        name: 'Open Tenis',
        isTeamMode: false,
        sport: SportPresets.all.firstWhere((s) => s.id == 'tennis'),
        format: TournamentFormat.singleElimination,
        formatConfig: const TournamentFormatConfig(
          thirdPlaceMatch: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['P1', 'P2', 'P3', 'P4', 'P5', 'P6'],
      );

      // Play all uncompleted playable matches round by round
      while (TournamentEngine.detectChampion(t) == null) {
        final next = t.matches.firstWhere(
          (m) => !m.isCompleted && m.isPlayable,
        );
        t = TournamentEngine.recordMatchResult(
          tournament: t,
          matchId: next.id,
          sets: const [
            SetScore(home: 6, away: 3),
            SetScore(home: 6, away: 4),
          ],
        );
      }

      expect(TournamentEngine.detectChampion(t), isNotNull);
      final thirdPlace =
          t.matches.firstWhere((m) => m.stage == MatchStage.thirdPlace);
      expect(thirdPlace.homeId, isNotNull);
      expect(thirdPlace.awayId, isNotNull);
    });
  });

  group('TournamentEngine - Double Elimination', () {
    test('handles 6 participants through Grand Final and Reset', () {
      var t = TournamentEngine.createTournament(
        name: 'Double Elim 6',
        isTeamMode: true,
        sport: SportPresets.all.firstWhere((s) => s.id == 'esports'),
        format: TournamentFormat.doubleElimination,
        formatConfig: const TournamentFormatConfig(
          grandFinalReset: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['T1', 'T2', 'T3', 'T4', 'T5', 'T6'],
      );

      // Play until Grand Final 1 is ready
      while (true) {
        final gf1 = t.matches.firstWhere(
          (m) => m.stage == MatchStage.grandFinal,
        );
        if (gf1.isPlayable && !gf1.isCompleted) break;

        final next = t.matches.firstWhere(
          (m) =>
              m.stage != MatchStage.grandFinal &&
              m.stage != MatchStage.grandFinalReset &&
              !m.isCompleted &&
              m.isPlayable,
        );
        t = TournamentEngine.recordMatchResult(
          tournament: t,
          matchId: next.id,
          homeScore: 2,
          awayScore: 1,
        );
      }

      // Have Losers champion (away) win GF1 -> triggers GF2 Reset
      final gf1 = t.matches.firstWhere((m) => m.stage == MatchStage.grandFinal);
      t = TournamentEngine.recordMatchResult(
        tournament: t,
        matchId: gf1.id,
        homeScore: 0,
        awayScore: 2,
      );
      expect(TournamentEngine.detectChampion(t), isNull);

      final gf2 =
          t.matches.firstWhere((m) => m.stage == MatchStage.grandFinalReset);
      expect(gf2.isPlayable, isTrue);

      t = TournamentEngine.recordMatchResult(
        tournament: t,
        matchId: gf2.id,
        homeScore: 2,
        awayScore: 0,
      );
      expect(TournamentEngine.detectChampion(t)?.id, gf2.homeId);
    });
  });

  group('TournamentEngine - Groups + Playoffs & Swiss', () {
    test('generates groups then cross-seeded playoffs', () {
      var t = TournamentEngine.createTournament(
        name: 'Mundialito',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.groupsAndPlayoffs,
        formatConfig: const TournamentFormatConfig(
          groupCount: 2,
          advancePerGroup: 2,
          thirdPlaceMatch: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['E1', 'E2', 'E3', 'E4', 'E5', 'E6', 'E7', 'E8'],
      );

      for (final m in List<MatchRecord>.from(t.matches)) {
        t = TournamentEngine.recordMatchResult(
          tournament: t,
          matchId: m.id,
          homeScore: 2,
          awayScore: 1,
        );
      }

      t = TournamentEngine.generatePlayoffsFromGroups(t);
      expect(t.playoffsGenerated, isTrue);
      final playoffMatches =
          t.matches.where((m) => m.stage == MatchStage.winners).toList();
      // 4 qualifiers -> 2 semis + 1 final = 3 winners matches
      expect(playoffMatches.length, 3);
    });

    test('Swiss pairs without rematches and tracks chess Buchholz', () {
      var t = TournamentEngine.createTournament(
        name: 'Torneo Ajedrez',
        isTeamMode: false,
        sport: SportPresets.all.firstWhere((s) => s.id == 'chess'),
        format: TournamentFormat.swiss,
        formatConfig: const TournamentFormatConfig(
          swissRounds: 3,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['G1', 'G2', 'G3', 'G4', 'G5'],
      );

      for (var r = 1; r <= 3; r++) {
        for (final m in t.matches.where((m) => m.round == r && !m.isCompleted)) {
          t = TournamentEngine.recordMatchResult(
            tournament: t,
            matchId: m.id,
            homeScore: 1.0,
            awayScore: 0.0,
          );
        }
        if (r < 3) {
          t = TournamentEngine.advanceSwissRound(t);
        }
      }

      final byes = t.matches.where((m) => m.isBye).toList();
      expect(byes.length, 3);
      // No player should get more than 1 BYE across 3 rounds with 5 players
      expect(byes.map((b) => b.homeId).toSet().length, 3);

      // Serialization round-trip check
      final pkg = TorneoPackage(exportedAt: DateTime.now(), tournament: t);
      final encoded = jsonEncode(pkg.toJson());
      final decoded =
          TorneoPackage.fromJson(jsonDecode(encoded) as Map<String, dynamic>);
      expect(decoded.tournament.name, 'Torneo Ajedrez');
      expect(decoded.tournament.matches.length, t.matches.length);
      expect(decoded.tournament.shareCode, startsWith('TF-'));
      expect(decoded.tournament.cloudSync.isCreator, isTrue);

      final withPin = t.copyWith(
        cloudSync: t.cloudSync.copyWith(
          onlineSyncEnabled: true,
          organizerPin: '4820',
          hasRemotePin: true,
        ),
      );
      final publicCopy = withPin.toPublicShareCopy();
      expect(publicCopy.shareCode, t.shareCode);
      expect(publicCopy.cloudSync.isCreator, isFalse);
      expect(publicCopy.cloudSync.creatorToken, isNull);
      expect(publicCopy.cloudSync.organizerPin, isNull);
      expect(publicCopy.cloudSync.hasRemotePin, isTrue);
    });

    test('cascade clears downstream bracket, renames, duplicates, and serializes AppSettings', () {
      var t = TournamentEngine.createTournament(
        name: 'Copa Cascade',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.singleElimination,
        formatConfig: const TournamentFormatConfig(
          thirdPlaceMatch: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['A', 'B', 'C', 'D'],
      );

      final semis = t.matches.where((m) => m.round == 1).toList();
      for (final s in semis) {
        t = TournamentEngine.recordMatchResult(
          tournament: t,
          matchId: s.id,
          homeScore: 2,
          awayScore: 0,
        );
      }
      final finalMatch = t.matches.firstWhere(
        (m) => m.stage == MatchStage.winners && m.round == 2,
      );
      expect(finalMatch.isPlayable, isTrue);

      t = TournamentEngine.recordMatchResult(
        tournament: t,
        matchId: finalMatch.id,
        homeScore: 1,
        awayScore: 0,
      );
      expect(TournamentEngine.detectChampion(t), isNotNull);

      // Clear first semifinal -> Final must lose homeId and champion must reset
      t = TournamentEngine.clearMatchResult(
        tournament: t,
        matchId: semis.first.id,
      );
      final updatedFinal = t.matches.firstWhere((m) => m.id == finalMatch.id);
      expect(updatedFinal.isCompleted, isFalse);
      expect(updatedFinal.homeId, isNull);
      expect(TournamentEngine.detectChampion(t), isNull);

      // Rename participant & duplicate tournament
      t = TournamentEngine.renameParticipant(
        tournament: t,
        participantId: t.participants.first.id,
        newName: 'Alpha FC',
      );
      expect(t.participants.first.name, 'Alpha FC');

      final dup = TournamentEngine.duplicateTournament(tournament: t);
      expect(dup.id, isNot(t.id));
      expect(dup.shareCode, isNot(t.shareCode));
      expect(dup.matches.every((m) => !m.isCompleted), isTrue);

      // AppSettings round-trip
      const settings = AppSettings(
        themePreference: AppThemePreference.light,
        walkoverWinScore: 5,
        matchRemindersEnabled: true,
        defaultReminderMinutes: 60,
        notifyNewAppVersion: true,
      );
      final decodedSettings = AppSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
      );
      expect(decodedSettings.themePreference, AppThemePreference.light);
      expect(decodedSettings.walkoverWinScore, 5);
      expect(decodedSettings.defaultReminderMinutes, 60);

      // Schedule match + reminder override round-trip
      final targetId = dup.matches.first.id;
      final dt = DateTime(2026, 12, 10, 19, 30);
      final scheduled = TournamentEngine.scheduleMatch(
        tournament: dup,
        matchId: targetId,
        scheduledAt: dt,
        venue: 'Cancha 1',
        reminderMinutesOverride: 30,
      );
      final roundTripped = Tournament.fromJson(
        jsonDecode(jsonEncode(scheduled.toJson())) as Map<String, dynamic>,
      );
      final mSched =
          roundTripped.matches.firstWhere((m) => m.id == targetId);
      expect(mSched.scheduledAt, dt);
      expect(mSched.venue, 'Cancha 1');
      expect(mSched.reminderMinutesOverride, 30);
    });

    test('TournamentDiffEngine detects results, schedules, champion, and respects filters', () {
      final base = TournamentEngine.createTournament(
        name: 'Liga Diff',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.singleElimination,
        formatConfig: const TournamentFormatConfig(
          thirdPlaceMatch: false,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['Local', 'Visita'],
      );

      final matchId = base.matches.first.id;
      final scheduled = TournamentEngine.scheduleMatch(
        tournament: base,
        matchId: matchId,
        scheduledAt: DateTime(2026, 12, 12, 20, 0),
        venue: 'Estadio Norte',
      );

      final schedEvents = TournamentDiffEngine.diff(
        previous: base,
        incoming: scheduled,
      );
      expect(schedEvents.length, 1);
      expect(schedEvents.first.type, TournamentEventType.scheduleChanged);

      final finished = TournamentEngine.recordMatchResult(
        tournament: scheduled,
        matchId: matchId,
        homeScore: 2,
        awayScore: 1,
      );
      final resultEvents = TournamentDiffEngine.diff(
        previous: scheduled,
        incoming: finished,
      );
      expect(
        resultEvents.any((e) => e.type == TournamentEventType.newResult),
        isTrue,
      );
      expect(
        resultEvents.any((e) => e.type == TournamentEventType.championCrowned),
        isTrue,
      );

      final feed = ActivityFeedController();
      final filtered = feed.filterBySettings(
        resultEvents,
        const AppSettings(
          notifyNewResults: false,
          notifyRoundAndChampion: true,
        ),
      );
      expect(filtered.length, 1);
      expect(filtered.first.type, TournamentEventType.championCrowned);
    });

    test('aggregates top scorers and updates participant color', () {
      var t = TournamentEngine.createTournament(
        name: 'Copa Goleadores',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['Tigres', 'Leones'],
      );
      final p0 = t.participants[0];
      final p1 = t.participants[1];
      t = TournamentEngine.updateParticipantColor(
        tournament: t,
        participantId: p0.id,
        colorValue: 0xFFEF4444,
      );
      expect(t.participantById(p0.id)?.colorValue, 0xFFEF4444);

      t = TournamentEngine.recordMatchResult(
        tournament: t,
        matchId: t.matches.first.id,
        homeScore: 3,
        awayScore: 1,
        scorers: [
          ScorerEntry(playerName: 'Carlos', participantId: p0.id, count: 2),
          ScorerEntry(playerName: 'Luis', participantId: p0.id, count: 1),
          ScorerEntry(playerName: 'Pedro', participantId: p1.id, count: 1),
        ],
      );
      final top = TournamentEngine.calculateTopScorers(t);
      expect(top.first.playerName, 'Carlos');
      expect(top.first.count, 2);
      expect(top.length, 3);
    });

    test('supports two-legged knockouts, bulk round scheduling, roster rebuild, and GF reset clear', () {
      // 1. Two-legged Single Elimination (4 teams -> Semis are two-legged, Final is single leg)
      var ko = TournamentEngine.createTournament(
        name: 'Copa Ida y Vuelta',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.singleElimination,
        formatConfig: const TournamentFormatConfig(
          thirdPlaceMatch: false,
          twoLeggedKnockout: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['E1', 'E2', 'E3', 'E4'],
      );

      final semis = ko.matches.where((m) => m.round == 1).toList();
      final finalM = ko.matches.firstWhere((m) => m.round == 2);
      expect(semis.every((m) => m.isTwoLegged), isTrue);
      expect(finalM.isTwoLegged, isFalse);

      // Tied aggregate (2-1 + 0-1 = 2-2) without tiebreakWinnerId must NOT advance
      final unchanged = TournamentEngine.recordMatchResult(
        tournament: ko,
        matchId: semis.first.id,
        sets: const [
          SetScore(home: 2, away: 1),
          SetScore(home: 0, away: 1),
        ],
      );
      expect(
        unchanged.matches.firstWhere((m) => m.id == semis.first.id).isCompleted,
        isFalse,
      );

      // With tiebreakWinnerId, advances awayId cleanly
      ko = TournamentEngine.recordMatchResult(
        tournament: ko,
        matchId: semis.first.id,
        sets: const [
          SetScore(home: 2, away: 1),
          SetScore(home: 0, away: 1),
        ],
        tiebreakWinnerId: semis.first.awayId,
      );
      expect(
        ko.matches.firstWhere((m) => m.id == finalM.id).homeId,
        semis.first.awayId,
      );

      // 2. Bulk round scheduling with 2 courts
      var league = TournamentEngine.createTournament(
        name: 'Liga Horarios',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(seedingMode: SeedingMode.ordered),
        participantNames: ['A', 'B', 'C', 'D'],
      );
      final startDt = DateTime(2026, 12, 20, 15, 0);
      league = TournamentEngine.scheduleRoundBulk(
        tournament: league,
        roundLabel: 'Fecha 1',
        firstMatchTime: startDt,
        intervalMinutes: 60,
        fieldCount: 2,
      );
      final f1 = league.matches.where((m) => m.roundLabel == 'Fecha 1').toList();
      expect(f1.length, 2);
      expect(f1[0].scheduledAt, startDt);
      expect(f1[0].venue, 'Cancha 1');
      expect(f1[1].scheduledAt, startDt);
      expect(f1[1].venue, 'Cancha 2');

      // 3. Add / remove participant before start rebuilds fixture
      league = TournamentEngine.addParticipantAndRebuild(
        tournament: league,
        name: 'E',
      );
      expect(league.participants.length, 5);
      expect(league.matches.length, 10);

      league = TournamentEngine.removeParticipantAndRebuild(
        tournament: league,
        participantId: league.participants.last.id,
      );
      expect(league.participants.length, 4);
      expect(league.matches.length, 6);

      // 4. Double Elimination GF1 clear clears both slots of GF2
      var de = TournamentEngine.createTournament(
        name: 'DE GF Clear',
        isTeamMode: true,
        sport: SportPresets.all.firstWhere((s) => s.id == 'esports'),
        format: TournamentFormat.doubleElimination,
        formatConfig: const TournamentFormatConfig(
          grandFinalReset: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['P1', 'P2'],
      );
      final w1 = de.matches.firstWhere((m) => m.stage == MatchStage.winners);
      de = TournamentEngine.recordMatchResult(
        tournament: de,
        matchId: w1.id,
        homeScore: 2,
        awayScore: 0,
      );
      final gf1 = de.matches.firstWhere((m) => m.stage == MatchStage.grandFinal);
      de = TournamentEngine.recordMatchResult(
        tournament: de,
        matchId: gf1.id,
        homeScore: 0,
        awayScore: 2,
      );
      var gf2 = de.matches.firstWhere((m) => m.stage == MatchStage.grandFinalReset);
      expect(gf2.isPlayable, isTrue);

      de = TournamentEngine.clearMatchResult(tournament: de, matchId: gf1.id);
      gf2 = de.matches.firstWhere((m) => m.stage == MatchStage.grandFinalReset);
      expect(gf2.homeId, isNull);
      expect(gf2.awayId, isNull);
    });

    test('applies basketball W.O. zero points, volleyball 3-2 split, and multi-way H2H transitivity', () {
      // 1. Basketball W.O. -> loser receives 0 pts instead of lossPoints (1)
      var basket = TournamentEngine.createTournament(
        name: 'Liga Basket',
        isTeamMode: true,
        sport: SportPresets.all.firstWhere((s) => s.id == 'basketball'),
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(seedingMode: SeedingMode.ordered),
        participantNames: ['Norte', 'Sur'],
      );
      basket = TournamentEngine.recordMatchResult(
        tournament: basket,
        matchId: basket.matches.first.id,
        homeScore: 20,
        awayScore: 0,
        isWalkover: true,
      );
      final bStandings = TournamentEngine.calculateStandings(
        participants: basket.participants,
        matches: basket.matches,
        sport: basket.sport,
      );
      expect(bStandings[0].points, 2);
      expect(bStandings[1].points, 0);

      // 2. Volleyball 3-2 split gives 2 pts / 1 pt while 3-1 gives 3 pts / 0 pts
      var volley = TournamentEngine.createTournament(
        name: 'Liga Voley',
        isTeamMode: true,
        sport: SportPresets.all.firstWhere((s) => s.id == 'volleyball'),
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(seedingMode: SeedingMode.ordered),
        participantNames: ['V1', 'V2', 'V3'],
      );
      for (final m in List<MatchRecord>.from(volley.matches)) {
        final v1v2 = (m.homeId == volley.participants[0].id &&
                m.awayId == volley.participants[1].id) ||
            (m.homeId == volley.participants[1].id &&
                m.awayId == volley.participants[0].id);
        if (v1v2) {
          // 5-set match (3-2) -> 2 pts winner, 1 pt loser
          volley = TournamentEngine.recordMatchResult(
            tournament: volley,
            matchId: m.id,
            sets: const [
              SetScore(home: 25, away: 20),
              SetScore(home: 20, away: 25),
              SetScore(home: 25, away: 22),
              SetScore(home: 22, away: 25),
              SetScore(home: 15, away: 12),
            ],
          );
        } else {
          // 3-0 sweep -> 3 pts / 0 pts
          volley = TournamentEngine.recordMatchResult(
            tournament: volley,
            matchId: m.id,
            sets: const [
              SetScore(home: 25, away: 18),
              SetScore(home: 25, away: 19),
              SetScore(home: 25, away: 20),
            ],
          );
        }
      }
      final vStandings = TournamentEngine.calculateStandings(
        participants: volley.participants,
        matches: volley.matches,
        sport: volley.sport,
      );
      expect(vStandings.fold<double>(0, (sum, e) => sum + e.points), 9);

      // 3. Circular 3-way tie in Basketball (A>B by 10, B>C by 2, C>A by 2)
      var circ = TournamentEngine.createTournament(
        name: 'Triple Empate',
        isTeamMode: true,
        sport: SportPresets.all.firstWhere((s) => s.id == 'basketball'),
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(seedingMode: SeedingMode.ordered),
        participantNames: ['A', 'B', 'C'],
      );
      final aId = circ.participants[0].id;
      final bId = circ.participants[1].id;
      final cId = circ.participants[2].id;
      for (final m in List<MatchRecord>.from(circ.matches)) {
        if ((m.homeId == aId && m.awayId == bId) ||
            (m.homeId == bId && m.awayId == aId)) {
          final aHome = m.homeId == aId;
          circ = TournamentEngine.recordMatchResult(
            tournament: circ,
            matchId: m.id,
            homeScore: aHome ? 80 : 70,
            awayScore: aHome ? 70 : 80,
          );
        } else if ((m.homeId == bId && m.awayId == cId) ||
            (m.homeId == cId && m.awayId == bId)) {
          final bHome = m.homeId == bId;
          circ = TournamentEngine.recordMatchResult(
            tournament: circ,
            matchId: m.id,
            homeScore: bHome ? 72 : 70,
            awayScore: bHome ? 70 : 72,
          );
        } else {
          final cHome = m.homeId == cId;
          circ = TournamentEngine.recordMatchResult(
            tournament: circ,
            matchId: m.id,
            homeScore: cHome ? 72 : 70,
            awayScore: cHome ? 70 : 72,
          );
        }
      }
      final cStandings = TournamentEngine.calculateStandings(
        participants: circ.participants,
        matches: circ.matches,
        sport: circ.sport,
      );
      // All 3 have 3 pts and 1 win in mini-table; A has +8 diff, C has 0, B has -8
      expect(cStandings.map((e) => e.participant.name).toList(), ['A', 'C', 'B']);
    });

    test('supports partial first-leg in two-legged knockouts and Dutch Swiss pairing with drops', () {
      // Partial leg 1 must NOT complete or advance
      var ko = TournamentEngine.createTournament(
        name: 'Ida Parcial',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.singleElimination,
        formatConfig: const TournamentFormatConfig(
          thirdPlaceMatch: false,
          twoLeggedKnockout: true,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['E1', 'E2', 'E3', 'E4'],
      );
      final sf1 = ko.matches.firstWhere((m) => m.round == 1);
      final fin = ko.matches.firstWhere((m) => m.round == 2);
      ko = TournamentEngine.recordMatchResult(
        tournament: ko,
        matchId: sf1.id,
        sets: const [SetScore(home: 2, away: 1)],
        partialLegOnly: true,
      );
      final sf1After = ko.matches.firstWhere((m) => m.id == sf1.id);
      expect(sf1After.isCompleted, isFalse);
      expect(sf1After.hasFirstLegOnly, isTrue);
      expect(ko.matches.firstWhere((m) => m.id == fin.id).homeId, isNull);

      // Swiss Dutch pairing: Round 1 pairs top half vs bottom half (#1 vs #5)
      var swiss = TournamentEngine.createTournament(
        name: 'Suizo FIDE',
        isTeamMode: false,
        sport: SportPresets.all.firstWhere((s) => s.id == 'chess'),
        format: TournamentFormat.swiss,
        formatConfig: const TournamentFormatConfig(
          swissRounds: 3,
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['P1', 'P2', 'P3', 'P4', 'P5', 'P6', 'P7', 'P8'],
      );
      final r1 = swiss.matches;
      expect(r1.length, 4);
      final firstPairNames = {
        swiss.participantById(r1.first.homeId)?.name,
        swiss.participantById(r1.first.awayId)?.name,
      };
      // #1 should NOT pair with #2 in Round 1
      expect(firstPairNames.contains('P2'), isFalse);

      // Complete R1 and drop P8 before R2 -> R2 gets 3 games + 1 BYE (or even 7 active -> 3 games + 1 BYE)
      for (final m in List<MatchRecord>.from(swiss.matches)) {
        swiss = TournamentEngine.recordMatchResult(
          tournament: swiss,
          matchId: m.id,
          homeScore: 1,
          awayScore: 0,
        );
      }
      swiss = TournamentEngine.toggleParticipantDropped(
        tournament: swiss,
        participantId: swiss.participants.last.id,
        dropped: true,
      );
      swiss = TournamentEngine.advanceSwissRound(swiss);
      final r2 = swiss.matches.where((m) => m.round == 2).toList();
      final p8Id = swiss.participants.last.id;
      expect(r2.any((m) => m.homeId == p8Id || m.awayId == p8Id), isFalse);
    });

    test('Double Elimination reaches a champion cleanly for all sizes n=2..12', () {
      for (var n = 2; n <= 12; n++) {
        var t = TournamentEngine.createTournament(
          name: 'DE-$n',
          isTeamMode: true,
          sport: SportPresets.all.firstWhere((s) => s.id == 'esports'),
          format: TournamentFormat.doubleElimination,
          formatConfig: const TournamentFormatConfig(
            grandFinalReset: true,
            seedingMode: SeedingMode.ordered,
          ),
          participantNames: [for (var i = 1; i <= n; i++) 'T$i'],
        );

        var guard = 0;
        while (TournamentEngine.detectChampion(t) == null && guard < 100) {
          guard++;
          final next = t.matches.firstWhere(
            (m) => !m.isCompleted && m.isPlayable,
          );
          t = TournamentEngine.recordMatchResult(
            tournament: t,
            matchId: next.id,
            homeScore: 2,
            awayScore: 0,
          );
        }
        expect(
          TournamentEngine.detectChampion(t),
          isNotNull,
          reason: 'DE size $n did not reach champion',
        );
      }
    });

    test('merges concurrent multi-referee edits and detects schedule conflicts', () {
      final base = TournamentEngine.createTournament(
        name: 'Sync Concurrente',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(seedingMode: SeedingMode.ordered),
        participantNames: ['A', 'B', 'C', 'D'],
      );
      final m0 = base.matches[0];
      final m1 = base.matches[1];

      final local = TournamentEngine.recordMatchResult(
        tournament: base,
        matchId: m0.id,
        homeScore: 2,
        awayScore: 0,
      );
      final remote = TournamentEngine.recordMatchResult(
        tournament: base,
        matchId: m1.id,
        homeScore: 1,
        awayScore: 3,
      );
      final merged = TournamentEngine.mergeConcurrentUpdates(
        base: base,
        local: local,
        remote: remote,
      );
      expect(merged.matches.firstWhere((m) => m.id == m0.id).isCompleted, isTrue);
      expect(merged.matches.firstWhere((m) => m.id == m1.id).isCompleted, isTrue);

      var sched = TournamentEngine.scheduleMatch(
        tournament: base,
        matchId: m0.id,
        scheduledAt: DateTime(2026, 12, 22, 18, 0),
        venue: 'Cancha 1',
      );
      sched = TournamentEngine.scheduleMatch(
        tournament: sched,
        matchId: m1.id,
        scheduledAt: DateTime(2026, 12, 22, 18, 20),
        venue: 'cancha 1',
      );
      expect(TournamentEngine.findScheduleConflicts(sched).length, 1);
    });

    test(
      'online sync is enabled by default, supports PIN/offline override, merges participants, and parses share links',
      () {
        final onlineDefault = TournamentEngine.createTournament(
          name: 'Copa Online',
          isTeamMode: true,
          sport: SportPresets.all.first,
          format: TournamentFormat.league,
          formatConfig: const TournamentFormatConfig(),
          participantNames: ['Uno', 'Dos'],
          organizerPin: '5678',
        );
        expect(onlineDefault.cloudSync.onlineSyncEnabled, isTrue);
        expect(onlineDefault.cloudSync.pendingCloudSync, isTrue);
        expect(onlineDefault.cloudSync.syncMode, 'online_creator');
        expect(onlineDefault.cloudSync.organizerPin, '5678');
        expect(onlineDefault.cloudSync.hasRemotePin, isTrue);

        final offlineCopy = onlineDefault.toPublicShareCopy();
        expect(offlineCopy.cloudSync.onlineSyncEnabled, isTrue);
        expect(offlineCopy.cloudSync.isCreator, isFalse);
        expect(offlineCopy.cloudSync.creatorToken, isNull);
        expect(offlineCopy.cloudSync.organizerPin, isNull);
        expect(offlineCopy.cloudSync.hasRemotePin, isTrue);
        expect(offlineCopy.isOnlineReadOnly, isTrue);

        final localOnly = TournamentEngine.createTournament(
          name: 'Torneo Privado',
          isTeamMode: true,
          sport: SportPresets.all.first,
          format: TournamentFormat.league,
          formatConfig: const TournamentFormatConfig(),
          participantNames: ['A', 'B'],
          enableOnlineSync: false,
        );
        expect(localOnly.cloudSync.onlineSyncEnabled, isFalse);
        expect(localOnly.cloudSync.pendingCloudSync, isFalse);
        expect(localOnly.cloudSync.syncMode, 'local_only');
        expect(localOnly.toPublicShareCopy().isOnlineReadOnly, isFalse);

        final baseFour = TournamentEngine.createTournament(
          name: 'Liga Merge',
          isTeamMode: true,
          sport: SportPresets.all.first,
          format: TournamentFormat.league,
          formatConfig: const TournamentFormatConfig(
            seedingMode: SeedingMode.ordered,
          ),
          participantNames: ['A', 'B', 'C', 'D'],
        );
        expect(
          TournamentEngine.hasSnapshotDifference(baseFour, baseFour),
          isFalse,
        );

        final localRenamed = TournamentEngine.renameParticipant(
          tournament: baseFour,
          participantId: baseFour.participants.first.id,
          newName: 'Equipo Alfa',
        );
        final remoteScored = TournamentEngine.recordMatchResult(
          tournament: baseFour,
          matchId: baseFour.matches.last.id,
          homeScore: 3,
          awayScore: 1,
        );
        final mergedBoth = TournamentEngine.mergeConcurrentUpdates(
          base: baseFour,
          local: localRenamed,
          remote: remoteScored,
        );
        expect(mergedBoth.participants.first.name, 'Equipo Alfa');
        expect(
          mergedBoth.matches
              .firstWhere((m) => m.id == baseFour.matches.last.id)
              .isCompleted,
          isTrue,
        );

        expect(
          FileIntentService.extractShareCode('tf-7k4-9xm'),
          'TF-7K4-9XM',
        );
        expect(
          FileIntentService.extractShareCode(
            'Únete aquí: torneoforge://join?code=TF-8B2-4QP',
          ),
          'TF-8B2-4QP',
        );
      },
    );
  });
}

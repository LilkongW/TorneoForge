import 'dart:math';
import 'package:uuid/uuid.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class TournamentEngine {
  static const _uuid = Uuid();

  /// Creates a fully initialized [Tournament] with its opening fixtures/brackets.
  static Tournament createTournament({
    required String name,
    String? description,
    required bool isTeamMode,
    required SportConfig sport,
    required TournamentFormat format,
    required TournamentFormatConfig formatConfig,
    required List<String> participantNames,
    int? randomSeed,
  }) {
    final now = DateTime.now();
    final cleanedNames = participantNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toList();

    var participants = <Participant>[];
    for (var i = 0; i < cleanedNames.length; i++) {
      participants.add(
        Participant(
          id: _uuid.v4(),
          name: cleanedNames[i],
          seed: i + 1,
          colorValue:
              Participant.defaultPalette[i % Participant.defaultPalette.length],
        ),
      );
    }

    participants = _applySeeding(
      participants,
      formatConfig.seedingMode,
      randomSeed: randomSeed,
    );

    List<MatchRecord> matches;
    switch (format) {
      case TournamentFormat.league:
        matches = generateLeagueMatches(
          participants: participants,
          roundsMultiplier: formatConfig.leagueRounds,
          stage: MatchStage.league,
        );
        break;
      case TournamentFormat.singleElimination:
        matches = generateSingleElimination(
          participants: participants,
          thirdPlaceMatch: formatConfig.thirdPlaceMatch,
          twoLegged: formatConfig.twoLeggedKnockout,
        );
        break;
      case TournamentFormat.doubleElimination:
        matches = generateDoubleElimination(
          participants: participants,
          grandFinalReset: formatConfig.grandFinalReset,
        );
        break;
      case TournamentFormat.groupsAndPlayoffs:
        final grouped = assignGroups(
          participants: participants,
          groupCount: formatConfig.groupCount,
          seedingMode: formatConfig.seedingMode,
        );
        participants = grouped;
        matches = generateGroupStageMatches(
          participants: participants,
          roundsMultiplier: formatConfig.leagueRounds,
        );
        break;
      case TournamentFormat.swiss:
        matches = generateSwissRound(
          participants: participants,
          existingMatches: const [],
          sport: sport,
          roundNumber: 1,
        );
        break;
    }

    final id = _uuid.v4();
    return Tournament(
      id: id,
      shareCode: generateShareCode(seed: randomSeed),
      name: name.trim(),
      description: description?.trim().isEmpty == true ? null : description?.trim(),
      isTeamMode: isTeamMode,
      sport: sport,
      format: format,
      formatConfig: formatConfig,
      participants: participants,
      matches: matches,
      createdAt: now,
      updatedAt: now,
      cloudSync: CloudSyncMetadata(
        isCreator: true,
        creatorToken: _uuid.v4(),
      ),
    );
  }

  /// Generates a short, easy-to-type tournament identifier such as `TF-7K4-9XM`.
  static String generateShareCode({int? seed}) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random(seed);
    String part(int len) => List.generate(
          len,
          (_) => alphabet[rng.nextInt(alphabet.length)],
        ).join();
    return 'TF-${part(3)}-${part(3)}';
  }

  static List<Participant> _applySeeding(
    List<Participant> participants,
    SeedingMode mode, {
    int? randomSeed,
  }) {
    final list = List<Participant>.from(participants);
    if (mode == SeedingMode.random) {
      list.shuffle(Random(randomSeed));
    }
    return [
      for (var i = 0; i < list.length; i++) list[i].copyWith(seed: i + 1),
    ];
  }

  /// Standard circle / Berger algorithm for balanced round-robin fixtures.
  static List<MatchRecord> generateLeagueMatches({
    required List<Participant> participants,
    int roundsMultiplier = 1,
    MatchStage stage = MatchStage.league,
    String? groupId,
  }) {
    if (participants.length < 2) return const [];

    final ids = participants.map((p) => p.id).toList();
    if (ids.length.isOdd) {
      ids.add('__BYE__');
    }

    final n = ids.length;
    final roundsPerCycle = n - 1;
    final half = n ~/ 2;
    final allMatches = <MatchRecord>[];

    for (var cycle = 0; cycle < roundsMultiplier; cycle++) {
      final rotation = List<String>.from(ids);
      for (var r = 0; r < roundsPerCycle; r++) {
        final roundNumber = cycle * roundsPerCycle + r + 1;
        var order = 0;
        for (var i = 0; i < half; i++) {
          final p1 = rotation[i];
          final p2 = rotation[n - 1 - i];
          if (p1 == '__BYE__' || p2 == '__BYE__') {
            continue;
          }
          // Alternate home/away across cycles and first slot for fairness
          final swap = (cycle.isOdd) ^ (i == 0 && r.isOdd);
          final home = swap ? p2 : p1;
          final away = swap ? p1 : p2;

          allMatches.add(
            MatchRecord(
              id: _uuid.v4(),
              stage: stage,
              round: roundNumber,
              orderInRound: order++,
              groupId: groupId,
              roundLabel: groupId != null
                  ? 'Grupo $groupId · Fecha $roundNumber'
                  : 'Fecha $roundNumber',
              homeId: home,
              awayId: away,
            ),
          );
        }

        // Rotate all except index 0
        final last = rotation.removeLast();
        rotation.insert(1, last);
      }
    }

    return allMatches;
  }

  /// Assigns participants into groups A, B, C... using snake or sequential distribution.
  static List<Participant> assignGroups({
    required List<Participant> participants,
    required int groupCount,
    required SeedingMode seedingMode,
  }) {
    final effectiveCount = participants.length < 4
        ? 1
        : max(2, min(groupCount, participants.length ~/ 2));
    final groupLabels = List.generate(
      effectiveCount,
      (i) => String.fromCharCode(65 + i),
    );

    final result = <Participant>[];
    for (var i = 0; i < participants.length; i++) {
      int groupIdx;
      if (seedingMode == SeedingMode.snake) {
        final row = i ~/ effectiveCount;
        final col = i % effectiveCount;
        groupIdx = row.isEven ? col : (effectiveCount - 1 - col);
      } else {
        groupIdx = i % effectiveCount;
      }
      result.add(participants[i].copyWith(groupId: groupLabels[groupIdx]));
    }
    return result;
  }

  static List<MatchRecord> generateGroupStageMatches({
    required List<Participant> participants,
    int roundsMultiplier = 1,
  }) {
    final groups = <String, List<Participant>>{};
    for (final p in participants) {
      final gid = p.groupId ?? 'A';
      groups.putIfAbsent(gid, () => []).add(p);
    }

    final sortedKeys = groups.keys.toList()..sort();
    final matches = <MatchRecord>[];
    for (final gid in sortedKeys) {
      matches.addAll(
        generateLeagueMatches(
          participants: groups[gid]!,
          roundsMultiplier: roundsMultiplier,
          stage: MatchStage.group,
          groupId: gid,
        ),
      );
    }
    return matches;
  }

  /// Generates Single Elimination bracket with automatic BYE placement for top seeds.
  static List<MatchRecord> generateSingleElimination({
    required List<Participant> participants,
    bool thirdPlaceMatch = false,
    bool twoLegged = false,
    int startingRound = 1,
  }) {
    final n = participants.length;
    if (n < 2) return const [];

    final bracketSize = _nextPowerOfTwo(n);
    final totalRounds = (log(bracketSize) / ln2).round();
    final seededSlots = _buildSeededBracketOrder(bracketSize);

    // Map seed index (0..bracketSize-1) to participant ID or null (BYE)
    String? slotParticipant(int seedIndex) {
      return seedIndex < n ? participants[seedIndex].id : null;
    }

    // Create empty bracket tree from Round 1 to Final
    final roundMatchIds = <int, List<String>>{};
    for (var r = 1; r <= totalRounds; r++) {
      final count = bracketSize >> r;
      roundMatchIds[r] = List.generate(count, (_) => _uuid.v4());
    }

    String? thirdPlaceId;
    if (thirdPlaceMatch && totalRounds >= 2) {
      thirdPlaceId = _uuid.v4();
    }

    final matches = <MatchRecord>[];

    for (var r = 1; r <= totalRounds; r++) {
      final ids = roundMatchIds[r]!;
      final label = _knockoutRoundLabel(
        roundsRemaining: totalRounds - r,
      );

      for (var i = 0; i < ids.length; i++) {
        final matchId = ids[i];
        String? nextWinId;
        bool nextWinHome = true;
        if (r < totalRounds) {
          nextWinId = roundMatchIds[r + 1]![i ~/ 2];
          nextWinHome = i.isEven;
        }

        String? nextLoseId;
        bool nextLoseHome = true;
        if (thirdPlaceId != null && r == totalRounds - 1) {
          nextLoseId = thirdPlaceId;
          nextLoseHome = i.isEven;
        }

        String? homeId;
        String? awayId;
        if (r == 1) {
          homeId = slotParticipant(seededSlots[i * 2]);
          awayId = slotParticipant(seededSlots[i * 2 + 1]);
        }

        final isBye = r == 1 && (homeId == null || awayId == null);
        final byeWinner = isBye ? (homeId ?? awayId) : null;

        matches.add(
          MatchRecord(
            id: matchId,
            stage: MatchStage.winners,
            round: startingRound + r - 1,
            orderInRound: i,
            roundLabel: label,
            homeId: homeId,
            awayId: awayId,
            isBye: isBye,
            isCompleted: isBye,
            winnerId: byeWinner,
            nextWinMatchId: nextWinId,
            nextWinAsHome: nextWinHome,
            nextLoseMatchId: nextLoseId,
            nextLoseAsHome: nextLoseHome,
            leg: 1,
            isTwoLegged: twoLegged && r < totalRounds,
          ),
        );
      }
    }

    if (thirdPlaceId != null) {
      matches.add(
        MatchRecord(
          id: thirdPlaceId,
          stage: MatchStage.thirdPlace,
          round: startingRound + totalRounds - 1,
          orderInRound: 1,
          roundLabel: '3er Puesto',
          isCompleted: false,
        ),
      );
    }

    return _propagateAllByes(matches);
  }

  /// Generates a complete Double Elimination bracket (Winners + Losers + Grand Final + optional Reset).
  static List<MatchRecord> generateDoubleElimination({
    required List<Participant> participants,
    bool grandFinalReset = true,
  }) {
    final n = participants.length;
    if (n < 2) return const [];

    final bracketSize = _nextPowerOfTwo(n);
    final wRounds = (log(bracketSize) / ln2).round();
    final seededSlots = _buildSeededBracketOrder(bracketSize);

    String? slotParticipant(int seedIndex) {
      return seedIndex < n ? participants[seedIndex].id : null;
    }

    // Special case: 2 participants -> 1 Winners match + Grand Final + optional Reset
    if (wRounds == 1) {
      final w1Id = _uuid.v4();
      final gf1Id = _uuid.v4();
      final gf2Id = grandFinalReset ? _uuid.v4() : null;
      return [
        MatchRecord(
          id: w1Id,
          stage: MatchStage.winners,
          round: 1,
          orderInRound: 0,
          roundLabel: 'Semifinal / Ronda 1',
          homeId: slotParticipant(0),
          awayId: slotParticipant(1),
          nextWinMatchId: gf1Id,
          nextWinAsHome: true,
          nextLoseMatchId: gf1Id,
          nextLoseAsHome: false,
        ),
        MatchRecord(
          id: gf1Id,
          stage: MatchStage.grandFinal,
          round: 2,
          orderInRound: 0,
          roundLabel: 'Gran Final',
          nextWinMatchId: gf2Id,
          nextWinAsHome: true,
        ),
        if (gf2Id != null)
          MatchRecord(
            id: gf2Id,
            stage: MatchStage.grandFinalReset,
            round: 3,
            orderInRound: 0,
            roundLabel: 'Gran Final (Desempate)',
          ),
      ];
    }

    // Winners IDs: r = 1..wRounds
    final wIds = <int, List<String>>{};
    for (var r = 1; r <= wRounds; r++) {
      wIds[r] = List.generate(bracketSize >> r, (_) => _uuid.v4());
    }

    // Losers IDs: lr = 1..2*(wRounds - 1)
    final totalLRounds = 2 * (wRounds - 1);
    final lIds = <int, List<String>>{};
    // L1 has bracketSize / 4 matches
    lIds[1] = List.generate(bracketSize >> 2, (_) => _uuid.v4());
    for (var wr = 2; wr <= wRounds; wr++) {
      final majorR = 2 * (wr - 1);
      final majorCount = bracketSize >> wr;
      lIds[majorR] = List.generate(majorCount, (_) => _uuid.v4());
      if (wr < wRounds) {
        final minorR = majorR + 1;
        lIds[minorR] = List.generate(majorCount ~/ 2, (_) => _uuid.v4());
      }
    }

    final gf1Id = _uuid.v4();
    final gf2Id = grandFinalReset ? _uuid.v4() : null;
    final matches = <MatchRecord>[];

    // Build Winners bracket
    for (var r = 1; r <= wRounds; r++) {
      final ids = wIds[r]!;
      final label = 'Ganadores · ${_knockoutRoundLabel(roundsRemaining: wRounds - r)}';
      for (var i = 0; i < ids.length; i++) {
        String? nextWinId;
        bool nextWinHome = true;
        if (r < wRounds) {
          nextWinId = wIds[r + 1]![i ~/ 2];
          nextWinHome = i.isEven;
        } else {
          nextWinId = gf1Id;
          nextWinHome = true;
        }

        String? nextLoseId;
        bool nextLoseHome = false;
        if (r == 1) {
          nextLoseId = lIds[1]![i ~/ 2];
          nextLoseHome = i.isEven;
        } else {
          final targetMajorL = 2 * (r - 1);
          final targetList = lIds[targetMajorL]!;
          final flippedIndex = targetList.length - 1 - i;
          nextLoseId = targetList[flippedIndex];
          nextLoseHome = false; // Loser drops into away slot vs L survivor
        }

        String? homeId;
        String? awayId;
        if (r == 1) {
          homeId = slotParticipant(seededSlots[i * 2]);
          awayId = slotParticipant(seededSlots[i * 2 + 1]);
        }

        final isBye = r == 1 && (homeId == null || awayId == null);
        final byeWinner = isBye ? (homeId ?? awayId) : null;

        matches.add(
          MatchRecord(
            id: ids[i],
            stage: MatchStage.winners,
            round: r,
            orderInRound: i,
            roundLabel: label,
            homeId: homeId,
            awayId: awayId,
            isBye: isBye,
            isCompleted: isBye,
            winnerId: byeWinner,
            nextWinMatchId: nextWinId,
            nextWinAsHome: nextWinHome,
            nextLoseMatchId: nextLoseId,
            nextLoseAsHome: nextLoseHome,
          ),
        );
      }
    }

    // Build Losers bracket
    for (var lr = 1; lr <= totalLRounds; lr++) {
      final ids = lIds[lr]!;
      final label = lr == totalLRounds
          ? 'Perdedores · Final'
          : 'Perdedores · Ronda $lr';
      for (var i = 0; i < ids.length; i++) {
        String? nextWinId;
        bool nextWinHome = true;
        if (lr == totalLRounds) {
          nextWinId = gf1Id;
          nextWinHome = false;
        } else if (lr.isOdd) {
          // Odd losers round -> feeds straight into next major round (same index, home slot)
          nextWinId = lIds[lr + 1]![i];
          nextWinHome = true;
        } else {
          // Even losers round -> halves into next minor round
          nextWinId = lIds[lr + 1]![i ~/ 2];
          nextWinHome = i.isEven;
        }

        matches.add(
          MatchRecord(
            id: ids[i],
            stage: MatchStage.losers,
            round: lr,
            orderInRound: i,
            roundLabel: label,
            nextWinMatchId: nextWinId,
            nextWinAsHome: nextWinHome,
          ),
        );
      }
    }

    // Grand Final 1
    matches.add(
      MatchRecord(
        id: gf1Id,
        stage: MatchStage.grandFinal,
        round: wRounds + 1,
        orderInRound: 0,
        roundLabel: 'Gran Final',
        nextWinMatchId: gf2Id,
        nextWinAsHome: true,
      ),
    );

    if (gf2Id != null) {
      matches.add(
        MatchRecord(
          id: gf2Id,
          stage: MatchStage.grandFinalReset,
          round: wRounds + 2,
          orderInRound: 0,
          roundLabel: 'Gran Final (Desempate)',
          notes: 'Se juega solo si gana el campeón de Perdedores',
        ),
      );
    }

    return _propagateDoubleElimByes(matches);
  }

  static List<MatchRecord> _propagateAllByes(List<MatchRecord> matches) {
    final map = {for (final m in matches) m.id: m};
    final order = matches.map((m) => m.id).toList();

    for (final id in order) {
      final m = map[id]!;
      if (m.isBye && m.winnerId != null && m.nextWinMatchId != null) {
        final next = map[m.nextWinMatchId!];
        if (next != null) {
          map[next.id] = m.nextWinAsHome
              ? next.copyWith(homeId: m.winnerId)
              : next.copyWith(awayId: m.winnerId);
        }
      }
    }

    return [for (final id in order) map[id]!];
  }

  /// Propagates BYEs through Winners AND Losers brackets cleanly so empty feeder slots
  /// automatically advance single survivors in Losers Round 1/2.
  static List<MatchRecord> _propagateDoubleElimByes(List<MatchRecord> matches) {
    final map = {for (final m in matches) m.id: m};
    final order = matches.map((m) => m.id).toList();

    // Track which match IDs can potentially receive a real participant in home/away
    final canReceiveHome = <String, bool>{for (final id in order) id: false};
    final canReceiveAway = <String, bool>{for (final id in order) id: false};

    for (final m in matches) {
      if (m.stage == MatchStage.winners && m.round == 1) {
        canReceiveHome[m.id] = m.homeId != null;
        canReceiveAway[m.id] = m.awayId != null;
      }
    }

    // Iterate to fixed point propagating reachability and BYE wins
    var changed = true;
    while (changed) {
      changed = false;
      for (final id in order) {
        final m = map[id]!;
        final mayHaveHome = (m.homeId != null) || (canReceiveHome[id] ?? false);
        final mayHaveAway = (m.awayId != null) || (canReceiveAway[id] ?? false);

        // If this match is not W1, check whether it is doomed to be a BYE or double-BYE
        if (!(m.stage == MatchStage.winners && m.round == 1)) {
          final bothConfirmed = m.homeId != null && m.awayId != null;
          if (!bothConfirmed) {
            if (!mayHaveHome && !mayHaveAway && !m.isBye) {
              map[id] = m.copyWith(isBye: true, isCompleted: true, winnerId: null);
              changed = true;
              continue;
            }
            if (m.homeId != null && !mayHaveAway && !m.isBye) {
              map[id] = m.copyWith(
                isBye: true,
                isCompleted: true,
                winnerId: m.homeId,
              );
              changed = true;
            } else if (m.awayId != null && !mayHaveHome && !m.isBye) {
              map[id] = m.copyWith(
                isBye: true,
                isCompleted: true,
                winnerId: m.awayId,
              );
              changed = true;
            }
          }
        }

        final cur = map[id]!;
        // Propagate winner reachability & BYE winners
        if (cur.nextWinMatchId != null) {
          final targetId = cur.nextWinMatchId!;
          final target = map[targetId];
          if (target != null) {
            final thisCanProduceWinner = mayHaveHome || mayHaveAway;
            if (thisCanProduceWinner) {
              if (cur.nextWinAsHome && !(canReceiveHome[targetId] ?? false)) {
                canReceiveHome[targetId] = true;
                changed = true;
              } else if (!cur.nextWinAsHome &&
                  !(canReceiveAway[targetId] ?? false)) {
                canReceiveAway[targetId] = true;
                changed = true;
              }
            }
            if (cur.isBye && cur.winnerId != null) {
              final alreadySet = cur.nextWinAsHome
                  ? target.homeId == cur.winnerId
                  : target.awayId == cur.winnerId;
              if (!alreadySet) {
                map[targetId] = cur.nextWinAsHome
                    ? target.copyWith(homeId: cur.winnerId)
                    : target.copyWith(awayId: cur.winnerId);
                changed = true;
              }
            }
          }
        }

        // Propagate loser reachability (only real two-player matches produce a loser)
        if (cur.nextLoseMatchId != null) {
          final targetId = cur.nextLoseMatchId!;
          final thisCanProduceLoser = !cur.isBye && mayHaveHome && mayHaveAway;
          if (thisCanProduceLoser) {
            if (cur.nextLoseAsHome && !(canReceiveHome[targetId] ?? false)) {
              canReceiveHome[targetId] = true;
              changed = true;
            } else if (!cur.nextLoseAsHome &&
                !(canReceiveAway[targetId] ?? false)) {
              canReceiveAway[targetId] = true;
              changed = true;
            }
          }
        }
      }
    }

    return [for (final id in order) map[id]!];
  }

  /// Records or updates a match score and automatically advances winners/losers in brackets.
  static Tournament recordMatchResult({
    required Tournament tournament,
    required String matchId,
    double? homeScore,
    double? awayScore,
    List<SetScore> sets = const [],
    List<ScorerEntry>? scorers,
    bool forceDraw = false,
    String? tiebreakWinnerId,
    String? notes,
  }) {
    final matches = List<MatchRecord>.from(tournament.matches);
    final idx = matches.indexWhere((m) => m.id == matchId);
    if (idx == -1) return tournament;

    final match = matches[idx];
    if (match.isBye || match.homeId == null || match.awayId == null) {
      return tournament;
    }

    double? resolvedHome = homeScore;
    double? resolvedAway = awayScore;
    if (tournament.sport.scoreInputMode == ScoreInputMode.sets &&
        sets.isNotEmpty) {
      var homeSets = 0;
      var awaySets = 0;
      for (final s in sets) {
        if (s.home > s.away) {
          homeSets++;
        } else if (s.away > s.home) {
          awaySets++;
        }
      }
      resolvedHome = homeSets.toDouble();
      resolvedAway = awaySets.toDouble();
    } else if (match.isTwoLegged && sets.isNotEmpty) {
      // Aggregate total across Ida + Vuelta legs stored in sets
      var aggHome = 0;
      var aggAway = 0;
      for (final s in sets) {
        aggHome += s.home;
        aggAway += s.away;
      }
      resolvedHome = aggHome.toDouble();
      resolvedAway = aggAway.toDouble();
    }

    if (resolvedHome == null || resolvedAway == null) {
      return tournament;
    }

    final isKnockout = match.stage == MatchStage.winners ||
        match.stage == MatchStage.losers ||
        match.stage == MatchStage.thirdPlace ||
        match.stage == MatchStage.grandFinal ||
        match.stage == MatchStage.grandFinalReset;

    bool isDraw = false;
    String? winnerId;

    if (forceDraw || resolvedHome == resolvedAway) {
      if (isKnockout) {
        // Knockouts require a winner (penalties / tiebreak winner)
        if (tiebreakWinnerId != null &&
            (tiebreakWinnerId == match.homeId ||
                tiebreakWinnerId == match.awayId)) {
          winnerId = tiebreakWinnerId;
          isDraw = false;
        } else {
          // Cannot complete knockout draw without tiebreak winner
          return tournament;
        }
      } else if (tournament.sport.allowDraws) {
        isDraw = true;
        winnerId = null;
      } else {
        if (tiebreakWinnerId != null) {
          winnerId = tiebreakWinnerId;
        } else {
          return tournament;
        }
      }
    } else if (resolvedHome > resolvedAway) {
      winnerId = match.homeId;
    } else {
      winnerId = match.awayId;
    }

    // If overwriting an already completed bracket match with a different winner,
    // clear downstream stale slots before advancing the new winner.
    final map = {for (final m in matches) m.id: m};
    final order = matches.map((m) => m.id).toList();

    if (match.isCompleted && match.winnerId != null && match.winnerId != winnerId) {
      _clearDownstreamFromMatch(map, match);
    }

    final updatedMatch = match.copyWith(
      homeScore: resolvedHome,
      awayScore: resolvedAway,
      sets: sets,
      scorers: scorers ?? match.scorers,
      isCompleted: true,
      isDraw: isDraw,
      winnerId: winnerId,
      notes: notes ?? match.notes,
    );
    map[match.id] = updatedMatch;

    final loserId = winnerId == null
        ? null
        : (winnerId == updatedMatch.homeId
            ? updatedMatch.awayId
            : updatedMatch.homeId);

    // Special Grand Final Reset rule in Double Elimination:
    // GF1 home = Winners Champion, away = Losers Champion.
    // Only populate GF2 if Losers Champion (awayId) wins GF1!
    if (updatedMatch.stage == MatchStage.grandFinal &&
        updatedMatch.nextWinMatchId != null) {
      final gf2 = map[updatedMatch.nextWinMatchId!];
      if (gf2 != null) {
        if (winnerId == updatedMatch.awayId) {
          map[gf2.id] = gf2.copyWith(
            homeId: updatedMatch.homeId,
            awayId: updatedMatch.awayId,
            isBye: false,
            isCompleted: false,
            homeScore: null,
            awayScore: null,
            winnerId: null,
          );
        } else {
          // Winners champ won GF1 -> tournament over, clear GF2
          map[gf2.id] = gf2.copyWith(
            homeId: null,
            awayId: null,
            isBye: true,
            isCompleted: true,
            homeScore: null,
            awayScore: null,
            winnerId: null,
          );
        }
      }
    } else {
      if (updatedMatch.nextWinMatchId != null && winnerId != null) {
        final nextWin = map[updatedMatch.nextWinMatchId!];
        if (nextWin != null) {
          final updatedNext = updatedMatch.nextWinAsHome
              ? nextWin.copyWith(homeId: winnerId)
              : nextWin.copyWith(awayId: winnerId);
          map[nextWin.id] = updatedNext;
        }
      }
      if (updatedMatch.nextLoseMatchId != null && loserId != null) {
        final nextLose = map[updatedMatch.nextLoseMatchId!];
        if (nextLose != null) {
          final updatedNext = updatedMatch.nextLoseAsHome
              ? nextLose.copyWith(homeId: loserId)
              : nextLose.copyWith(awayId: loserId);
          map[nextLose.id] = updatedNext;
        }
      }
    }

    var finalMatches = [for (final id in order) map[id]!];
    if (tournament.format == TournamentFormat.doubleElimination) {
      finalMatches = _propagateDoubleElimByes(finalMatches);
    }

    return tournament.copyWith(
      matches: finalMatches,
      updatedAt: DateTime.now(),
    );
  }

  /// Clears a match's result and cascades cleanup to any downstream bracket matches.
  static Tournament clearMatchResult({
    required Tournament tournament,
    required String matchId,
  }) {
    final map = {for (final m in tournament.matches) m.id: m};
    final order = tournament.matches.map((m) => m.id).toList();
    final target = map[matchId];
    if (target == null || target.isBye) return tournament;

    _clearDownstreamFromMatch(map, target);
    map[matchId] = target.copyWith(
      homeScore: null,
      awayScore: null,
      sets: const [],
      scorers: const [],
      isCompleted: false,
      isDraw: false,
      winnerId: null,
      notes: null,
    );

    var finalMatches = [for (final id in order) map[id]!];
    if (tournament.format == TournamentFormat.doubleElimination) {
      finalMatches = _propagateDoubleElimByes(finalMatches);
    }

    return tournament.copyWith(
      matches: finalMatches,
      updatedAt: DateTime.now(),
    );
  }

  static void _clearDownstreamFromMatch(
    Map<String, MatchRecord> map,
    MatchRecord source,
  ) {
    void clearSlot(String? nextId, bool asHome) {
      if (nextId == null) return;
      final next = map[nextId];
      if (next == null) return;

      // Recursively clear anything fed by [next] first
      if (next.isCompleted) {
        _clearDownstreamFromMatch(map, next);
      }

      if (source.stage == MatchStage.grandFinal &&
          next.stage == MatchStage.grandFinalReset) {
        map[nextId] = next.copyWith(
          homeId: null,
          awayId: null,
          homeScore: null,
          awayScore: null,
          sets: const [],
          scorers: const [],
          isCompleted: false,
          isDraw: false,
          winnerId: null,
          isBye: false,
        );
        return;
      }

      map[nextId] = (asHome ? next.copyWith(homeId: null) : next.copyWith(awayId: null))
          .copyWith(
        homeScore: null,
        awayScore: null,
        sets: const [],
        scorers: const [],
        isCompleted: false,
        isDraw: false,
        winnerId: null,
        isBye: false,
      );
    }

    clearSlot(source.nextWinMatchId, source.nextWinAsHome);
    clearSlot(source.nextLoseMatchId, source.nextLoseAsHome);
  }

  /// Renames an existing participant in place across all matches.
  static Tournament renameParticipant({
    required Tournament tournament,
    required String participantId,
    required String newName,
  }) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return tournament;
    final updated = tournament.participants
        .map((p) => p.id == participantId ? p.copyWith(name: trimmed) : p)
        .toList();
    return tournament.copyWith(
      participants: updated,
      updatedAt: DateTime.now(),
    );
  }

  /// Updates a participant's badge color.
  static Tournament updateParticipantColor({
    required Tournament tournament,
    required String participantId,
    required int colorValue,
  }) {
    final updated = tournament.participants
        .map(
          (p) => p.id == participantId ? p.copyWith(colorValue: colorValue) : p,
        )
        .toList();
    return tournament.copyWith(
      participants: updated,
      updatedAt: DateTime.now(),
    );
  }

  /// Aggregates player scorers / MVPs sorted descending by total count.
  static List<ScorerEntry> calculateTopScorers(Tournament tournament) {
    final totals = <String, ScorerEntry>{};
    for (final m in tournament.matches) {
      if (!m.isCompleted) continue;
      for (final s in m.scorers) {
        final normalized = s.playerName.trim();
        if (normalized.isEmpty) continue;
        final key = '${s.participantId}::${normalized.toLowerCase()}';
        final prev = totals[key];
        if (prev == null) {
          totals[key] = ScorerEntry(
            playerName: normalized,
            participantId: s.participantId,
            count: s.count,
          );
        } else {
          totals[key] = ScorerEntry(
            playerName: prev.playerName,
            participantId: prev.participantId,
            count: prev.count + s.count,
          );
        }
      }
    }
    final list = totals.values.toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  /// Sets or clears date/time, venue, and reminder override for a match.
  static Tournament scheduleMatch({
    required Tournament tournament,
    required String matchId,
    DateTime? scheduledAt,
    String? venue,
    int? reminderMinutesOverride,
  }) {
    final matches = tournament.matches.map((m) {
      if (m.id != matchId) return m;
      return m.copyWith(
        scheduledAt: scheduledAt,
        venue: venue?.trim().isEmpty == true ? null : venue?.trim(),
        reminderMinutesOverride: reminderMinutesOverride,
      );
    }).toList();
    return tournament.copyWith(
      matches: matches,
      updatedAt: DateTime.now(),
    );
  }

  /// Automatically assigns sequential/parallel dates, times, and fields to all
  /// playable pending matches in [roundLabel].
  static Tournament scheduleRoundBulk({
    required Tournament tournament,
    required String roundLabel,
    required DateTime firstMatchTime,
    int intervalMinutes = 60,
    int fieldCount = 1,
    String fieldPrefix = 'Cancha',
    int? reminderMinutesOverride,
  }) {
    final safeFields = max(1, fieldCount);
    final safeInterval = max(0, intervalMinutes);
    var slotIndex = 0;

    final updatedMatches = tournament.matches.map((m) {
      if (m.isBye || m.isCompleted) return m;
      final lbl = m.roundLabel ?? 'Ronda ${m.round}';
      if (lbl != roundLabel) return m;

      final timeSlot = slotIndex ~/ safeFields;
      final fieldNum = (slotIndex % safeFields) + 1;
      slotIndex++;

      final scheduledAt =
          firstMatchTime.add(Duration(minutes: timeSlot * safeInterval));
      final venue = safeFields == 1 ? fieldPrefix : '$fieldPrefix $fieldNum';

      return m.copyWith(
        scheduledAt: scheduledAt,
        venue: venue,
        reminderMinutesOverride: reminderMinutesOverride,
      );
    }).toList();

    return tournament.copyWith(
      matches: updatedMatches,
      updatedAt: DateTime.now(),
    );
  }

  /// Rebuilds fixtures from [participants] before any match has been played,
  /// preserving participant IDs and custom colors.
  static Tournament rebuildFixturesBeforeStart({
    required Tournament tournament,
    required List<Participant> participants,
    bool shuffleOrder = false,
  }) {
    if (tournament.completedPlayableMatches > 0) return tournament;
    var nextParticipants = List<Participant>.from(participants);
    if (shuffleOrder) {
      nextParticipants.shuffle();
    }
    nextParticipants = [
      for (var i = 0; i < nextParticipants.length; i++)
        nextParticipants[i].copyWith(seed: i + 1),
    ];

    List<MatchRecord> matches;
    switch (tournament.format) {
      case TournamentFormat.league:
        matches = generateLeagueMatches(
          participants: nextParticipants,
          roundsMultiplier: tournament.formatConfig.leagueRounds,
          stage: MatchStage.league,
        );
        break;
      case TournamentFormat.singleElimination:
        matches = generateSingleElimination(
          participants: nextParticipants,
          thirdPlaceMatch: tournament.formatConfig.thirdPlaceMatch,
          twoLegged: tournament.formatConfig.twoLeggedKnockout,
        );
        break;
      case TournamentFormat.doubleElimination:
        matches = generateDoubleElimination(
          participants: nextParticipants,
          grandFinalReset: tournament.formatConfig.grandFinalReset,
        );
        break;
      case TournamentFormat.groupsAndPlayoffs:
        nextParticipants = assignGroups(
          participants: nextParticipants,
          groupCount: tournament.formatConfig.groupCount,
          seedingMode: tournament.formatConfig.seedingMode,
        );
        matches = generateGroupStageMatches(
          participants: nextParticipants,
          roundsMultiplier: tournament.formatConfig.leagueRounds,
        );
        break;
      case TournamentFormat.swiss:
        matches = generateSwissRound(
          participants: nextParticipants,
          existingMatches: const [],
          sport: tournament.sport,
          roundNumber: 1,
        );
        break;
    }

    return tournament.copyWith(
      participants: nextParticipants,
      matches: matches,
      playoffsGenerated: false,
      updatedAt: DateTime.now(),
    );
  }

  static Tournament addParticipantAndRebuild({
    required Tournament tournament,
    required String name,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || tournament.completedPlayableMatches > 0) {
      return tournament;
    }
    final idx = tournament.participants.length;
    final added = Participant(
      id: _uuid.v4(),
      name: trimmed,
      seed: idx + 1,
      colorValue:
          Participant.defaultPalette[idx % Participant.defaultPalette.length],
    );
    return rebuildFixturesBeforeStart(
      tournament: tournament,
      participants: [...tournament.participants, added],
    );
  }

  static Tournament removeParticipantAndRebuild({
    required Tournament tournament,
    required String participantId,
  }) {
    if (tournament.completedPlayableMatches > 0) return tournament;
    final minRequired =
        tournament.format == TournamentFormat.groupsAndPlayoffs ? 4 : 2;
    if (tournament.participants.length <= minRequired) return tournament;
    final remaining = tournament.participants
        .where((p) => p.id != participantId)
        .toList();
    return rebuildFixturesBeforeStart(
      tournament: tournament,
      participants: remaining,
    );
  }

  /// Creates a fresh copy of [tournament] with all scores cleared (new edition).
  static Tournament duplicateTournament({
    required Tournament tournament,
    String? newName,
  }) {
    final orderedParticipants = List<Participant>.from(tournament.participants)
      ..sort((a, b) => a.seed.compareTo(b.seed));
    return createTournament(
      name: newName?.trim().isNotEmpty == true
          ? newName!.trim()
          : '${tournament.name} (Nueva edición)',
      description: tournament.description,
      isTeamMode: tournament.isTeamMode,
      sport: tournament.sport,
      format: tournament.format,
      formatConfig: tournament.formatConfig.copyWith(
        seedingMode: SeedingMode.ordered,
      ),
      participantNames: orderedParticipants.map((p) => p.name).toList(),
    );
  }

  /// Generates Playoffs bracket from completed/current Group Stage standings.
  static Tournament generatePlayoffsFromGroups(Tournament tournament) {
    if (tournament.format != TournamentFormat.groupsAndPlayoffs) {
      return tournament;
    }

    final groupIds = tournament.participants
        .map((p) => p.groupId ?? 'A')
        .toSet()
        .toList()
      ..sort();

    final qualifiersByGroup = <String, List<Participant>>{};
    for (final gid in groupIds) {
      final groupMatches = tournament.matches
          .where((m) => m.stage == MatchStage.group && m.groupId == gid)
          .toList();
      final groupParticipants = tournament.participants
          .where((p) => (p.groupId ?? 'A') == gid)
          .toList();
      final standings = calculateStandings(
        participants: groupParticipants,
        matches: groupMatches,
        sport: tournament.sport,
      );
      final count = min(tournament.formatConfig.advancePerGroup, standings.length);
      qualifiersByGroup[gid] =
          standings.take(count).map((s) => s.participant).toList();
    }

    // Cross-seed qualifiers so A1 plays B2, B1 plays A2, etc., in opposite halves
    final seededQualifiers = <Participant>[];
    final maxAdv = tournament.formatConfig.advancePerGroup;

    if (groupIds.length >= 2 && maxAdv >= 2) {
      final pairedMatchups = <(Participant, Participant)>[];
      final otherSideMatchups = <(Participant, Participant)>[];

      for (var g = 0; g < groupIds.length; g += 2) {
        final g1 = groupIds[g];
        final list1 = qualifiersByGroup[g1] ?? const [];
        if (g + 1 < groupIds.length) {
          final g2 = groupIds[g + 1];
          final list2 = qualifiersByGroup[g2] ?? const [];
          if (list1.isNotEmpty && list2.length > 1) {
            pairedMatchups.add((list1[0], list2[1]));
          } else if (list1.isNotEmpty) {
            seededQualifiers.add(list1[0]);
          }
          if (list2.isNotEmpty && list1.length > 1) {
            otherSideMatchups.add((list2[0], list1[1]));
          } else if (list2.isNotEmpty) {
            seededQualifiers.add(list2[0]);
          }
          for (var pos = 2; pos < maxAdv; pos++) {
            if (pos < list1.length) seededQualifiers.add(list1[pos]);
            if (pos < list2.length) seededQualifiers.add(list2[pos]);
          }
        } else {
          seededQualifiers.addAll(list1);
        }
      }

      final allPairs = [...pairedMatchups, ...otherSideMatchups];
      if (allPairs.isNotEmpty && seededQualifiers.isEmpty) {
        final totalQ = allPairs.length * 2;
        final bracketSize = _nextPowerOfTwo(totalQ);
        final slots = _buildSeededBracketOrder(bracketSize);
        final positioned = List<Participant?>.filled(totalQ, null);
        for (var i = 0; i < allPairs.length; i++) {
          final s1 = slots[i * 2];
          final s2 = slots[i * 2 + 1];
          if (s1 < totalQ && s2 < totalQ) {
            positioned[s1] = allPairs[i].$1;
            positioned[s2] = allPairs[i].$2;
          }
        }
        if (positioned.every((e) => e != null)) {
          seededQualifiers.addAll(positioned.cast<Participant>());
        } else {
          for (final pair in allPairs) {
            seededQualifiers.add(pair.$1);
            seededQualifiers.add(pair.$2);
          }
        }
      } else {
        for (final pair in allPairs) {
          seededQualifiers.add(pair.$1);
          seededQualifiers.add(pair.$2);
        }
      }
    } else {
      for (var pos = 0; pos < maxAdv; pos++) {
        for (final gid in groupIds) {
          final q = qualifiersByGroup[gid]!;
          if (pos < q.length) seededQualifiers.add(q[pos]);
        }
      }
    }

    if (seededQualifiers.length < 2) return tournament;

    final maxGroupRound = tournament.matches
        .where((m) => m.stage == MatchStage.group)
        .fold<int>(0, (prev, m) => max(prev, m.round));

    final playoffMatches = generateSingleElimination(
      participants: seededQualifiers,
      thirdPlaceMatch: tournament.formatConfig.thirdPlaceMatch,
      twoLegged: tournament.formatConfig.twoLeggedKnockout,
      startingRound: maxGroupRound + 1,
    );

    final keptGroupMatches = tournament.matches
        .where((m) => m.stage == MatchStage.group)
        .toList();

    return tournament.copyWith(
      matches: [...keptGroupMatches, ...playoffMatches],
      playoffsGenerated: true,
      updatedAt: DateTime.now(),
    );
  }

  /// Generates the next Swiss round pairing players with closest points without rematches.
  static List<MatchRecord> generateSwissRound({
    required List<Participant> participants,
    required List<MatchRecord> existingMatches,
    required SportConfig sport,
    required int roundNumber,
  }) {
    if (participants.length < 2) return const [];

    final standings = calculateStandings(
      participants: participants,
      matches: existingMatches,
      sport: sport,
    );

    // Track past opponents and past BYEs
    final playedOpponents = <String, Set<String>>{
      for (final p in participants) p.id: <String>{},
    };
    final hadBye = <String>{};

    for (final m in existingMatches) {
      if (m.isBye && m.homeId != null) {
        hadBye.add(m.homeId!);
      } else if (m.homeId != null && m.awayId != null) {
        playedOpponents[m.homeId!]?.add(m.awayId!);
        playedOpponents[m.awayId!]?.add(m.homeId!);
      }
    }

    final ordered = standings.map((s) => s.participant).toList();
    final newMatches = <MatchRecord>[];
    var order = 0;

    // Assign BYE first if odd number of participants (lowest ranked without prior BYE)
    if (ordered.length.isOdd) {
      var byeIdx = ordered.length - 1;
      for (var i = ordered.length - 1; i >= 0; i--) {
        if (!hadBye.contains(ordered[i].id)) {
          byeIdx = i;
          break;
        }
      }
      final byePlayer = ordered.removeAt(byeIdx);
      newMatches.add(
        MatchRecord(
          id: _uuid.v4(),
          stage: MatchStage.swiss,
          round: roundNumber,
          orderInRound: 999,
          roundLabel: 'Ronda $roundNumber',
          homeId: byePlayer.id,
          awayId: null,
          homeScore: sport.winPoints,
          awayScore: 0,
          isBye: true,
          isCompleted: true,
          winnerId: byePlayer.id,
          notes: 'Descanso (BYE)',
        ),
      );
    }

    // Backtracking matcher to guarantee no rematches when possible
    final pairs = _findSwissPairs(ordered, playedOpponents);
    for (final pair in pairs) {
      newMatches.add(
        MatchRecord(
          id: _uuid.v4(),
          stage: MatchStage.swiss,
          round: roundNumber,
          orderInRound: order++,
          roundLabel: 'Ronda $roundNumber',
          homeId: pair.$1.id,
          awayId: pair.$2.id,
        ),
      );
    }

    return newMatches;
  }

  /// Generates and appends the next Swiss round to [tournament].
  static Tournament advanceSwissRound(Tournament tournament) {
    if (tournament.format != TournamentFormat.swiss) return tournament;

    final currentMaxRound = tournament.matches
        .fold<int>(0, (prev, m) => max(prev, m.round));
    if (currentMaxRound >= tournament.formatConfig.swissRounds) {
      return tournament;
    }

    final nextRound = generateSwissRound(
      participants: tournament.participants,
      existingMatches: tournament.matches,
      sport: tournament.sport,
      roundNumber: currentMaxRound + 1,
    );

    return tournament.copyWith(
      matches: [...tournament.matches, ...nextRound],
      updatedAt: DateTime.now(),
    );
  }

  static List<(Participant, Participant)> _findSwissPairs(
    List<Participant> ordered,
    Map<String, Set<String>> playedOpponents,
  ) {
    final result = <(Participant, Participant)>[];
    final used = <int>{};

    bool backtrack(bool allowRematch) {
      if (used.length == ordered.length) return true;
      var first = -1;
      for (var i = 0; i < ordered.length; i++) {
        if (!used.contains(i)) {
          first = i;
          break;
        }
      }
      if (first == -1) return true;
      used.add(first);

      for (var j = first + 1; j < ordered.length; j++) {
        if (used.contains(j)) continue;
        final alreadyPlayed =
            playedOpponents[ordered[first].id]?.contains(ordered[j].id) ?? false;
        if (!allowRematch && alreadyPlayed) continue;

        used.add(j);
        result.add((ordered[first], ordered[j]));
        if (backtrack(allowRematch)) return true;
        result.removeLast();
        used.remove(j);
      }

      used.remove(first);
      return false;
    }

    if (!backtrack(false)) {
      result.clear();
      used.clear();
      backtrack(true);
    }

    return result;
  }

  /// Calculates full standings sorted by [sport.tiebreakers].
  static List<StandingEntry> calculateStandings({
    required List<Participant> participants,
    required List<MatchRecord> matches,
    required SportConfig sport,
  }) {
    final stats = <String, _MutableStanding>{
      for (final p in participants) p.id: _MutableStanding(p),
    };

    final completedMatches =
        matches.where((m) => m.isCompleted && (m.homeId != null)).toList();

    for (final m in completedMatches) {
      if (m.isBye) {
        final st = stats[m.homeId!];
        if (st != null) {
          st.played++;
          st.wins++;
          st.points += sport.winPoints;
        }
        continue;
      }

      if (m.homeId == null || m.awayId == null) continue;
      final home = stats[m.homeId!];
      final away = stats[m.awayId!];
      if (home == null || away == null) continue;

      final hScore = m.homeScore ?? 0;
      final aScore = m.awayScore ?? 0;

      home.played++;
      away.played++;

      if (sport.scoreInputMode == ScoreInputMode.sets && m.sets.isNotEmpty) {
        for (final s in m.sets) {
          home.scoreFor += s.home;
          home.scoreAgainst += s.away;
          away.scoreFor += s.away;
          away.scoreAgainst += s.home;
          if (s.home > s.away) {
            home.setsFor++;
            away.setsAgainst++;
          } else if (s.away > s.home) {
            away.setsFor++;
            home.setsAgainst++;
          }
        }
      } else {
        home.scoreFor += hScore;
        home.scoreAgainst += aScore;
        away.scoreFor += aScore;
        away.scoreAgainst += hScore;
      }

      if (m.isDraw) {
        home.draws++;
        away.draws++;
        home.points += sport.drawPoints;
        away.points += sport.drawPoints;
        home.opponentOutcomes.add((m.awayId!, 0.5));
        away.opponentOutcomes.add((m.homeId!, 0.5));
      } else if (m.winnerId == m.homeId) {
        home.wins++;
        away.losses++;
        home.points += sport.winPoints;
        away.points += sport.lossPoints;
        home.opponentOutcomes.add((m.awayId!, 1.0));
        away.opponentOutcomes.add((m.homeId!, 0.0));
      } else if (m.winnerId == m.awayId) {
        away.wins++;
        home.losses++;
        away.points += sport.winPoints;
        home.points += sport.lossPoints;
        away.opponentOutcomes.add((m.homeId!, 1.0));
        home.opponentOutcomes.add((m.awayId!, 0.0));
      }
    }

    // Compute Buchholz & Sonneborn-Berger
    for (final st in stats.values) {
      var bhz = 0.0;
      var sb = 0.0;
      for (final (oppId, mult) in st.opponentOutcomes) {
        final oppPts = stats[oppId]?.points ?? 0;
        bhz += oppPts;
        sb += oppPts * mult;
      }
      st.buchholz = bhz;
      st.sonnebornBerger = sb;
    }

    final entries = stats.values.map((s) => s.toEntry()).toList();
    entries.sort((a, b) => _compareStandings(a, b, completedMatches, sport));
    return entries;
  }

  static int _compareStandings(
    StandingEntry a,
    StandingEntry b,
    List<MatchRecord> completedMatches,
    SportConfig sport,
  ) {
    for (final tb in sport.tiebreakers) {
      int cmp = 0;
      switch (tb) {
        case TiebreakerType.points:
          cmp = b.points.compareTo(a.points);
          break;
        case TiebreakerType.scoreDiff:
          cmp = b.scoreDiff.compareTo(a.scoreDiff);
          break;
        case TiebreakerType.scoreFor:
          cmp = b.scoreFor.compareTo(a.scoreFor);
          break;
        case TiebreakerType.wins:
          cmp = b.wins.compareTo(a.wins);
          break;
        case TiebreakerType.setsDiff:
          cmp = b.setsDiff.compareTo(a.setsDiff);
          break;
        case TiebreakerType.setsFor:
          cmp = b.setsFor.compareTo(a.setsFor);
          break;
        case TiebreakerType.buchholz:
          cmp = b.buchholz.compareTo(a.buchholz);
          break;
        case TiebreakerType.sonnebornBerger:
          cmp = b.sonnebornBerger.compareTo(a.sonnebornBerger);
          break;
        case TiebreakerType.headToHead:
          cmp = _headToHeadCompare(
            a.participant.id,
            b.participant.id,
            completedMatches,
          );
          break;
      }
      if (cmp != 0) return cmp;
    }
    return a.participant.seed.compareTo(b.participant.seed);
  }

  static int _headToHeadCompare(
    String idA,
    String idB,
    List<MatchRecord> completedMatches,
  ) {
    var scoreA = 0;
    var scoreB = 0;
    var diffA = 0.0;
    var diffB = 0.0;
    for (final m in completedMatches) {
      if (m.isBye) continue;
      final isAB = m.homeId == idA && m.awayId == idB;
      final isBA = m.homeId == idB && m.awayId == idA;
      if (!isAB && !isBA) continue;
      if (m.winnerId == idA) scoreA += 2;
      if (m.winnerId == idB) scoreB += 2;
      if (m.isDraw) {
        scoreA += 1;
        scoreB += 1;
      }
      final h = m.homeScore ?? 0;
      final a = m.awayScore ?? 0;
      if (isAB) {
        diffA += (h - a);
        diffB += (a - h);
      } else {
        diffB += (h - a);
        diffA += (a - h);
      }
    }
    final ptsCmp = scoreB.compareTo(scoreA);
    if (ptsCmp != 0) return ptsCmp;
    return diffB.compareTo(diffA);
  }

  /// Returns champion participant if tournament is decided.
  static Participant? detectChampion(Tournament tournament) {
    switch (tournament.format) {
      case TournamentFormat.singleElimination:
      case TournamentFormat.groupsAndPlayoffs:
        final winnersMatches = tournament.matches
            .where((m) => m.stage == MatchStage.winners)
            .toList();
        if (winnersMatches.isEmpty) return null;
        final maxRound = winnersMatches.fold<int>(0, (p, m) => max(p, m.round));
        final finals = winnersMatches.where((m) => m.round == maxRound).toList();
        if (finals.length == 1 && finals.first.isCompleted) {
          return tournament.participantById(finals.first.winnerId);
        }
        return null;
      case TournamentFormat.doubleElimination:
        final gf2 = tournament.matches
            .where((m) => m.stage == MatchStage.grandFinalReset)
            .toList();
        if (gf2.isNotEmpty && gf2.first.isCompleted && gf2.first.winnerId != null) {
          return tournament.participantById(gf2.first.winnerId);
        }
        final gf1 = tournament.matches
            .where((m) => m.stage == MatchStage.grandFinal)
            .toList();
        if (gf1.isNotEmpty && gf1.first.isCompleted) {
          // If GF2 exists and isn't a BYE and isn't completed, champion isn't decided yet
          if (gf2.isNotEmpty && !gf2.first.isBye && !gf2.first.isCompleted) {
            return null;
          }
          return tournament.participantById(gf1.first.winnerId);
        }
        return null;
      case TournamentFormat.league:
        if (tournament.matches.isEmpty) return null;
        if (tournament.matches.every((m) => m.isCompleted)) {
          final standings = calculateStandings(
            participants: tournament.participants,
            matches: tournament.matches,
            sport: tournament.sport,
          );
          return standings.isNotEmpty ? standings.first.participant : null;
        }
        return null;
      case TournamentFormat.swiss:
        final maxRound =
            tournament.matches.fold<int>(0, (p, m) => max(p, m.round));
        if (maxRound >= tournament.formatConfig.swissRounds &&
            tournament.matches.every((m) => m.isCompleted)) {
          final standings = calculateStandings(
            participants: tournament.participants,
            matches: tournament.matches,
            sport: tournament.sport,
          );
          return standings.isNotEmpty ? standings.first.participant : null;
        }
        return null;
    }
  }

  static int _nextPowerOfTwo(int n) {
    var p = 1;
    while (p < n) {
      p *= 2;
    }
    return p;
  }

  /// Standard tournament bracket seeding so 1 plays B, 2 plays B-1, and 1 & 2 only meet in the final.
  static List<int> _buildSeededBracketOrder(int bracketSize) {
    var order = <int>[0, 1];
    while (order.length < bracketSize) {
      final nextSize = order.length * 2;
      final next = <int>[];
      for (final s in order) {
        next.add(s);
        next.add(nextSize - 1 - s);
      }
      order = next;
    }
    return order;
  }

  static String _knockoutRoundLabel({required int roundsRemaining}) {
    switch (roundsRemaining) {
      case 0:
        return 'Final';
      case 1:
        return 'Semifinales';
      case 2:
        return 'Cuartos de Final';
      case 3:
        return 'Octavos de Final';
      case 4:
        return 'Dieciseisavos';
      default:
        return 'Ronda';
    }
  }
}

class _MutableStanding {
  final Participant participant;
  int played = 0;
  int wins = 0;
  int draws = 0;
  int losses = 0;
  double points = 0;
  double scoreFor = 0;
  double scoreAgainst = 0;
  int setsFor = 0;
  int setsAgainst = 0;
  double buchholz = 0;
  double sonnebornBerger = 0;
  final List<(String, double)> opponentOutcomes = [];

  _MutableStanding(this.participant);

  StandingEntry toEntry() => StandingEntry(
        participant: participant,
        played: played,
        wins: wins,
        draws: draws,
        losses: losses,
        points: points,
        scoreFor: scoreFor,
        scoreAgainst: scoreAgainst,
        setsFor: setsFor,
        setsAgainst: setsAgainst,
        buchholz: buchholz,
        sonnebornBerger: sonnebornBerger,
      );
}

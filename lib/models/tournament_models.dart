import 'package:flutter/material.dart';
import 'sport_config.dart';

/// Supported tournament & league formats.
enum TournamentFormat {
  league,
  singleElimination,
  doubleElimination,
  groupsAndPlayoffs,
  swiss,
}

extension TournamentFormatExt on TournamentFormat {
  String get label {
    switch (this) {
      case TournamentFormat.league:
        return 'Liga (Todos contra todos)';
      case TournamentFormat.singleElimination:
        return 'Eliminación Directa';
      case TournamentFormat.doubleElimination:
        return 'Doble Eliminación';
      case TournamentFormat.groupsAndPlayoffs:
        return 'Grupos + Eliminatorias';
      case TournamentFormat.swiss:
        return 'Sistema Suizo';
    }
  }

  String get shortLabel {
    switch (this) {
      case TournamentFormat.league:
        return 'Liga';
      case TournamentFormat.singleElimination:
        return 'Eliminación';
      case TournamentFormat.doubleElimination:
        return 'Doble Elim.';
      case TournamentFormat.groupsAndPlayoffs:
        return 'Grupos + Playoffs';
      case TournamentFormat.swiss:
        return 'Suizo';
    }
  }

  String get description {
    switch (this) {
      case TournamentFormat.league:
        return 'Todos juegan contra todos en 1 o más vueltas. Gana quien sume más puntos.';
      case TournamentFormat.singleElimination:
        return 'Llave directa (octavos, cuartos, semis, final). Quien pierde queda eliminado.';
      case TournamentFormat.doubleElimination:
        return 'Cuadro de ganadores y de perdedores. Hay segunda oportunidad antes de quedar fuera.';
      case TournamentFormat.groupsAndPlayoffs:
        return 'Estilo Mundial/Champions: fase de grupos por puntos y luego cruces eliminatorios.';
      case TournamentFormat.swiss:
        return 'Rondas dinámicas emparejando rivales con puntuación similar sin repetir partidos. Ideal para ajedrez o torneos grandes.';
    }
  }
}

/// How participants are ordered when generating fixtures or brackets.
enum SeedingMode {
  ordered,
  random,
  snake,
}

extension SeedingModeExt on SeedingMode {
  String get label {
    switch (this) {
      case SeedingMode.ordered:
        return 'Por orden / Cabezas de serie';
      case SeedingMode.random:
        return 'Sorteo aleatorio';
      case SeedingMode.snake:
        return 'Serpenteante (equilibrado)';
    }
  }
}

/// Format-specific configurable options.
class TournamentFormatConfig {
  final int leagueRounds; // 1 = ida, 2 = ida y vuelta
  final bool thirdPlaceMatch; // Single elimination & groups playoffs
  final bool twoLeggedKnockout; // Ida y vuelta en eliminatorias (excepto final)
  final bool grandFinalReset; // Double elim: bracket reset if losers champ wins GF1
  final int groupCount; // Groups + playoffs
  final int advancePerGroup; // Top N per group
  final int swissRounds; // Total rounds for Swiss
  final SeedingMode seedingMode;

  const TournamentFormatConfig({
    this.leagueRounds = 1,
    this.thirdPlaceMatch = true,
    this.twoLeggedKnockout = false,
    this.grandFinalReset = true,
    this.groupCount = 2,
    this.advancePerGroup = 2,
    this.swissRounds = 4,
    this.seedingMode = SeedingMode.random,
  });

  TournamentFormatConfig copyWith({
    int? leagueRounds,
    bool? thirdPlaceMatch,
    bool? twoLeggedKnockout,
    bool? grandFinalReset,
    int? groupCount,
    int? advancePerGroup,
    int? swissRounds,
    SeedingMode? seedingMode,
  }) {
    return TournamentFormatConfig(
      leagueRounds: leagueRounds ?? this.leagueRounds,
      thirdPlaceMatch: thirdPlaceMatch ?? this.thirdPlaceMatch,
      twoLeggedKnockout: twoLeggedKnockout ?? this.twoLeggedKnockout,
      grandFinalReset: grandFinalReset ?? this.grandFinalReset,
      groupCount: groupCount ?? this.groupCount,
      advancePerGroup: advancePerGroup ?? this.advancePerGroup,
      swissRounds: swissRounds ?? this.swissRounds,
      seedingMode: seedingMode ?? this.seedingMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'leagueRounds': leagueRounds,
        'thirdPlaceMatch': thirdPlaceMatch,
        'twoLeggedKnockout': twoLeggedKnockout,
        'grandFinalReset': grandFinalReset,
        'groupCount': groupCount,
        'advancePerGroup': advancePerGroup,
        'swissRounds': swissRounds,
        'seedingMode': seedingMode.name,
      };

  factory TournamentFormatConfig.fromJson(Map<String, dynamic> json) {
    return TournamentFormatConfig(
      leagueRounds: json['leagueRounds'] as int? ?? 1,
      thirdPlaceMatch: json['thirdPlaceMatch'] as bool? ?? true,
      twoLeggedKnockout: json['twoLeggedKnockout'] as bool? ?? false,
      grandFinalReset: json['grandFinalReset'] as bool? ?? true,
      groupCount: json['groupCount'] as int? ?? 2,
      advancePerGroup: json['advancePerGroup'] as int? ?? 2,
      swissRounds: json['swissRounds'] as int? ?? 4,
      seedingMode: SeedingMode.values.firstWhere(
        (e) => e.name == json['seedingMode'],
        orElse: () => SeedingMode.random,
      ),
    );
  }
}

class Participant {
  static const List<int> defaultPalette = [
    0xFF10B981, // Emerald
    0xFF38BDF8, // Cyan
    0xFFF59E0B, // Amber
    0xFFEC4899, // Pink
    0xFF8B5CF6, // Violet
    0xFFF97316, // Orange
    0xFF14B8A6, // Teal
    0xFFEF4444, // Red
    0xFF6366F1, // Indigo
    0xFF84CC16, // Lime
  ];

  final String id;
  final String name;
  final int seed;
  final String? groupId;
  final String? tag;
  final int? colorValue;
  final bool isDropped;

  const Participant({
    required this.id,
    required this.name,
    required this.seed,
    this.groupId,
    this.tag,
    this.colorValue,
    this.isDropped = false,
  });

  Color get color =>
      Color(colorValue ?? defaultPalette[(seed - 1).abs() % defaultPalette.length]);

  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return words.first.substring(0, words.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }

  Participant copyWith({
    String? id,
    String? name,
    int? seed,
    String? groupId,
    String? tag,
    int? colorValue,
    bool? isDropped,
  }) {
    return Participant(
      id: id ?? this.id,
      name: name ?? this.name,
      seed: seed ?? this.seed,
      groupId: groupId ?? this.groupId,
      tag: tag ?? this.tag,
      colorValue: colorValue ?? this.colorValue,
      isDropped: isDropped ?? this.isDropped,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'seed': seed,
        'groupId': groupId,
        'tag': tag,
        'colorValue': colorValue,
        'isDropped': isDropped,
      };

  factory Participant.fromJson(Map<String, dynamic> json) {
    return Participant(
      id: json['id'] as String,
      name: json['name'] as String,
      seed: json['seed'] as int? ?? 1,
      groupId: json['groupId'] as String?,
      tag: json['tag'] as String?,
      colorValue: json['colorValue'] as int?,
      isDropped: json['isDropped'] as bool? ?? false,
    );
  }
}

class ScorerEntry {
  final String playerName;
  final String participantId;
  final int count;

  const ScorerEntry({
    required this.playerName,
    required this.participantId,
    this.count = 1,
  });

  Map<String, dynamic> toJson() => {
        'playerName': playerName,
        'participantId': participantId,
        'count': count,
      };

  factory ScorerEntry.fromJson(Map<String, dynamic> json) => ScorerEntry(
        playerName: json['playerName'] as String? ?? '',
        participantId: json['participantId'] as String? ?? '',
        count: json['count'] as int? ?? 1,
      );
}

class SetScore {
  final int home;
  final int away;

  const SetScore({required this.home, required this.away});

  Map<String, dynamic> toJson() => {'home': home, 'away': away};

  factory SetScore.fromJson(Map<String, dynamic> json) => SetScore(
        home: json['home'] as int? ?? 0,
        away: json['away'] as int? ?? 0,
      );
}

/// Which stage/bracket a match belongs to.
enum MatchStage {
  league,
  group,
  winners,
  losers,
  thirdPlace,
  grandFinal,
  grandFinalReset,
  swiss,
}

class MatchRecord {
  final String id;
  final MatchStage stage;
  final int round;
  final int orderInRound;
  final String? groupId;
  final String? roundLabel;
  final String? homeId;
  final String? awayId;
  final double? homeScore;
  final double? awayScore;
  final List<SetScore> sets;
  final bool isCompleted;
  final bool isBye;
  final bool isDraw;
  final bool isWalkover;
  final String? winnerId;
  final String? notes;
  final DateTime? scheduledAt;
  final String? venue;
  final DateTime? secondLegScheduledAt;
  final String? secondLegVenue;
  final int? reminderMinutesOverride;
  final List<ScorerEntry> scorers;

  // Bracket progression links
  final String? nextWinMatchId;
  final bool nextWinAsHome;
  final String? nextLoseMatchId;
  final bool nextLoseAsHome;

  // Optional leg info for two-legged ties
  final int leg; // 1 or 2
  final bool isTwoLegged;

  const MatchRecord({
    required this.id,
    required this.stage,
    required this.round,
    required this.orderInRound,
    this.groupId,
    this.roundLabel,
    this.homeId,
    this.awayId,
    this.homeScore,
    this.awayScore,
    this.sets = const [],
    this.isCompleted = false,
    this.isBye = false,
    this.isDraw = false,
    this.isWalkover = false,
    this.winnerId,
    this.notes,
    this.scheduledAt,
    this.venue,
    this.secondLegScheduledAt,
    this.secondLegVenue,
    this.reminderMinutesOverride,
    this.scorers = const [],
    this.nextWinMatchId,
    this.nextWinAsHome = true,
    this.nextLoseMatchId,
    this.nextLoseAsHome = true,
    this.leg = 1,
    this.isTwoLegged = false,
  });

  bool get isPlayable => homeId != null && awayId != null && !isBye;
  bool get hasFirstLegOnly => isTwoLegged && !isCompleted && sets.length == 1;

  MatchRecord copyWith({
    String? id,
    MatchStage? stage,
    int? round,
    int? orderInRound,
    String? groupId,
    String? roundLabel,
    Object? homeId = _sentinel,
    Object? awayId = _sentinel,
    Object? homeScore = _sentinel,
    Object? awayScore = _sentinel,
    List<SetScore>? sets,
    bool? isCompleted,
    bool? isBye,
    bool? isDraw,
    bool? isWalkover,
    Object? winnerId = _sentinel,
    Object? notes = _sentinel,
    Object? scheduledAt = _sentinel,
    Object? venue = _sentinel,
    Object? secondLegScheduledAt = _sentinel,
    Object? secondLegVenue = _sentinel,
    Object? reminderMinutesOverride = _sentinel,
    List<ScorerEntry>? scorers,
    String? nextWinMatchId,
    bool? nextWinAsHome,
    String? nextLoseMatchId,
    bool? nextLoseAsHome,
    int? leg,
    bool? isTwoLegged,
  }) {
    return MatchRecord(
      id: id ?? this.id,
      stage: stage ?? this.stage,
      round: round ?? this.round,
      orderInRound: orderInRound ?? this.orderInRound,
      groupId: groupId ?? this.groupId,
      roundLabel: roundLabel ?? this.roundLabel,
      homeId: homeId == _sentinel ? this.homeId : homeId as String?,
      awayId: awayId == _sentinel ? this.awayId : awayId as String?,
      homeScore: homeScore == _sentinel ? this.homeScore : homeScore as double?,
      awayScore: awayScore == _sentinel ? this.awayScore : awayScore as double?,
      sets: sets ?? this.sets,
      isCompleted: isCompleted ?? this.isCompleted,
      isBye: isBye ?? this.isBye,
      isDraw: isDraw ?? this.isDraw,
      isWalkover: isWalkover ?? this.isWalkover,
      winnerId: winnerId == _sentinel ? this.winnerId : winnerId as String?,
      notes: notes == _sentinel ? this.notes : notes as String?,
      scheduledAt: scheduledAt == _sentinel
          ? this.scheduledAt
          : scheduledAt as DateTime?,
      venue: venue == _sentinel ? this.venue : venue as String?,
      secondLegScheduledAt: secondLegScheduledAt == _sentinel
          ? this.secondLegScheduledAt
          : secondLegScheduledAt as DateTime?,
      secondLegVenue: secondLegVenue == _sentinel
          ? this.secondLegVenue
          : secondLegVenue as String?,
      reminderMinutesOverride: reminderMinutesOverride == _sentinel
          ? this.reminderMinutesOverride
          : reminderMinutesOverride as int?,
      scorers: scorers ?? this.scorers,
      nextWinMatchId: nextWinMatchId ?? this.nextWinMatchId,
      nextWinAsHome: nextWinAsHome ?? this.nextWinAsHome,
      nextLoseMatchId: nextLoseMatchId ?? this.nextLoseMatchId,
      nextLoseAsHome: nextLoseAsHome ?? this.nextLoseAsHome,
      leg: leg ?? this.leg,
      isTwoLegged: isTwoLegged ?? this.isTwoLegged,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'stage': stage.name,
        'round': round,
        'orderInRound': orderInRound,
        'groupId': groupId,
        'roundLabel': roundLabel,
        'homeId': homeId,
        'awayId': awayId,
        'homeScore': homeScore,
        'awayScore': awayScore,
        'sets': sets.map((s) => s.toJson()).toList(),
        'isCompleted': isCompleted,
        'isBye': isBye,
        'isDraw': isDraw,
        'isWalkover': isWalkover,
        'winnerId': winnerId,
        'notes': notes,
        'scheduledAt': scheduledAt?.toIso8601String(),
        'venue': venue,
        'secondLegScheduledAt': secondLegScheduledAt?.toIso8601String(),
        'secondLegVenue': secondLegVenue,
        'reminderMinutesOverride': reminderMinutesOverride,
        'scorers': scorers.map((s) => s.toJson()).toList(),
        'nextWinMatchId': nextWinMatchId,
        'nextWinAsHome': nextWinAsHome,
        'nextLoseMatchId': nextLoseMatchId,
        'nextLoseAsHome': nextLoseAsHome,
        'leg': leg,
        'isTwoLegged': isTwoLegged,
      };

  factory MatchRecord.fromJson(Map<String, dynamic> json) {
    return MatchRecord(
      id: json['id'] as String,
      stage: MatchStage.values.firstWhere(
        (e) => e.name == json['stage'],
        orElse: () => MatchStage.league,
      ),
      round: json['round'] as int? ?? 1,
      orderInRound: json['orderInRound'] as int? ?? 0,
      groupId: json['groupId'] as String?,
      roundLabel: json['roundLabel'] as String?,
      homeId: json['homeId'] as String?,
      awayId: json['awayId'] as String?,
      homeScore: (json['homeScore'] as num?)?.toDouble(),
      awayScore: (json['awayScore'] as num?)?.toDouble(),
      sets: (json['sets'] as List<dynamic>?)
              ?.map((s) => SetScore.fromJson(s as Map<String, dynamic>))
              .toList() ??
          const [],
      isCompleted: json['isCompleted'] as bool? ?? false,
      isBye: json['isBye'] as bool? ?? false,
      isDraw: json['isDraw'] as bool? ?? false,
      isWalkover: json['isWalkover'] as bool? ?? false,
      winnerId: json['winnerId'] as String?,
      notes: json['notes'] as String?,
      scheduledAt: json['scheduledAt'] != null
          ? DateTime.tryParse(json['scheduledAt'] as String)
          : null,
      venue: json['venue'] as String?,
      secondLegScheduledAt: json['secondLegScheduledAt'] != null
          ? DateTime.tryParse(json['secondLegScheduledAt'] as String)
          : null,
      secondLegVenue: json['secondLegVenue'] as String?,
      reminderMinutesOverride: json['reminderMinutesOverride'] as int?,
      scorers: (json['scorers'] as List<dynamic>? ?? const [])
          .map((e) => ScorerEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      nextWinMatchId: json['nextWinMatchId'] as String?,
      nextWinAsHome: json['nextWinAsHome'] as bool? ?? true,
      nextLoseMatchId: json['nextLoseMatchId'] as String?,
      nextLoseAsHome: json['nextLoseAsHome'] as bool? ?? true,
      leg: json['leg'] as int? ?? 1,
      isTwoLegged: json['isTwoLegged'] as bool? ?? false,
    );
  }
}

const Object _sentinel = Object();

class StandingEntry {
  final Participant participant;
  final int played;
  final int wins;
  final int draws;
  final int losses;
  final double points;
  final double scoreFor;
  final double scoreAgainst;
  final int setsFor;
  final int setsAgainst;
  final double buchholz;
  final double sonnebornBerger;
  final List<String> recentForm; // e.g. ['W', 'D', 'L']

  const StandingEntry({
    required this.participant,
    required this.played,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.points,
    required this.scoreFor,
    required this.scoreAgainst,
    required this.setsFor,
    required this.setsAgainst,
    this.buchholz = 0,
    this.sonnebornBerger = 0,
    this.recentForm = const [],
  });

  double get scoreDiff => scoreFor - scoreAgainst;
  int get setsDiff => setsFor - setsAgainst;
}

/// Metadata for local & Supabase cloud sync without coupling local storage.
class CloudSyncMetadata {
  final bool onlineSyncEnabled;
  final String? cloudTournamentId;
  final bool isCreator;
  final String? creatorToken;
  final String? organizerPin;
  final bool hasRemotePin;
  final DateTime? lastSyncedAt;
  final bool pendingCloudSync;
  final String syncMode; // 'local_only' | 'online_creator' | 'online_follower' | 'online_organizer_pin'

  const CloudSyncMetadata({
    this.onlineSyncEnabled = false,
    this.cloudTournamentId,
    this.isCreator = true,
    this.creatorToken,
    this.organizerPin,
    this.hasRemotePin = false,
    this.lastSyncedAt,
    this.pendingCloudSync = false,
    this.syncMode = 'local_only',
  });

  CloudSyncMetadata copyWith({
    bool? onlineSyncEnabled,
    String? cloudTournamentId,
    bool? isCreator,
    String? creatorToken,
    String? organizerPin,
    bool clearOrganizerPin = false,
    bool? hasRemotePin,
    DateTime? lastSyncedAt,
    bool? pendingCloudSync,
    String? syncMode,
  }) {
    return CloudSyncMetadata(
      onlineSyncEnabled: onlineSyncEnabled ?? this.onlineSyncEnabled,
      cloudTournamentId: cloudTournamentId ?? this.cloudTournamentId,
      isCreator: isCreator ?? this.isCreator,
      creatorToken: creatorToken ?? this.creatorToken,
      organizerPin: clearOrganizerPin
          ? null
          : (organizerPin ?? this.organizerPin),
      hasRemotePin: hasRemotePin ?? this.hasRemotePin,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      pendingCloudSync: pendingCloudSync ?? this.pendingCloudSync,
      syncMode: syncMode ?? this.syncMode,
    );
  }

  /// Strips private organizer credentials before exporting/sharing with others.
  CloudSyncMetadata forPublicSharing() {
    return CloudSyncMetadata(
      onlineSyncEnabled: onlineSyncEnabled,
      cloudTournamentId: cloudTournamentId,
      isCreator: false,
      creatorToken: null,
      organizerPin: null,
      hasRemotePin: hasRemotePin || (organizerPin?.isNotEmpty ?? false),
      lastSyncedAt: lastSyncedAt,
      pendingCloudSync: false,
      syncMode: onlineSyncEnabled ? 'online_follower' : syncMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'onlineSyncEnabled': onlineSyncEnabled,
        'cloudTournamentId': cloudTournamentId,
        'isCreator': isCreator,
        'creatorToken': creatorToken,
        'organizerPin': organizerPin,
        'hasRemotePin': hasRemotePin,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'pendingCloudSync': pendingCloudSync,
        'syncMode': syncMode,
      };

  factory CloudSyncMetadata.fromJson(Map<String, dynamic> json) {
    return CloudSyncMetadata(
      onlineSyncEnabled: json['onlineSyncEnabled'] as bool? ?? false,
      cloudTournamentId: json['cloudTournamentId'] as String?,
      isCreator: json['isCreator'] as bool? ?? true,
      creatorToken: json['creatorToken'] as String?,
      organizerPin: json['organizerPin'] as String?,
      hasRemotePin: json['hasRemotePin'] as bool? ?? false,
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.tryParse(json['lastSyncedAt'] as String)
          : null,
      pendingCloudSync: json['pendingCloudSync'] as bool? ?? false,
      syncMode: json['syncMode'] as String? ?? 'local_only',
    );
  }
}

class Tournament {
  final String id;
  final String shareCode;
  final String name;
  final String? description;
  final bool isTeamMode;
  final SportConfig sport;
  final TournamentFormat format;
  final TournamentFormatConfig formatConfig;
  final List<Participant> participants;
  final List<MatchRecord> matches;
  final bool playoffsGenerated;
  final DateTime createdAt;
  final DateTime updatedAt;
  final CloudSyncMetadata cloudSync;

  const Tournament({
    required this.id,
    required this.shareCode,
    required this.name,
    this.description,
    this.isTeamMode = true,
    required this.sport,
    required this.format,
    required this.formatConfig,
    required this.participants,
    required this.matches,
    this.playoffsGenerated = false,
    required this.createdAt,
    required this.updatedAt,
    this.cloudSync = const CloudSyncMetadata(),
  });

  /// True when connected to online sync as a spectator/follower (only creator can publish results).
  bool get isOnlineReadOnly =>
      cloudSync.onlineSyncEnabled && !cloudSync.isCreator;

  int get totalPlayableMatches =>
      matches.where((m) => !m.isBye).length;

  int get completedPlayableMatches =>
      matches.where((m) => !m.isBye && m.isCompleted).length;

  double get progress => totalPlayableMatches == 0
      ? 0
      : completedPlayableMatches / totalPlayableMatches;

  Participant? participantById(String? id) {
    if (id == null) return null;
    for (final p in participants) {
      if (p.id == id) return p;
    }
    return null;
  }

  Tournament copyWith({
    String? id,
    String? shareCode,
    String? name,
    String? description,
    bool? isTeamMode,
    SportConfig? sport,
    TournamentFormat? format,
    TournamentFormatConfig? formatConfig,
    List<Participant>? participants,
    List<MatchRecord>? matches,
    bool? playoffsGenerated,
    DateTime? createdAt,
    DateTime? updatedAt,
    CloudSyncMetadata? cloudSync,
  }) {
    return Tournament(
      id: id ?? this.id,
      shareCode: shareCode ?? this.shareCode,
      name: name ?? this.name,
      description: description ?? this.description,
      isTeamMode: isTeamMode ?? this.isTeamMode,
      sport: sport ?? this.sport,
      format: format ?? this.format,
      formatConfig: formatConfig ?? this.formatConfig,
      participants: participants ?? this.participants,
      matches: matches ?? this.matches,
      playoffsGenerated: playoffsGenerated ?? this.playoffsGenerated,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      cloudSync: cloudSync ?? this.cloudSync,
    );
  }

  /// Returns a sanitized copy safe for public sharing (removes private creatorToken).
  Tournament toPublicShareCopy() {
    return copyWith(cloudSync: cloudSync.forPublicSharing());
  }

  static String deriveFallbackCode(String id) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final chars = List<String>.generate(6, (i) {
      final idx = (hash >> (i * 4)) % alphabet.length;
      return alphabet[idx];
    });
    return 'TF-${chars.sublist(0, 3).join()}-${chars.sublist(3).join()}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shareCode': shareCode,
        'name': name,
        'description': description,
        'isTeamMode': isTeamMode,
        'sport': sport.toJson(),
        'format': format.name,
        'formatConfig': formatConfig.toJson(),
        'participants': participants.map((p) => p.toJson()).toList(),
        'matches': matches.map((m) => m.toJson()).toList(),
        'playoffsGenerated': playoffsGenerated,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'cloudSync': cloudSync.toJson(),
      };

  factory Tournament.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final rawCode = json['shareCode'] as String?;
    return Tournament(
      id: id,
      shareCode: (rawCode != null && rawCode.trim().isNotEmpty)
          ? rawCode
          : deriveFallbackCode(id),
      name: json['name'] as String,
      description: json['description'] as String?,
      isTeamMode: json['isTeamMode'] as bool? ?? true,
      sport: SportConfig.fromJson(json['sport'] as Map<String, dynamic>),
      format: TournamentFormat.values.firstWhere(
        (e) => e.name == json['format'],
        orElse: () => TournamentFormat.league,
      ),
      formatConfig: TournamentFormatConfig.fromJson(
        json['formatConfig'] as Map<String, dynamic>? ?? const {},
      ),
      participants: (json['participants'] as List<dynamic>? ?? const [])
          .map((p) => Participant.fromJson(p as Map<String, dynamic>))
          .toList(),
      matches: (json['matches'] as List<dynamic>? ?? const [])
          .map((m) => MatchRecord.fromJson(m as Map<String, dynamic>))
          .toList(),
      playoffsGenerated: json['playoffsGenerated'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      cloudSync: json['cloudSync'] != null
          ? CloudSyncMetadata.fromJson(
              json['cloudSync'] as Map<String, dynamic>,
            )
          : const CloudSyncMetadata(),
    );
  }
}

/// Custom portable `.torneo` file envelope for sharing via WhatsApp, LAN, etc.
class TorneoPackage {
  static const String currentMagic = 'TORNEO_FORGE_PKG';
  static const int currentSchemaVersion = 1;

  final String magic;
  final int schemaVersion;
  final DateTime exportedAt;
  final Tournament tournament;

  const TorneoPackage({
    this.magic = currentMagic,
    this.schemaVersion = currentSchemaVersion,
    required this.exportedAt,
    required this.tournament,
  });

  Map<String, dynamic> toJson() => {
        'magic': magic,
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'tournament': tournament.toJson(),
      };

  factory TorneoPackage.fromJson(Map<String, dynamic> json) {
    if (json['magic'] == currentMagic && json['tournament'] != null) {
      return TorneoPackage(
        magic: json['magic'] as String,
        schemaVersion: json['schemaVersion'] as int? ?? 1,
        exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? '') ??
            DateTime.now(),
        tournament:
            Tournament.fromJson(json['tournament'] as Map<String, dynamic>),
      );
    }
    // Also support raw Tournament JSON as fallback
    return TorneoPackage(
      exportedAt: DateTime.now(),
      tournament: Tournament.fromJson(json),
    );
  }
}

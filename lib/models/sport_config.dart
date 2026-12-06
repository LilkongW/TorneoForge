import 'package:flutter/material.dart';

/// How match scores are entered and interpreted.
enum ScoreInputMode {
  /// Standard numeric score (goals, points, runs, rounds).
  numeric,

  /// Best-of-N sets with individual set scores (tennis, padel, volleyball, ping-pong).
  sets,

  /// Classic board-game outcome buttons: 1-0, 1/2-1/2, 0-1 (chess, checkers).
  chessOutcome,
}

/// Tiebreaker criteria evaluated in order when standings points are tied.
enum TiebreakerType {
  points,
  scoreDiff,
  scoreFor,
  wins,
  setsDiff,
  setsFor,
  headToHead,
  buchholz,
  sonnebornBerger,
}

extension TiebreakerTypeExt on TiebreakerType {
  String get label {
    switch (this) {
      case TiebreakerType.points:
        return 'Puntos';
      case TiebreakerType.scoreDiff:
        return 'Diferencia de tanteo';
      case TiebreakerType.scoreFor:
        return 'Tanteo a favor';
      case TiebreakerType.wins:
        return 'Victorias';
      case TiebreakerType.setsDiff:
        return 'Diferencia de sets';
      case TiebreakerType.setsFor:
        return 'Sets a favor';
      case TiebreakerType.headToHead:
        return 'Enfrentamiento directo';
      case TiebreakerType.buchholz:
        return 'Buchholz (rivales)';
      case TiebreakerType.sonnebornBerger:
        return 'Sonneborn-Berger';
    }
  }

  String get shortCode {
    switch (this) {
      case TiebreakerType.points:
        return 'PTS';
      case TiebreakerType.scoreDiff:
        return 'DIF';
      case TiebreakerType.scoreFor:
        return 'GF/PF';
      case TiebreakerType.wins:
        return 'PG';
      case TiebreakerType.setsDiff:
        return 'DS';
      case TiebreakerType.setsFor:
        return 'SF';
      case TiebreakerType.headToHead:
        return 'H2H';
      case TiebreakerType.buchholz:
        return 'BHZ';
      case TiebreakerType.sonnebornBerger:
        return 'SB';
    }
  }
}

/// Full configurable ruleset for any sport or game.
class SportConfig {
  final String id;
  final String name;
  final String scoreUnitLabel;
  final String iconKey;
  final int accentColorValue;
  final ScoreInputMode scoreInputMode;
  final bool allowDraws;
  final double winPoints;
  final double drawPoints;
  final double lossPoints;
  final int bestOfSets;
  final List<TiebreakerType> tiebreakers;
  final bool isCustom;

  const SportConfig({
    required this.id,
    required this.name,
    required this.scoreUnitLabel,
    required this.iconKey,
    required this.accentColorValue,
    required this.scoreInputMode,
    required this.allowDraws,
    required this.winPoints,
    required this.drawPoints,
    required this.lossPoints,
    this.bestOfSets = 3,
    required this.tiebreakers,
    this.isCustom = false,
  });

  Color get accentColor => Color(accentColorValue);

  IconData get icon {
    switch (iconKey) {
      case 'soccer':
        return Icons.sports_soccer;
      case 'basketball':
        return Icons.sports_basketball;
      case 'tennis':
        return Icons.sports_tennis;
      case 'volleyball':
        return Icons.sports_volleyball;
      case 'chess':
        return Icons.extension;
      case 'esports':
        return Icons.sports_esports;
      case 'pingpong':
        return Icons.sports_cricket;
      default:
        return Icons.emoji_events;
    }
  }

  SportConfig copyWith({
    String? id,
    String? name,
    String? scoreUnitLabel,
    String? iconKey,
    int? accentColorValue,
    ScoreInputMode? scoreInputMode,
    bool? allowDraws,
    double? winPoints,
    double? drawPoints,
    double? lossPoints,
    int? bestOfSets,
    List<TiebreakerType>? tiebreakers,
    bool? isCustom,
  }) {
    return SportConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      scoreUnitLabel: scoreUnitLabel ?? this.scoreUnitLabel,
      iconKey: iconKey ?? this.iconKey,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      scoreInputMode: scoreInputMode ?? this.scoreInputMode,
      allowDraws: allowDraws ?? this.allowDraws,
      winPoints: winPoints ?? this.winPoints,
      drawPoints: drawPoints ?? this.drawPoints,
      lossPoints: lossPoints ?? this.lossPoints,
      bestOfSets: bestOfSets ?? this.bestOfSets,
      tiebreakers: tiebreakers ?? List<TiebreakerType>.from(this.tiebreakers),
      isCustom: isCustom ?? this.isCustom,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'scoreUnitLabel': scoreUnitLabel,
        'iconKey': iconKey,
        'accentColorValue': accentColorValue,
        'scoreInputMode': scoreInputMode.name,
        'allowDraws': allowDraws,
        'winPoints': winPoints,
        'drawPoints': drawPoints,
        'lossPoints': lossPoints,
        'bestOfSets': bestOfSets,
        'tiebreakers': tiebreakers.map((t) => t.name).toList(),
        'isCustom': isCustom,
      };

  factory SportConfig.fromJson(Map<String, dynamic> json) {
    return SportConfig(
      id: json['id'] as String? ?? 'custom',
      name: json['name'] as String? ?? 'Deporte',
      scoreUnitLabel: json['scoreUnitLabel'] as String? ?? 'Puntos',
      iconKey: json['iconKey'] as String? ?? 'trophy',
      accentColorValue: json['accentColorValue'] as int? ?? 0xFF10B981,
      scoreInputMode: ScoreInputMode.values.firstWhere(
        (e) => e.name == json['scoreInputMode'],
        orElse: () => ScoreInputMode.numeric,
      ),
      allowDraws: json['allowDraws'] as bool? ?? true,
      winPoints: (json['winPoints'] as num?)?.toDouble() ?? 3.0,
      drawPoints: (json['drawPoints'] as num?)?.toDouble() ?? 1.0,
      lossPoints: (json['lossPoints'] as num?)?.toDouble() ?? 0.0,
      bestOfSets: json['bestOfSets'] as int? ?? 3,
      tiebreakers: (json['tiebreakers'] as List<dynamic>?)
              ?.map(
                (e) => TiebreakerType.values.firstWhere(
                  (t) => t.name == e,
                  orElse: () => TiebreakerType.scoreDiff,
                ),
              )
              .toList() ??
          const [
            TiebreakerType.points,
            TiebreakerType.scoreDiff,
            TiebreakerType.scoreFor,
          ],
      isCustom: json['isCustom'] as bool? ?? false,
    );
  }
}

/// Built-in sport presets so users can start in seconds or customize everything.
class SportPresets {
  static const List<SportConfig> all = [
    SportConfig(
      id: 'football',
      name: 'Fútbol / Futsal',
      scoreUnitLabel: 'Goles',
      iconKey: 'soccer',
      accentColorValue: 0xFF10B981,
      scoreInputMode: ScoreInputMode.numeric,
      allowDraws: true,
      winPoints: 3,
      drawPoints: 1,
      lossPoints: 0,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.scoreDiff,
        TiebreakerType.scoreFor,
        TiebreakerType.headToHead,
        TiebreakerType.wins,
      ],
    ),
    SportConfig(
      id: 'basketball',
      name: 'Básquetbol',
      scoreUnitLabel: 'Puntos',
      iconKey: 'basketball',
      accentColorValue: 0xFFF97316,
      scoreInputMode: ScoreInputMode.numeric,
      allowDraws: false,
      winPoints: 2,
      drawPoints: 0,
      lossPoints: 1,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.headToHead,
        TiebreakerType.scoreDiff,
        TiebreakerType.scoreFor,
      ],
    ),
    SportConfig(
      id: 'tennis',
      name: 'Tenis / Pádel',
      scoreUnitLabel: 'Juegos',
      iconKey: 'tennis',
      accentColorValue: 0xFF84CC16,
      scoreInputMode: ScoreInputMode.sets,
      allowDraws: false,
      winPoints: 2,
      drawPoints: 0,
      lossPoints: 0,
      bestOfSets: 3,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.setsDiff,
        TiebreakerType.scoreDiff,
        TiebreakerType.headToHead,
      ],
    ),
    SportConfig(
      id: 'volleyball',
      name: 'Vóley',
      scoreUnitLabel: 'Puntos',
      iconKey: 'volleyball',
      accentColorValue: 0xFF06B6D4,
      scoreInputMode: ScoreInputMode.sets,
      allowDraws: false,
      winPoints: 3,
      drawPoints: 0,
      lossPoints: 0,
      bestOfSets: 5,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.wins,
        TiebreakerType.setsDiff,
        TiebreakerType.scoreDiff,
      ],
    ),
    SportConfig(
      id: 'chess',
      name: 'Ajedrez',
      scoreUnitLabel: 'Pts',
      iconKey: 'chess',
      accentColorValue: 0xFFA855F7,
      scoreInputMode: ScoreInputMode.chessOutcome,
      allowDraws: true,
      winPoints: 1.0,
      drawPoints: 0.5,
      lossPoints: 0.0,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.buchholz,
        TiebreakerType.sonnebornBerger,
        TiebreakerType.wins,
        TiebreakerType.headToHead,
      ],
    ),
    SportConfig(
      id: 'pingpong',
      name: 'Tenis de Mesa',
      scoreUnitLabel: 'Puntos',
      iconKey: 'pingpong',
      accentColorValue: 0xFFEC4899,
      scoreInputMode: ScoreInputMode.sets,
      allowDraws: false,
      winPoints: 2,
      drawPoints: 0,
      lossPoints: 0,
      bestOfSets: 5,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.setsDiff,
        TiebreakerType.scoreDiff,
        TiebreakerType.headToHead,
      ],
    ),
    SportConfig(
      id: 'esports',
      name: 'eSports / Gaming',
      scoreUnitLabel: 'Mapas',
      iconKey: 'esports',
      accentColorValue: 0xFF6366F1,
      scoreInputMode: ScoreInputMode.numeric,
      allowDraws: false,
      winPoints: 3,
      drawPoints: 1,
      lossPoints: 0,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.scoreDiff,
        TiebreakerType.headToHead,
        TiebreakerType.wins,
      ],
    ),
    SportConfig(
      id: 'custom',
      name: 'Personalizado',
      scoreUnitLabel: 'Puntos',
      iconKey: 'trophy',
      accentColorValue: 0xFFEAB308,
      scoreInputMode: ScoreInputMode.numeric,
      allowDraws: true,
      winPoints: 3,
      drawPoints: 1,
      lossPoints: 0,
      tiebreakers: [
        TiebreakerType.points,
        TiebreakerType.scoreDiff,
        TiebreakerType.scoreFor,
        TiebreakerType.wins,
      ],
      isCustom: true,
    ),
  ];
}

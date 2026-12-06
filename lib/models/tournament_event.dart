enum TournamentEventType {
  newResult,
  resultUpdated,
  scheduleChanged,
  newRoundOrPlayoffs,
  championCrowned,
}

class TournamentEvent {
  final String id;
  final String tournamentId;
  final String tournamentName;
  final String shareCode;
  final TournamentEventType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  const TournamentEvent({
    required this.id,
    required this.tournamentId,
    required this.tournamentName,
    required this.shareCode,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isRead = false,
  });

  TournamentEvent copyWith({bool? isRead}) {
    return TournamentEvent(
      id: id,
      tournamentId: tournamentId,
      tournamentName: tournamentName,
      shareCode: shareCode,
      type: type,
      title: title,
      body: body,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'tournamentName': tournamentName,
        'shareCode': shareCode,
        'type': type.name,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
      };

  factory TournamentEvent.fromJson(Map<String, dynamic> json) {
    return TournamentEvent(
      id: json['id'] as String,
      tournamentId: json['tournamentId'] as String,
      tournamentName: json['tournamentName'] as String,
      shareCode: json['shareCode'] as String? ?? '',
      type: TournamentEventType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => TournamentEventType.newResult,
      ),
      title: json['title'] as String,
      body: json['body'] as String,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
    );
  }
}

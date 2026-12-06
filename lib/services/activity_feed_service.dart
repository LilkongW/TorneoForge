import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../engine/tournament_diff.dart';
import '../models/app_settings.dart';
import '../models/tournament_event.dart';
import '../models/tournament_models.dart';
import 'notification_service.dart';

/// Persists tournament change events (new results, schedule changes, new rounds,
/// champion crowned) and dispatches user notifications according to [AppSettings].
class ActivityFeedController extends ChangeNotifier {
  static const _fileName = 'activity_feed.json';
  static const _maxEvents = 100;

  List<TournamentEvent> _events = [];

  List<TournamentEvent> get events => List.unmodifiable(_events);
  int get unreadCount => _events.where((e) => !e.isRead).length;

  Future<File?> _getFeedFile() async {
    if (kIsWeb) return null;
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}${Platform.pathSeparator}$_fileName');
  }

  Future<void> load() async {
    try {
      final file = await _getFeedFile();
      if (file != null && await file.exists()) {
        final raw = await file.readAsString();
        final list = jsonDecode(raw) as List<dynamic>;
        _events = list
            .map((e) => TournamentEvent.fromJson(e as Map<String, dynamic>))
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final file = await _getFeedFile();
      if (file != null) {
        const encoder = JsonEncoder.withIndent('  ');
        await file.writeAsString(
          encoder.convert(_events.map((e) => e.toJson()).toList()),
        );
      }
    } catch (_) {}
  }

  List<TournamentEvent> filterBySettings(
    List<TournamentEvent> candidates,
    AppSettings settings,
  ) {
    return candidates.where((e) {
      switch (e.type) {
        case TournamentEventType.newResult:
        case TournamentEventType.resultUpdated:
          return settings.notifyNewResults;
        case TournamentEventType.scheduleChanged:
          return settings.notifyScheduleChanges;
        case TournamentEventType.newRoundOrPlayoffs:
        case TournamentEventType.championCrowned:
          return settings.notifyRoundAndChampion;
      }
    }).toList();
  }

  /// Diffs [previous] and [incoming], stores filtered events, and shows
  /// local notifications when [dispatchSystemNotification] is true.
  Future<List<TournamentEvent>> recordDiff({
    required Tournament previous,
    required Tournament incoming,
    required AppSettings settings,
    bool dispatchSystemNotification = true,
  }) async {
    final rawDiff = TournamentDiffEngine.diff(
      previous: previous,
      incoming: incoming,
    );
    final allowed = filterBySettings(rawDiff, settings);
    if (allowed.isEmpty) return const [];

    await addEvents(
      allowed,
      dispatchSystemNotification: dispatchSystemNotification,
    );
    return allowed;
  }

  Future<void> addEvents(
    List<TournamentEvent> newEvents, {
    bool dispatchSystemNotification = true,
  }) async {
    if (newEvents.isEmpty) return;
    _events = [...newEvents, ..._events];
    if (_events.length > _maxEvents) {
      _events = _events.sublist(0, _maxEvents);
    }
    notifyListeners();
    await _persist();

    if (dispatchSystemNotification) {
      await NotificationService.showTournamentEvents(newEvents);
    }
  }

  Future<void> markAllRead() async {
    _events = _events.map((e) => e.copyWith(isRead: true)).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> clearAll() async {
    _events = [];
    notifyListeners();
    await _persist();
  }
}

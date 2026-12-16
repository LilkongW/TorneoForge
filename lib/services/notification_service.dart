import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/app_settings.dart';
import '../models/tournament_event.dart';
import '../models/tournament_models.dart';

class NotificationService {
  static const _matchChannelId = 'torneoforge_match_reminders';
  static const _matchChannelName = 'Recordatorios de partidos';
  static const _matchChannelDesc =
      'Avisos y alarmas antes del inicio de partidos programados';

  static const _eventsChannelId = 'torneoforge_tournament_events';
  static const _eventsChannelName = 'Resultados y cambios del torneo';
  static const _eventsChannelDesc =
      'Notificaciones cuando se registran nuevos resultados, horarios, rondas o campeón';

  static const _updateChannelId = 'torneoforge_app_updates';
  static const _updateChannelName = 'Actualizaciones de TorneoForge';
  static const _updateChannelDesc =
      'Avisos cuando hay una nueva versión disponible en Google Play';

  static const _updateNotificationId = 900001;
  static const _testNotificationId = 900002;
  static const _eventSummaryNotificationId = 900003;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _initialized = true;
      return;
    }

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: initSettings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _matchChannelId,
          _matchChannelName,
          description: _matchChannelDesc,
          importance: Importance.high,
        ),
      );
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _updateChannelId,
          _updateChannelName,
          description: _updateChannelDesc,
          importance: Importance.defaultImportance,
        ),
      );
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _eventsChannelId,
          _eventsChannelName,
          description: _eventsChannelDesc,
          importance: Importance.high,
        ),
      );
    } catch (_) {
      // Safe no-op in headless/test environments
    }
    _initialized = true;
  }

  /// Requests Android 13+ notification permission (and exact alarm if available).
  static Future<bool> requestPermissions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    await initialize();
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidImpl?.requestNotificationsPermission();
      await androidImpl?.requestExactAlarmsPermission();
      return granted ?? true;
    } catch (_) {
      return false;
    }
  }

  static int matchNotificationId(String matchId) {
    // Stable positive 31-bit integer ID per match
    var hash = 0;
    for (final unit in matchId.codeUnits) {
      hash = (hash * 31 + unit) & 0x3fffffff;
    }
    return 1000 + hash;
  }

  /// Schedules (or cancels if completed/disabled/past) a local reminder for [match]
  /// (and second leg when [match.secondLegScheduledAt] is set).
  static Future<void> scheduleMatchReminder({
    required Tournament tournament,
    required MatchRecord match,
    required AppSettings settings,
  }) async {
    await initialize();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    await _scheduleSingleReminder(
      notifId: matchNotificationId(match.id),
      scheduledAt: match.scheduledAt,
      venue: match.venue,
      legPrefix: match.isTwoLegged ? 'Ida · ' : '',
      tournament: tournament,
      match: match,
      settings: settings,
    );

    await _scheduleSingleReminder(
      notifId: matchNotificationId('${match.id}_leg2'),
      scheduledAt: match.isTwoLegged ? match.secondLegScheduledAt : null,
      venue: match.secondLegVenue,
      legPrefix: 'Vuelta · ',
      tournament: tournament,
      match: match,
      settings: settings,
    );
  }

  static Future<void> _scheduleSingleReminder({
    required int notifId,
    required DateTime? scheduledAt,
    required String? venue,
    required String legPrefix,
    required Tournament tournament,
    required MatchRecord match,
    required AppSettings settings,
  }) async {
    try {
      await _plugin.cancel(id: notifId);

      if (!settings.matchRemindersEnabled ||
          scheduledAt == null ||
          match.isCompleted ||
          match.isBye) {
        return;
      }

      final minutesBefore =
          match.reminderMinutesOverride ?? settings.defaultReminderMinutes;
      if (minutesBefore < 0) return;

      final triggerLocal = scheduledAt.subtract(Duration(minutes: minutesBefore));
      final now = DateTime.now();
      if (!triggerLocal.isAfter(now)) {
        return;
      }

      final home = tournament.participantById(match.homeId)?.name ?? 'Local';
      final away =
          tournament.participantById(match.awayId)?.name ?? 'Visitante';
      final hh = scheduledAt.hour.toString().padLeft(2, '0');
      final mm = scheduledAt.minute.toString().padLeft(2, '0');
      final venueStr = (venue != null && venue.isNotEmpty) ? ' · $venue' : '';
      final leadText = formatLeadTime(minutesBefore);

      const androidDetails = AndroidNotificationDetails(
        _matchChannelId,
        _matchChannelName,
        channelDescription: _matchChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      );

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final canExact =
          await androidImpl?.canScheduleExactNotifications() ?? false;

      final tzTime = tz.TZDateTime.from(triggerLocal.toUtc(), tz.UTC);

      await _plugin.zonedSchedule(
        id: notifId,
        title: '⏰ ${legPrefix}Partido en $leadText · ${tournament.name}',
        body: '$home vs $away ($hh:$mm$venueStr)',
        scheduledDate: tzTime,
        notificationDetails:
            const NotificationDetails(android: androidDetails),
        androidScheduleMode: canExact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: tournament.id,
      );
    } catch (_) {
      // Safe no-op when plugin channels or alarm permissions are unavailable.
    }
  }

  static Future<void> syncTournamentReminders({
    required Tournament tournament,
    required AppSettings settings,
  }) async {
    for (final m in tournament.matches) {
      if (m.scheduledAt != null ||
          m.secondLegScheduledAt != null ||
          m.isCompleted) {
        await scheduleMatchReminder(
          tournament: tournament,
          match: m,
          settings: settings,
        );
      }
    }
  }

  static Future<void> cancelTournamentReminders(Tournament tournament) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await initialize();
    try {
      for (final m in tournament.matches) {
        await _plugin.cancel(id: matchNotificationId(m.id));
        await _plugin.cancel(id: matchNotificationId('${m.id}_leg2'));
      }
    } catch (_) {}
  }

  static Future<void> showTournamentEvents(List<TournamentEvent> events) async {
    if (events.isEmpty) return;
    await initialize();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    const details = AndroidNotificationDetails(
      _eventsChannelId,
      _eventsChannelName,
      channelDescription: _eventsChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
    );

    try {
      if (events.length <= 3) {
        for (final ev in events) {
          final nid = 500000 + (ev.id.hashCode & 0x0fffff);
          await _plugin.show(
            id: nid,
            title: ev.title,
            body: ev.body,
            notificationDetails: const NotificationDetails(android: details),
            payload: ev.tournamentId,
          );
        }
        return;
      }

      final first = events.first;
      await _plugin.show(
        id: _eventSummaryNotificationId,
        title: '⚡ ${events.length} novedades en ${first.tournamentName}',
        body: '${first.body} (y ${events.length - 1} cambios más)',
        notificationDetails: const NotificationDetails(android: details),
        payload: first.tournamentId,
      );
    } catch (_) {}
  }

  static Future<void> showUpdateAvailableNotification({
    required String message,
  }) async {
    await initialize();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    const details = AndroidNotificationDetails(
      _updateChannelId,
      _updateChannelName,
      channelDescription: _updateChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );

    try {
      await _plugin.show(
        id: _updateNotificationId,
        title: '🚀 Nueva versión de TorneoForge disponible',
        body: message,
        notificationDetails: const NotificationDetails(android: details),
      );
    } catch (_) {}
  }

  static Future<void> showTestNotification() async {
    await initialize();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    await requestPermissions();
    const details = AndroidNotificationDetails(
      _matchChannelId,
      _matchChannelName,
      channelDescription: _matchChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
    );

    try {
      await _plugin.show(
        id: _testNotificationId,
        title: '🏆 Recordatorios activos en TorneoForge',
        body: 'Así recibirás avisos antes de tus partidos y actualizaciones.',
        notificationDetails: const NotificationDetails(android: details),
      );
    } catch (_) {}
  }

  static String formatLeadTime(int minutes) {
    if (minutes == 0) return 'ahora';
    if (minutes < 60) return '$minutes min';
    if (minutes == 60) return '1 hora';
    if (minutes % 60 == 0) return '${minutes ~/ 60} horas';
    return '$minutes min';
  }
}

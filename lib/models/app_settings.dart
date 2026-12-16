import 'package:flutter/material.dart';
import 'sport_config.dart';
import 'tournament_models.dart';

enum AppThemePreference {
  system,
  dark,
  light,
}

extension AppThemePreferenceExt on AppThemePreference {
  String get label {
    switch (this) {
      case AppThemePreference.system:
        return 'Automático (Sistema)';
      case AppThemePreference.dark:
        return 'Oscuro';
      case AppThemePreference.light:
        return 'Claro';
    }
  }

  ThemeMode get themeMode {
    switch (this) {
      case AppThemePreference.system:
        return ThemeMode.system;
      case AppThemePreference.dark:
        return ThemeMode.dark;
      case AppThemePreference.light:
        return ThemeMode.light;
    }
  }
}

class AppSettings {
  final AppThemePreference themePreference;
  final String defaultSportId;
  final TournamentFormat defaultFormat;
  final bool defaultIsTeamMode;
  final bool defaultOnlineSync;
  final int walkoverWinScore;
  final bool checkUpdatesOnLaunch;
  final bool notifyNewAppVersion;
  final bool matchRemindersEnabled;
  final int defaultReminderMinutes;
  final bool notifyNewResults;
  final bool notifyScheduleChanges;
  final bool notifyRoundAndChampion;
  final bool hasSeenOnboarding;
  final String? localeCode; // null = system, 'es' | 'en' | 'pt'
  final String? lastSeenVersion;
  final List<SportConfig> customSports;

  const AppSettings({
    this.themePreference = AppThemePreference.dark,
    this.defaultSportId = 'football',
    this.defaultFormat = TournamentFormat.league,
    this.defaultIsTeamMode = true,
    this.defaultOnlineSync = true,
    this.walkoverWinScore = 3,
    this.checkUpdatesOnLaunch = true,
    this.notifyNewAppVersion = true,
    this.matchRemindersEnabled = true,
    this.defaultReminderMinutes = 60,
    this.notifyNewResults = true,
    this.notifyScheduleChanges = true,
    this.notifyRoundAndChampion = true,
    this.hasSeenOnboarding = false,
    this.localeCode,
    this.lastSeenVersion,
    this.customSports = const [],
  });

  AppSettings copyWith({
    AppThemePreference? themePreference,
    String? defaultSportId,
    TournamentFormat? defaultFormat,
    bool? defaultIsTeamMode,
    bool? defaultOnlineSync,
    int? walkoverWinScore,
    bool? checkUpdatesOnLaunch,
    bool? notifyNewAppVersion,
    bool? matchRemindersEnabled,
    int? defaultReminderMinutes,
    bool? notifyNewResults,
    bool? notifyScheduleChanges,
    bool? notifyRoundAndChampion,
    bool? hasSeenOnboarding,
    Object? localeCode = _sentinel,
    Object? lastSeenVersion = _sentinel,
    List<SportConfig>? customSports,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      defaultSportId: defaultSportId ?? this.defaultSportId,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      defaultIsTeamMode: defaultIsTeamMode ?? this.defaultIsTeamMode,
      defaultOnlineSync: defaultOnlineSync ?? this.defaultOnlineSync,
      walkoverWinScore: walkoverWinScore ?? this.walkoverWinScore,
      checkUpdatesOnLaunch: checkUpdatesOnLaunch ?? this.checkUpdatesOnLaunch,
      notifyNewAppVersion: notifyNewAppVersion ?? this.notifyNewAppVersion,
      matchRemindersEnabled:
          matchRemindersEnabled ?? this.matchRemindersEnabled,
      defaultReminderMinutes:
          defaultReminderMinutes ?? this.defaultReminderMinutes,
      notifyNewResults: notifyNewResults ?? this.notifyNewResults,
      notifyScheduleChanges:
          notifyScheduleChanges ?? this.notifyScheduleChanges,
      notifyRoundAndChampion:
          notifyRoundAndChampion ?? this.notifyRoundAndChampion,
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
      localeCode:
          localeCode == _sentinel ? this.localeCode : localeCode as String?,
      lastSeenVersion: lastSeenVersion == _sentinel
          ? this.lastSeenVersion
          : lastSeenVersion as String?,
      customSports: customSports ?? this.customSports,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreference': themePreference.name,
        'defaultSportId': defaultSportId,
        'defaultFormat': defaultFormat.name,
        'defaultIsTeamMode': defaultIsTeamMode,
        'defaultOnlineSync': defaultOnlineSync,
        'walkoverWinScore': walkoverWinScore,
        'checkUpdatesOnLaunch': checkUpdatesOnLaunch,
        'notifyNewAppVersion': notifyNewAppVersion,
        'matchRemindersEnabled': matchRemindersEnabled,
        'defaultReminderMinutes': defaultReminderMinutes,
        'notifyNewResults': notifyNewResults,
        'notifyScheduleChanges': notifyScheduleChanges,
        'notifyRoundAndChampion': notifyRoundAndChampion,
        'hasSeenOnboarding': hasSeenOnboarding,
        'localeCode': localeCode,
        'lastSeenVersion': lastSeenVersion,
        'customSports': customSports.map((s) => s.toJson()).toList(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      themePreference: AppThemePreference.values.firstWhere(
        (e) => e.name == json['themePreference'],
        orElse: () => AppThemePreference.dark,
      ),
      defaultSportId: json['defaultSportId'] as String? ?? 'football',
      defaultFormat: TournamentFormat.values.firstWhere(
        (e) => e.name == json['defaultFormat'],
        orElse: () => TournamentFormat.league,
      ),
      defaultIsTeamMode: json['defaultIsTeamMode'] as bool? ?? true,
      defaultOnlineSync: json['defaultOnlineSync'] as bool? ?? true,
      walkoverWinScore: json['walkoverWinScore'] as int? ?? 3,
      checkUpdatesOnLaunch: json['checkUpdatesOnLaunch'] as bool? ?? true,
      notifyNewAppVersion: json['notifyNewAppVersion'] as bool? ?? true,
      matchRemindersEnabled: json['matchRemindersEnabled'] as bool? ?? true,
      defaultReminderMinutes: json['defaultReminderMinutes'] as int? ?? 60,
      notifyNewResults: json['notifyNewResults'] as bool? ?? true,
      notifyScheduleChanges: json['notifyScheduleChanges'] as bool? ?? true,
      notifyRoundAndChampion: json['notifyRoundAndChampion'] as bool? ?? true,
      hasSeenOnboarding: json['hasSeenOnboarding'] as bool? ?? false,
      localeCode: json['localeCode'] as String?,
      lastSeenVersion: json['lastSeenVersion'] as String?,
      customSports: (json['customSports'] as List<dynamic>? ?? const [])
          .map((e) => SportConfig.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

const Object _sentinel = Object();

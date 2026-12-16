// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'TorneoForge';

  @override
  String get createTournament => 'Create Tournament';

  @override
  String get importTorneo => 'Import .torneo';

  @override
  String get searchTournamentsHint => 'Search tournament or sport...';

  @override
  String get lookupByCode => 'Find tournament by code';

  @override
  String get notificationsTooltip => 'Updates';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get emptyStateHeadline => 'Create any tournament in seconds';

  @override
  String get emptyStateBody =>
      'Soccer, Basketball, Tennis, Chess, Volleyball, eSports, or custom rules. League, Single Elimination, Double Elimination, Groups, or Swiss System.\n\nEverything saved on your phone and ready to share via .torneo, WhatsApp, or LAN.';

  @override
  String matchesCountLabel(int done, int total) {
    return '$done / $total matches';
  }

  @override
  String get roleCreator => 'Creator';

  @override
  String get roleFollower => 'Follower';

  @override
  String get teamsWord => 'teams';

  @override
  String get playersWord => 'players';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingStart => 'Get started!';

  @override
  String get onboarding1Title => 'Create any tournament in seconds';

  @override
  String get onboarding1Body =>
      'Soccer, Basketball, Tennis, Padel, Chess, eSports, or custom rules. Choose League, Single Elimination, Double Elimination, Groups + Playoffs, or Swiss System.';

  @override
  String get onboarding2Title => 'Share via .torneo, WhatsApp, or LAN';

  @override
  String get onboarding2Body =>
      'Every tournament has a unique code. Share it as a .torneo file, WhatsApp summary, or start the LAN QR server to view live on the same Wi-Fi.';

  @override
  String get onboarding3Title => 'Alarms, PNG tables, and official PDF';

  @override
  String get onboarding3Body =>
      'Schedule match times with reminders, track top scorers, and share standings or brackets as PNG images or PDF reports.';

  @override
  String get adBadge => 'AD SLOT';

  @override
  String get adRentTitle => 'Rent this ad space';

  @override
  String get adRentSubtitle =>
      'Discreet promotion for clubs, leagues, or local brands';

  @override
  String get adCloseTooltip => 'Close ad';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsThemeLabel => 'App theme';

  @override
  String get settingsThemeAuto => 'Auto';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsLanguageAuto => 'System default';

  @override
  String get settingsLanguageEs => 'Español';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsLanguagePt => 'Português';

  @override
  String get settingsCreationDefaults => 'Creation defaults';

  @override
  String get settingsDefaultSport => 'Default sport';

  @override
  String get settingsDefaultFormat => 'Default format';

  @override
  String get settingsTeamModeDefault => 'Team mode by default';

  @override
  String get settingsTeamModeSub =>
      'Disable if you usually create individual tournaments';

  @override
  String get settingsWalkoverScore => 'Walkover (W.O.) score';

  @override
  String get settingsWalkoverScoreSub =>
      'Goals/points awarded to the W.O. winner';

  @override
  String get settingsSavedSports => 'My saved sports';

  @override
  String get settingsNotificationsSection => 'Notifications & Alarms';

  @override
  String get settingsMatchReminders => 'Match reminders';

  @override
  String get settingsMatchRemindersSub =>
      'Notifies before each scheduled match start time';

  @override
  String get settingsLeadTimeLabel => 'Default reminder lead time';

  @override
  String get settingsNotifyResults => 'New results & corrections';

  @override
  String get settingsNotifyResultsSub =>
      'Notifies when a followed tournament gets a new or updated score';

  @override
  String get settingsNotifySchedules => 'Schedules & court changes';

  @override
  String get settingsNotifySchedulesSub =>
      'Notifies when a match time is scheduled or changed';

  @override
  String get settingsNotifyRounds => 'New rounds, playoffs & champion';

  @override
  String get settingsNotifyRoundsSub =>
      'Notifies when playoffs, Swiss rounds, or champion are decided';

  @override
  String get settingsNotifyUpdates => 'Notify new app versions';

  @override
  String get settingsNotifyUpdatesSub =>
      'Shows a notification when an update is available on Google Play';

  @override
  String get settingsTestAlarm => 'Test alarm / reminder';

  @override
  String get settingsTestAlarmSub =>
      'Verify notification permissions and sound on your phone';

  @override
  String get settingsTestResultAlert => 'Test new result alert';

  @override
  String get settingsTestResultAlertSub =>
      'Preview how players get notified of an online update';

  @override
  String get settingsBackupSection => 'Data backup';

  @override
  String get settingsExportBackup => 'Export full backup';

  @override
  String get settingsExportBackupSub =>
      'Save all tournaments and custom sports into a .torneobackup file';

  @override
  String get settingsRestoreBackup => 'Restore backup (.torneobackup)';

  @override
  String get settingsRestoreBackupSub =>
      'Recover tournaments and templates from a backup file';

  @override
  String get settingsUpdatesLegalSection => 'Updates (Google Play) & Legal';

  @override
  String get settingsCheckUpdatesOnLaunch => 'Check updates on launch';

  @override
  String get settingsCheckUpdatesOnLaunchSub =>
      'Uses the official Google Play In-App Updates API';

  @override
  String get settingsCheckUpdatesNow => 'Check for updates now';

  @override
  String get settingsPrivacyTitle => 'Privacy & local data';

  @override
  String get settingsPrivacySub =>
      'No accounts or tracking: everything is stored locally on your phone.';

  @override
  String get settingsLicensesTitle => 'Open-source licenses';

  @override
  String get settingsAboutSection => 'About';

  @override
  String get settingsCreditsTitle => 'Developed by Victor Toro';

  @override
  String get settingsReplayOnboarding => 'Replay welcome guide';

  @override
  String get tabMatches => 'Matches';

  @override
  String get tabStandingsBracket => 'Table/Bracket';

  @override
  String get tabTeams => 'Teams';

  @override
  String get tabShare => 'Share';

  @override
  String get filterAll => 'All';

  @override
  String get filterPending => 'Pending';

  @override
  String get filterCompleted => 'Played';

  @override
  String get filterAllRounds => 'All rounds';

  @override
  String get scheduleRoundBtn => 'Schedule round';

  @override
  String get shareImageBtn => 'Image';

  @override
  String get sharePdfBtn => 'PDF';

  @override
  String championLabel(String name) {
    return 'Champion: $name!';
  }

  @override
  String get championCardBtn => 'Card';

  @override
  String get newTournamentTitle => 'New Tournament';

  @override
  String get stepBack => 'Back';

  @override
  String get stepNext => 'Next';

  @override
  String get stepCreate => 'Create Tournament!';

  @override
  String get activityTitle => 'Tournament Updates';

  @override
  String get activityEmpty =>
      'Here you will see alerts when a tournament gets new results, schedule updates, new rounds, or a crowned champion.';

  @override
  String get cancelBtn => 'Cancel';

  @override
  String get saveBtn => 'Save';

  @override
  String get closeBtn => 'Close';

  @override
  String get saveResultBtn => 'Save Result';

  @override
  String get clearMatchBtn => 'Clear / Reopen match';

  @override
  String get filterAgenda => 'Schedule';

  @override
  String get saveAndNextBtn => 'Save & next';

  @override
  String get withdrawnLabel => 'Withdrawn';

  @override
  String get swapGroupsBtn => 'Swap groups';

  @override
  String get regenerateBtn => 'Regenerate';
}

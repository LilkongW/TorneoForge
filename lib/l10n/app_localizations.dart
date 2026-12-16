import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('pt'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'TorneoForge'**
  String get appTitle;

  /// No description provided for @createTournament.
  ///
  /// In en, this message translates to:
  /// **'Create Tournament'**
  String get createTournament;

  /// No description provided for @importTorneo.
  ///
  /// In en, this message translates to:
  /// **'Import .torneo'**
  String get importTorneo;

  /// No description provided for @searchTournamentsHint.
  ///
  /// In en, this message translates to:
  /// **'Search tournament or sport...'**
  String get searchTournamentsHint;

  /// No description provided for @lookupByCode.
  ///
  /// In en, this message translates to:
  /// **'Find tournament by code'**
  String get lookupByCode;

  /// No description provided for @notificationsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get notificationsTooltip;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @emptyStateHeadline.
  ///
  /// In en, this message translates to:
  /// **'Create any tournament in seconds'**
  String get emptyStateHeadline;

  /// No description provided for @emptyStateBody.
  ///
  /// In en, this message translates to:
  /// **'Soccer, Basketball, Tennis, Chess, Volleyball, eSports, or custom rules. League, Single Elimination, Double Elimination, Groups, or Swiss System.\n\nEverything saved on your phone and ready to share via .torneo, WhatsApp, or LAN.'**
  String get emptyStateBody;

  /// No description provided for @matchesCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{done} / {total} matches'**
  String matchesCountLabel(int done, int total);

  /// No description provided for @roleCreator.
  ///
  /// In en, this message translates to:
  /// **'Creator'**
  String get roleCreator;

  /// No description provided for @roleFollower.
  ///
  /// In en, this message translates to:
  /// **'Follower'**
  String get roleFollower;

  /// No description provided for @teamsWord.
  ///
  /// In en, this message translates to:
  /// **'teams'**
  String get teamsWord;

  /// No description provided for @playersWord.
  ///
  /// In en, this message translates to:
  /// **'players'**
  String get playersWord;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get onboardingSkip;

  /// No description provided for @onboardingNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// No description provided for @onboardingStart.
  ///
  /// In en, this message translates to:
  /// **'Get started!'**
  String get onboardingStart;

  /// No description provided for @onboarding1Title.
  ///
  /// In en, this message translates to:
  /// **'Create any tournament in seconds'**
  String get onboarding1Title;

  /// No description provided for @onboarding1Body.
  ///
  /// In en, this message translates to:
  /// **'Soccer, Basketball, Tennis, Padel, Chess, eSports, or custom rules. Choose League, Single Elimination, Double Elimination, Groups + Playoffs, or Swiss System.'**
  String get onboarding1Body;

  /// No description provided for @onboarding2Title.
  ///
  /// In en, this message translates to:
  /// **'Share via .torneo, WhatsApp, or LAN'**
  String get onboarding2Title;

  /// No description provided for @onboarding2Body.
  ///
  /// In en, this message translates to:
  /// **'Every tournament has a unique code. Share it as a .torneo file, WhatsApp summary, or start the LAN QR server to view live on the same Wi-Fi.'**
  String get onboarding2Body;

  /// No description provided for @onboarding3Title.
  ///
  /// In en, this message translates to:
  /// **'Alarms, PNG tables, and official PDF'**
  String get onboarding3Title;

  /// No description provided for @onboarding3Body.
  ///
  /// In en, this message translates to:
  /// **'Schedule match times with reminders, track top scorers, and share standings or brackets as PNG images or PDF reports.'**
  String get onboarding3Body;

  /// No description provided for @adBadge.
  ///
  /// In en, this message translates to:
  /// **'AD SLOT'**
  String get adBadge;

  /// No description provided for @adRentTitle.
  ///
  /// In en, this message translates to:
  /// **'Rent this ad space'**
  String get adRentTitle;

  /// No description provided for @adRentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Discreet promotion for clubs, leagues, or local brands'**
  String get adRentSubtitle;

  /// No description provided for @adCloseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close ad'**
  String get adCloseTooltip;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsThemeLabel.
  ///
  /// In en, this message translates to:
  /// **'App theme'**
  String get settingsThemeLabel;

  /// No description provided for @settingsThemeAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsThemeAuto;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageTitle;

  /// No description provided for @settingsLanguageAuto.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get settingsLanguageAuto;

  /// No description provided for @settingsLanguageEs.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get settingsLanguageEs;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @settingsLanguagePt.
  ///
  /// In en, this message translates to:
  /// **'Português'**
  String get settingsLanguagePt;

  /// No description provided for @settingsCreationDefaults.
  ///
  /// In en, this message translates to:
  /// **'Creation defaults'**
  String get settingsCreationDefaults;

  /// No description provided for @settingsDefaultSport.
  ///
  /// In en, this message translates to:
  /// **'Default sport'**
  String get settingsDefaultSport;

  /// No description provided for @settingsDefaultFormat.
  ///
  /// In en, this message translates to:
  /// **'Default format'**
  String get settingsDefaultFormat;

  /// No description provided for @settingsTeamModeDefault.
  ///
  /// In en, this message translates to:
  /// **'Team mode by default'**
  String get settingsTeamModeDefault;

  /// No description provided for @settingsTeamModeSub.
  ///
  /// In en, this message translates to:
  /// **'Disable if you usually create individual tournaments'**
  String get settingsTeamModeSub;

  /// No description provided for @settingsWalkoverScore.
  ///
  /// In en, this message translates to:
  /// **'Walkover (W.O.) score'**
  String get settingsWalkoverScore;

  /// No description provided for @settingsWalkoverScoreSub.
  ///
  /// In en, this message translates to:
  /// **'Goals/points awarded to the W.O. winner'**
  String get settingsWalkoverScoreSub;

  /// No description provided for @settingsSavedSports.
  ///
  /// In en, this message translates to:
  /// **'My saved sports'**
  String get settingsSavedSports;

  /// No description provided for @settingsNotificationsSection.
  ///
  /// In en, this message translates to:
  /// **'Notifications & Alarms'**
  String get settingsNotificationsSection;

  /// No description provided for @settingsMatchReminders.
  ///
  /// In en, this message translates to:
  /// **'Match reminders'**
  String get settingsMatchReminders;

  /// No description provided for @settingsMatchRemindersSub.
  ///
  /// In en, this message translates to:
  /// **'Notifies before each scheduled match start time'**
  String get settingsMatchRemindersSub;

  /// No description provided for @settingsLeadTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Default reminder lead time'**
  String get settingsLeadTimeLabel;

  /// No description provided for @settingsNotifyResults.
  ///
  /// In en, this message translates to:
  /// **'New results & corrections'**
  String get settingsNotifyResults;

  /// No description provided for @settingsNotifyResultsSub.
  ///
  /// In en, this message translates to:
  /// **'Notifies when a followed tournament gets a new or updated score'**
  String get settingsNotifyResultsSub;

  /// No description provided for @settingsNotifySchedules.
  ///
  /// In en, this message translates to:
  /// **'Schedules & court changes'**
  String get settingsNotifySchedules;

  /// No description provided for @settingsNotifySchedulesSub.
  ///
  /// In en, this message translates to:
  /// **'Notifies when a match time is scheduled or changed'**
  String get settingsNotifySchedulesSub;

  /// No description provided for @settingsNotifyRounds.
  ///
  /// In en, this message translates to:
  /// **'New rounds, playoffs & champion'**
  String get settingsNotifyRounds;

  /// No description provided for @settingsNotifyRoundsSub.
  ///
  /// In en, this message translates to:
  /// **'Notifies when playoffs, Swiss rounds, or champion are decided'**
  String get settingsNotifyRoundsSub;

  /// No description provided for @settingsNotifyUpdates.
  ///
  /// In en, this message translates to:
  /// **'Notify new app versions'**
  String get settingsNotifyUpdates;

  /// No description provided for @settingsNotifyUpdatesSub.
  ///
  /// In en, this message translates to:
  /// **'Shows a notification when an update is available on Google Play'**
  String get settingsNotifyUpdatesSub;

  /// No description provided for @settingsTestAlarm.
  ///
  /// In en, this message translates to:
  /// **'Test alarm / reminder'**
  String get settingsTestAlarm;

  /// No description provided for @settingsTestAlarmSub.
  ///
  /// In en, this message translates to:
  /// **'Verify notification permissions and sound on your phone'**
  String get settingsTestAlarmSub;

  /// No description provided for @settingsTestResultAlert.
  ///
  /// In en, this message translates to:
  /// **'Test new result alert'**
  String get settingsTestResultAlert;

  /// No description provided for @settingsTestResultAlertSub.
  ///
  /// In en, this message translates to:
  /// **'Preview how players get notified of an online update'**
  String get settingsTestResultAlertSub;

  /// No description provided for @settingsBackupSection.
  ///
  /// In en, this message translates to:
  /// **'Data backup'**
  String get settingsBackupSection;

  /// No description provided for @settingsExportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export full backup'**
  String get settingsExportBackup;

  /// No description provided for @settingsExportBackupSub.
  ///
  /// In en, this message translates to:
  /// **'Save all tournaments and custom sports into a .torneobackup file'**
  String get settingsExportBackupSub;

  /// No description provided for @settingsRestoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore backup (.torneobackup)'**
  String get settingsRestoreBackup;

  /// No description provided for @settingsRestoreBackupSub.
  ///
  /// In en, this message translates to:
  /// **'Recover tournaments and templates from a backup file'**
  String get settingsRestoreBackupSub;

  /// No description provided for @settingsUpdatesLegalSection.
  ///
  /// In en, this message translates to:
  /// **'Updates (Google Play) & Legal'**
  String get settingsUpdatesLegalSection;

  /// No description provided for @settingsCheckUpdatesOnLaunch.
  ///
  /// In en, this message translates to:
  /// **'Check updates on launch'**
  String get settingsCheckUpdatesOnLaunch;

  /// No description provided for @settingsCheckUpdatesOnLaunchSub.
  ///
  /// In en, this message translates to:
  /// **'Uses the official Google Play In-App Updates API'**
  String get settingsCheckUpdatesOnLaunchSub;

  /// No description provided for @settingsCheckUpdatesNow.
  ///
  /// In en, this message translates to:
  /// **'Check for updates now'**
  String get settingsCheckUpdatesNow;

  /// No description provided for @settingsPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy & local data'**
  String get settingsPrivacyTitle;

  /// No description provided for @settingsPrivacySub.
  ///
  /// In en, this message translates to:
  /// **'No accounts or tracking: everything is stored locally on your phone.'**
  String get settingsPrivacySub;

  /// No description provided for @settingsLicensesTitle.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get settingsLicensesTitle;

  /// No description provided for @settingsAboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAboutSection;

  /// No description provided for @settingsCreditsTitle.
  ///
  /// In en, this message translates to:
  /// **'Developed by Victor Toro'**
  String get settingsCreditsTitle;

  /// No description provided for @settingsReplayOnboarding.
  ///
  /// In en, this message translates to:
  /// **'Replay welcome guide'**
  String get settingsReplayOnboarding;

  /// No description provided for @tabMatches.
  ///
  /// In en, this message translates to:
  /// **'Matches'**
  String get tabMatches;

  /// No description provided for @tabStandingsBracket.
  ///
  /// In en, this message translates to:
  /// **'Table/Bracket'**
  String get tabStandingsBracket;

  /// No description provided for @tabTeams.
  ///
  /// In en, this message translates to:
  /// **'Teams'**
  String get tabTeams;

  /// No description provided for @tabShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get tabShare;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get filterPending;

  /// No description provided for @filterCompleted.
  ///
  /// In en, this message translates to:
  /// **'Played'**
  String get filterCompleted;

  /// No description provided for @filterAllRounds.
  ///
  /// In en, this message translates to:
  /// **'All rounds'**
  String get filterAllRounds;

  /// No description provided for @scheduleRoundBtn.
  ///
  /// In en, this message translates to:
  /// **'Schedule round'**
  String get scheduleRoundBtn;

  /// No description provided for @shareImageBtn.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get shareImageBtn;

  /// No description provided for @sharePdfBtn.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get sharePdfBtn;

  /// No description provided for @championLabel.
  ///
  /// In en, this message translates to:
  /// **'Champion: {name}!'**
  String championLabel(String name);

  /// No description provided for @championCardBtn.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get championCardBtn;

  /// No description provided for @newTournamentTitle.
  ///
  /// In en, this message translates to:
  /// **'New Tournament'**
  String get newTournamentTitle;

  /// No description provided for @stepBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get stepBack;

  /// No description provided for @stepNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get stepNext;

  /// No description provided for @stepCreate.
  ///
  /// In en, this message translates to:
  /// **'Create Tournament!'**
  String get stepCreate;

  /// No description provided for @activityTitle.
  ///
  /// In en, this message translates to:
  /// **'Tournament Updates'**
  String get activityTitle;

  /// No description provided for @activityEmpty.
  ///
  /// In en, this message translates to:
  /// **'Here you will see alerts when a tournament gets new results, schedule updates, new rounds, or a crowned champion.'**
  String get activityEmpty;

  /// No description provided for @cancelBtn.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelBtn;

  /// No description provided for @saveBtn.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveBtn;

  /// No description provided for @closeBtn.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeBtn;

  /// No description provided for @saveResultBtn.
  ///
  /// In en, this message translates to:
  /// **'Save Result'**
  String get saveResultBtn;

  /// No description provided for @clearMatchBtn.
  ///
  /// In en, this message translates to:
  /// **'Clear / Reopen match'**
  String get clearMatchBtn;

  /// No description provided for @filterAgenda.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get filterAgenda;

  /// No description provided for @saveAndNextBtn.
  ///
  /// In en, this message translates to:
  /// **'Save & next'**
  String get saveAndNextBtn;

  /// No description provided for @withdrawnLabel.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get withdrawnLabel;

  /// No description provided for @swapGroupsBtn.
  ///
  /// In en, this message translates to:
  /// **'Swap groups'**
  String get swapGroupsBtn;

  /// No description provided for @regenerateBtn.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get regenerateBtn;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

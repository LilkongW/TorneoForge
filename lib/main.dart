import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'models/app_settings.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/activity_feed_service.dart';
import 'services/notification_service.dart';
import 'services/settings_service.dart';
import 'services/storage_service.dart';
import 'services/supabase_cloud_sync_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = LocalTournamentRepository();
  final settingsController = SettingsController();
  final activityFeedController = ActivityFeedController();
  await settingsController.load();
  await activityFeedController.load();
  await NotificationService.initialize();
  await SupabaseCloudSyncService.initializeSafely();
  runApp(
    TorneoForgeApp(
      repository: repository,
      settingsController: settingsController,
      activityFeedController: activityFeedController,
      cloudSyncService: const SupabaseCloudSyncService(),
    ),
  );
}

class TorneoForgeApp extends StatelessWidget {
  final LocalTournamentRepository repository;
  final SettingsController settingsController;
  final ActivityFeedController? activityFeedController;
  final CloudSyncService? cloudSyncService;

  const TorneoForgeApp({
    super.key,
    required this.repository,
    required this.settingsController,
    this.activityFeedController,
    this.cloudSyncService,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settingsController,
      builder: (context, _) {
        final s = settingsController.settings;
        final showOnboarding = settingsController.isLoaded && !s.hasSeenOnboarding;
        return MaterialApp(
          title: 'TorneoForge',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme(),
          darkTheme: AppTheme.darkTheme(),
          themeMode: s.themePreference.themeMode,
          locale: s.localeCode != null ? Locale(s.localeCode!) : null,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: showOnboarding
              ? OnboardingScreen(
                  onFinished: () {
                    settingsController.update(
                      s.copyWith(hasSeenOnboarding: true),
                    );
                  },
                )
              : HomeScreen(
                  repository: repository,
                  settingsController: settingsController,
                  activityFeedController: activityFeedController,
                  cloudSyncService: cloudSyncService,
                ),
        );
      },
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torneo_forge/engine/tournament_engine.dart';
import 'package:torneo_forge/l10n/app_localizations.dart';
import 'package:torneo_forge/main.dart';
import 'package:torneo_forge/models/app_settings.dart';
import 'package:torneo_forge/models/sport_config.dart';
import 'package:torneo_forge/models/tournament_models.dart';
import 'package:torneo_forge/screens/help_guide_screen.dart';
import 'package:torneo_forge/screens/onboarding_screen.dart';
import 'package:torneo_forge/services/activity_feed_service.dart';
import 'package:torneo_forge/services/ad_banner_service.dart';
import 'package:torneo_forge/services/settings_service.dart';
import 'package:torneo_forge/services/storage_service.dart';

class _InMemoryTestRepository extends LocalTournamentRepository {
  final List<Tournament> _items = [];

  @override
  Future<List<Tournament>> loadAll() async => List.of(_items);

  @override
  Future<void> save(Tournament tournament) async {
    _items.removeWhere((t) => t.id == tournament.id);
    _items.add(tournament);
  }

  @override
  Future<void> delete(String id) async {
    _items.removeWhere((t) => t.id == id);
  }
}

class _InMemorySettingsController extends SettingsController {
  final AppSettings _initial;
  _InMemorySettingsController([this._initial = const AppSettings(checkUpdatesOnLaunch: false, localeCode: 'es')]);

  @override
  AppSettings get settings => _initial;

  @override
  Future<void> load() async {}

  @override
  Future<void> update(AppSettings next) async {}
}

class _InMemoryActivityFeedController extends ActivityFeedController {
  @override
  Future<void> load() async {}
}

class _FakeCloudSyncService implements CloudSyncService {
  Tournament? remoteTournament;
  String validPin;
  final StreamController<Tournament> _updates =
      StreamController<Tournament>.broadcast();

  _FakeCloudSyncService({this.remoteTournament, this.validPin = '1234'});

  @override
  bool get isAvailable => true;

  @override
  Future<Tournament?> fetchByShareCode(String shareCode) async {
    if (remoteTournament != null &&
        remoteTournament!.shareCode.toUpperCase() ==
            shareCode.trim().toUpperCase()) {
      return remoteTournament!.toPublicShareCopy().copyWith(
        cloudSync: remoteTournament!.cloudSync.forPublicSharing().copyWith(
          onlineSyncEnabled: true,
          cloudTournamentId: remoteTournament!.shareCode,
          hasRemotePin: true,
        ),
      );
    }
    return null;
  }

  @override
  Stream<Tournament> watchByShareCode(String shareCode) => _updates.stream;

  void emitRemoteUpdate(Tournament next) {
    remoteTournament = next;
    _updates.add(next);
  }

  @override
  Future<Tournament> pushTournament(
    Tournament tournament, {
    String? newPin,
  }) async {
    remoteTournament = tournament;
    return tournament;
  }

  @override
  Future<bool> verifyOrganizerPin({
    required String shareCode,
    required String pin,
  }) async {
    return pin.trim() == validPin;
  }

  @override
  Future<void> unpublishTournament(Tournament tournament) async {
    remoteTournament = null;
  }

  Future<void> dispose() => _updates.close();
}

void main() {
  testWidgets('TorneoForgeApp shows discrete 5s ad slider and developer credits', (
    WidgetTester tester,
  ) async {
    AdBannerService.resetSessionForTest();
    final repo = _InMemoryTestRepository();
    final settings = _InMemorySettingsController();
    final feed = _InMemoryActivityFeedController();
    await tester.pumpWidget(
      TorneoForgeApp(
        repository: repo,
        settingsController: settings,
        activityFeedController: feed,
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('TorneoForge'), findsOneWidget);
    expect(find.text('Crear Torneo'), findsWidgets);
    expect(find.text('Alquila este anuncio'), findsOneWidget);

    // Wait past the 5-second auto-dismiss timer + reverse animation
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Alquila este anuncio'), findsNothing);

    // Open Settings and scroll down to verify credits
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Desarrollado por Victor Toro'),
      300,
    );
    expect(find.text('Desarrollado por Victor Toro'), findsOneWidget);
    expect(find.text('victoromand@gmail.com'), findsOneWidget);
  });

  testWidgets('Discrete ad banner closes when tapping outside it', (
    WidgetTester tester,
  ) async {
    AdBannerService.resetSessionForTest();
    final repo = _InMemoryTestRepository();
    final settings = _InMemorySettingsController();
    final feed = _InMemoryActivityFeedController();
    await tester.pumpWidget(
      TorneoForgeApp(
        repository: repo,
        settingsController: settings,
        activityFeedController: feed,
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Alquila este anuncio'), findsOneWidget);

    // Tap near the top/center outside the bottom banner
    await tester.tapAt(const Offset(100, 120));
    await tester.pumpAndSettle();
    expect(find.text('Alquila este anuncio'), findsNothing);
  });

  testWidgets('OnboardingScreen navigates through slides and finishes', (
    WidgetTester tester,
  ) async {
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingScreen(onFinished: () => done = true),
      ),
    );
    expect(find.text('Crea cualquier torneo en segundos'), findsOneWidget);
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Comparte por .torneo, WhatsApp o LAN'), findsOneWidget);
    await tester.tap(find.text('Saltar'));
    expect(done, isTrue);
  });

  testWidgets('App switches cleanly to English and Portuguese locales', (
    WidgetTester tester,
  ) async {
    AdBannerService.resetSessionForTest();
    final repo = _InMemoryTestRepository();
    final feed = _InMemoryActivityFeedController();
    await tester.pumpWidget(
      TorneoForgeApp(
        repository: repo,
        settingsController: _InMemorySettingsController(
          const AppSettings(checkUpdatesOnLaunch: false, localeCode: 'en'),
        ),
        activityFeedController: feed,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create Tournament'), findsWidgets);
    expect(find.text('Import .torneo'), findsOneWidget);

    AdBannerService.resetSessionForTest();
    await tester.pumpWidget(
      TorneoForgeApp(
        repository: repo,
        settingsController: _InMemorySettingsController(
          const AppSettings(checkUpdatesOnLaunch: false, localeCode: 'pt'),
        ),
        activityFeedController: feed,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Criar Torneio'), findsWidgets);
  });

  testWidgets(
    'Online lookup downloads tournament, notifies on Realtime update, and unlocks via organizer PIN',
    (WidgetTester tester) async {
      AdBannerService.resetSessionForTest();
      final repo = _InMemoryTestRepository();
      final feed = _InMemoryActivityFeedController();
      final base = TournamentEngine.createTournament(
        name: 'Copa Supabase',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(),
        participantNames: ['Alfa', 'Beta'],
      ).copyWith(
        shareCode: 'TF-SUP-101',
        cloudSync: const CloudSyncMetadata(
          onlineSyncEnabled: true,
          cloudTournamentId: 'TF-SUP-101',
          isCreator: true,
          creatorToken: 'tok-secret',
          organizerPin: '4321',
          hasRemotePin: true,
        ),
      );
      final fakeCloud = _FakeCloudSyncService(
        remoteTournament: base,
        validPin: '4321',
      );
      addTearDown(fakeCloud.dispose);

      await tester.pumpWidget(
        TorneoForgeApp(
          repository: repo,
          settingsController: _InMemorySettingsController(
            const AppSettings(checkUpdatesOnLaunch: false, localeCode: 'es'),
          ),
          activityFeedController: feed,
          cloudSyncService: fakeCloud,
        ),
      );
      await tester.pumpAndSettle();

      // Lookup online by shareCode
      await tester.tap(find.byIcon(Icons.tag));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'TF-SUP-101');
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();

      expect(find.text('Copa Supabase'), findsOneWidget);
      expect(find.text('Siguiendo en vivo · Solo lectura'), findsOneWidget);

      // Simulate a remote score update via Realtime stream
      final match = base.matches.first;
      final updatedRemote = TournamentEngine.recordMatchResult(
        tournament: base,
        matchId: match.id,
        homeScore: 2,
        awayScore: 1,
      );
      fakeCloud.emitRemoteUpdate(updatedRemote);
      await tester.pumpAndSettle();

      expect(feed.unreadCount, greaterThan(0));

      // Unlock organizer editing via PIN
      await tester.tap(find.text('PIN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '4321');
      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Online en vivo'), findsOneWidget);
      expect(find.text('Siguiendo en vivo · Solo lectura'), findsNothing);
    },
  );

  testWidgets('HelpGuideScreen filters topics by search keyword', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: HelpGuideScreen()),
    );
    expect(find.text('Ayuda y Guía de Uso'), findsOneWidget);
    expect(find.text('Crear torneos y elegir formato'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'PIN');
    await tester.pumpAndSettle();

    expect(
      find.text('Publicar Online en Vivo y compartir PIN'),
      findsOneWidget,
    );
    expect(find.text('Crear torneos y elegir formato'), findsNothing);
  });

  testWidgets('AdBannerService loads remote sponsor banner cleanly', (
    WidgetTester tester,
  ) async {
    AdBannerService.resetSessionForTest();
    addTearDown(AdBannerService.resetSessionForTest);

    AdBannerService.remoteFetcherOverride = () async => AdBannerItem.fromJson({
      'id': 'sponsor_cancha',
      'badge': 'PATROCINADO',
      'title': 'Complejo Deportivo Norte',
      'subtitle': '20% DTO reservando por TorneoForge',
      'contact_email': 'contacto@norte.example',
      'target_url': 'https://lilkongw.github.io/TorneoForge/',
    });

    await tester.pumpWidget(
      TorneoForgeApp(
        repository: _InMemoryTestRepository(),
        settingsController: _InMemorySettingsController(),
        activityFeedController: _InMemoryActivityFeedController(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Complejo Deportivo Norte'), findsOneWidget);
    expect(find.text('PATROCINADO'), findsOneWidget);

    await tester.tap(find.text('Complejo Deportivo Norte'));
    await tester.pumpAndSettle();

    expect(find.text('Visitar enlace'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
  });
}

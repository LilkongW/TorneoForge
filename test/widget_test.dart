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
import 'package:torneo_forge/screens/create_tournament_screen.dart';
import 'package:torneo_forge/screens/help_guide_screen.dart';
import 'package:torneo_forge/screens/onboarding_screen.dart';
import 'package:torneo_forge/services/activity_feed_service.dart';
import 'package:torneo_forge/services/ad_banner_service.dart';
import 'package:torneo_forge/services/settings_service.dart';
import 'package:torneo_forge/services/storage_service.dart';
import 'package:torneo_forge/widgets/bracket_view.dart';
import 'package:torneo_forge/widgets/score_editor_dialog.dart';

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
    Tournament? baseBeforeEdit,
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

  testWidgets('ScoreEditorSheet allows quick numeric input and basketball +10 increment', (
    WidgetTester tester,
  ) async {
    final t = TournamentEngine.createTournament(
      name: 'Liga Basket',
      isTeamMode: true,
      sport: SportPresets.all.firstWhere((s) => s.id == 'basketball'),
      format: TournamentFormat.league,
      formatConfig: const TournamentFormatConfig(seedingMode: SeedingMode.ordered),
      participantNames: ['Bulls', 'Lakers'],
    );
    ScoreEditResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showScoreEditorDialog(
                    context: context,
                    tournament: t,
                    match: t.matches.first,
                    hasNextPendingMatch: false,
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(find.text('+10'), findsNWidgets(2));
    await tester.tap(find.text('+10').first);
    await tester.tap(find.text('+2').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar Resultado'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.homeScore, 10);
    expect(result!.awayScore, 2);
  });

  testWidgets('BracketView renders feeder labels and CreateTournamentScreen validates preview', (
    WidgetTester tester,
  ) async {
    final t = TournamentEngine.createTournament(
      name: 'Copa Bracket',
      isTeamMode: true,
      sport: SportPresets.all.first,
      format: TournamentFormat.singleElimination,
      formatConfig: const TournamentFormatConfig(
        thirdPlaceMatch: false,
        seedingMode: SeedingMode.ordered,
      ),
      participantNames: ['E1', 'E2', 'E3', 'E4'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BracketView(tournament: t, onMatchTap: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Gan.'), findsWidgets);

    await tester.pumpWidget(
      const MaterialApp(
        home: CreateTournamentScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nuevo Torneo'), findsOneWidget);
  });

  testWidgets(
    'Co-admin unlocked with PIN still merges live Realtime updates and Quick Share offers QR + offline .torneo',
    (WidgetTester tester) async {
      AdBannerService.resetSessionForTest();
      final repo = _InMemoryTestRepository();
      final feed = _InMemoryActivityFeedController();
      final base = TournamentEngine.createTournament(
        name: 'Liga CoAdmin',
        isTeamMode: true,
        sport: SportPresets.all.first,
        format: TournamentFormat.league,
        formatConfig: const TournamentFormatConfig(
          seedingMode: SeedingMode.ordered,
        ),
        participantNames: ['Norte', 'Sur', 'Este', 'Oeste'],
        organizerPin: '4321',
      ).copyWith(shareCode: 'TF-COA-777');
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

      // Join using the visible empty-state button + deep link text
      await tester.tap(find.text('Ver torneo por código'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'torneoforge://join?code=TF-COA-777',
      );
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();

      expect(find.text('Liga CoAdmin'), findsOneWidget);
      await tester.tap(find.text('PIN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '4321');
      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Admin PIN'), findsOneWidget);

      // Remote edit from another referee still syncs live while unlocked as Admin PIN
      final firstMatch = base.matches.first;
      final remoteFirstScored = TournamentEngine.recordMatchResult(
        tournament: base,
        matchId: firstMatch.id,
        homeScore: 4,
        awayScore: 2,
      );
      fakeCloud.emitRemoteUpdate(remoteFirstScored);
      await tester.pumpAndSettle();
      expect(find.text('4 - 2'), findsOneWidget);
      final persisted = await repo.loadAll();
      expect(persisted.first.completedPlayableMatches, 1);

      // Quick Share bottom sheet shows both live invite and offline .torneo copy
      await tester.tap(find.byIcon(Icons.share));
      await tester.pumpAndSettle();
      expect(find.text('Enviar invitación y enlace en vivo'), findsOneWidget);
      expect(find.text('Enviar copia offline (.torneo)'), findsOneWidget);
    },
  );
}

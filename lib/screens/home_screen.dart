import 'dart:async';
import 'package:flutter/material.dart';
import '../engine/tournament_engine.dart';
import '../l10n/app_localizations.dart';
import '../models/tournament_models.dart';
import '../services/activity_feed_service.dart';
import '../services/ad_banner_service.dart';
import '../services/file_intent_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/share_service.dart';
import '../services/storage_service.dart';
import '../services/update_service.dart';
import '../widgets/discrete_ad_banner.dart';
import 'activity_feed_screen.dart';
import 'create_tournament_screen.dart';
import 'settings_screen.dart';
import 'tournament_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final LocalTournamentRepository repository;
  final SettingsController settingsController;
  final ActivityFeedController? activityFeedController;
  final CloudSyncService? cloudSyncService;

  const HomeScreen({
    super.key,
    required this.repository,
    required this.settingsController,
    this.activityFeedController,
    this.cloudSyncService,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Tournament> _tournaments = [];
  bool _loading = true;
  String _searchQuery = '';
  StreamSubscription<TorneoPackage>? _intentSub;
  AdBannerItem? _startupAd;
  final GlobalKey<DiscreteAdSliderState> _adSliderKey = GlobalKey();

  CloudSyncService get _cloudSync =>
      widget.cloudSyncService ?? const CloudSyncPlaceholder();

  @override
  void initState() {
    super.initState();
    _startupAd = AdBannerService.takeStartupBanner();
    _initHome();
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  Future<void> _initHome() async {
    await _loadTournaments();
    unawaited(_syncFollowedOnlineTournaments());
    unawaited(_refreshRemoteAdBanner());
    _intentSub = FileIntentService.incomingPackages.listen((pkg) {
      _handleIncomingPackage(pkg);
    });
    final initialPkg = await FileIntentService.getInitialPackage();
    if (initialPkg != null && mounted) {
      await _handleIncomingPackage(initialPkg);
    }
    if (widget.settingsController.settings.checkUpdatesOnLaunch && mounted) {
      _checkPlayStoreUpdateSilently();
    }
  }

  Future<void> _refreshRemoteAdBanner() async {
    final remote = await AdBannerService.fetchRemoteBanner();
    if (!mounted || remote == null || _startupAd == null) return;
    if (remote.id != _startupAd!.id || remote.title != _startupAd!.title) {
      setState(() => _startupAd = remote);
    }
  }

  Future<void> _syncFollowedOnlineTournaments() async {
    if (!_cloudSync.isAvailable) return;
    final followed = _tournaments
        .where((t) => t.cloudSync.onlineSyncEnabled && !t.cloudSync.isCreator)
        .toList();
    if (followed.isEmpty) return;

    var anyChanged = false;
    for (final previous in followed) {
      try {
        final remote = await _cloudSync.fetchByShareCode(previous.shareCode);
        if (remote == null) continue;
        if (!remote.updatedAt.isAfter(previous.updatedAt) &&
            remote.completedPlayableMatches ==
                previous.completedPlayableMatches) {
          continue;
        }
        final saved = await widget.repository.importTournament(
          remote,
          replaceExisting: true,
        );
        if (widget.activityFeedController != null) {
          await widget.activityFeedController!.recordDiff(
            previous: previous,
            incoming: saved,
            settings: widget.settingsController.settings,
            dispatchSystemNotification: true,
          );
        }
        await NotificationService.syncTournamentReminders(
          tournament: saved,
          settings: widget.settingsController.settings,
        );
        anyChanged = true;
      } catch (_) {
        // Offline or unreachable — keep local snapshot silently.
      }
    }

    if (anyChanged && mounted) {
      await _loadTournaments();
    }
  }

  Future<void> _checkPlayStoreUpdateSilently() async {
    final res = await AppUpdateService.checkForPlayUpdate();
    if (!mounted) return;
    if (res.status == UpdateStatus.flexibleAvailable ||
        res.status == UpdateStatus.immediateRequired) {
      if (widget.settingsController.settings.notifyNewAppVersion) {
        await NotificationService.showUpdateAvailableNotification(
          message: res.message,
        );
      }
    }
    if (!mounted) return;
    if (res.status == UpdateStatus.flexibleAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Hay una actualización disponible en Google Play.'),
          action: SnackBarAction(
            label: 'Actualizar',
            onPressed: () => AppUpdateService.runFlexibleUpdate(),
          ),
        ),
      );
    } else if (res.status == UpdateStatus.immediateRequired) {
      await AppUpdateService.runImmediateUpdate();
    }
  }

  Future<void> _loadTournaments() async {
    setState(() => _loading = true);
    final items = await widget.repository.loadAll();
    if (!mounted) return;
    setState(() {
      _tournaments = items;
      _loading = false;
    });
  }

  Future<void> _createTournament() async {
    final created = await Navigator.push<Tournament>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateTournamentScreen(
          settingsController: widget.settingsController,
        ),
      ),
    );
    if (created == null) return;
    await widget.repository.save(created);
    await _loadTournaments();
    if (mounted) {
      _openTournament(created);
    }
  }

  Future<void> _importTorneo() async {
    try {
      final pkg = await ShareService.pickTorneoFile();
      if (pkg == null) return;
      await _handleIncomingPackage(pkg);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo importar el archivo .torneo: $e')),
      );
    }
  }

  Future<void> _handleIncomingPackage(TorneoPackage pkg) async {
    try {
      Tournament? previous;
      for (final t in _tournaments) {
        if (t.id == pkg.tournament.id) {
          previous = t;
          break;
        }
      }
      final existing = previous != null;
      var replace = false;
      if (existing && mounted) {
        final choice = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Torneo ya existe en el dispositivo'),
            content: Text(
              'Ya tienes "${pkg.tournament.name}" guardado. ¿Quieres actualizarlo con este archivo o importarlo como una copia nueva?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Guardar copia'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Actualizar existente'),
              ),
            ],
          ),
        );
        if (choice == null) return;
        replace = choice;
      }

      final saved = await widget.repository.importTournament(
        pkg.tournament,
        replaceExisting: replace,
      );
      if (replace && previous != null && widget.activityFeedController != null) {
        await widget.activityFeedController!.recordDiff(
          previous: previous,
          incoming: saved,
          settings: widget.settingsController.settings,
          dispatchSystemNotification: true,
        );
      }
      await NotificationService.syncTournamentReminders(
        tournament: saved,
        settings: widget.settingsController.settings,
      );
      await _loadTournaments();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Torneo "${saved.name}" importado.')),
      );
      _openTournament(saved);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo importar el archivo .torneo: $e')),
      );
    }
  }

  void _openTournament(Tournament t) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TournamentDetailScreen(
          tournament: t,
          repository: widget.repository,
          settingsController: widget.settingsController,
          activityFeedController: widget.activityFeedController,
          cloudSyncService: _cloudSync,
          onUpdated: (updated) {
            setState(() {
              final idx = _tournaments.indexWhere((x) => x.id == updated.id);
              if (idx != -1) {
                _tournaments[idx] = updated;
              }
            });
          },
          onDuplicated: (duplicated) {
            setState(() {
              _tournaments.insert(0, duplicated);
            });
          },
          onDeleted: (deletedId) {
            setState(() {
              _tournaments.removeWhere((x) => x.id == deletedId);
            });
          },
        ),
      ),
    );
  }

  Future<void> _showLookupByCodeDialog() async {
    var codeValue = '';
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ver torneo por código'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ingresa el código identificador del torneo (ej. TF-7K4-9XM) para abrirlo o descargarlo en vivo desde la nube.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextFormField(
              textCapitalization: TextCapitalization.characters,
              onChanged: (v) => codeValue = v,
              decoration: const InputDecoration(
                labelText: 'Código del torneo',
                hintText: 'TF-XXX-YYY',
                prefixIcon: Icon(Icons.tag),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, codeValue.trim().toUpperCase()),
            child: const Text('Buscar'),
          ),
        ],
      ),
    );

    if (entered == null || entered.isEmpty || !mounted) return;

    Tournament? localMatch;
    for (final t in _tournaments) {
      if (t.shareCode.toUpperCase() == entered) {
        localMatch = t;
        break;
      }
    }

    if (localMatch != null) {
      _openTournament(localMatch);
      return;
    }

    if (_cloudSync.isAvailable) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      Tournament? remote;
      Object? fetchError;
      try {
        remote = await _cloudSync.fetchByShareCode(entered);
      } catch (e) {
        fetchError = e;
      }
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (!mounted) return;

      if (remote != null) {
        final saved = await widget.repository.importTournament(
          remote,
          replaceExisting: true,
        );
        await NotificationService.syncTournamentReminders(
          tournament: saved,
          settings: widget.settingsController.settings,
        );
        await _loadTournaments();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Torneo "${saved.name}" conectado en vivo.'),
          ),
        );
        _openTournament(saved);
        return;
      }

      if (fetchError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo consultar online ($fetchError).'),
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Código $entered'),
        content: Text(
          _cloudSync.isAvailable
              ? 'No encontramos ningún torneo publicado online con el código $entered.\n\nVerifica que el organizador lo haya publicado en la pestaña Compartir → Sincronización Online, o pídele el archivo .torneo.'
              : 'No se encontró en este dispositivo y el servicio online no está disponible sin conexión.\n\nPídele al creador que te envíe el archivo .torneo o lo comparta por LAN.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  void _dismissAdIfOutside(PointerDownEvent event) {
    if (_startupAd == null) return;
    final ctx = _adSliderKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final rect = topLeft & box.size;
    if (!rect.contains(event.position)) {
      _adSliderKey.currentState?.dismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visible = _tournaments.where((t) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return t.name.toLowerCase().contains(q) ||
          t.sport.name.toLowerCase().contains(q) ||
          t.format.label.toLowerCase().contains(q) ||
          t.shareCode.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.emoji_events, color: Color(0xFF10B981)),
            SizedBox(width: 10),
            Text(
              'TorneoForge',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
        actions: [
          if (widget.activityFeedController != null)
            ListenableBuilder(
              listenable: widget.activityFeedController!,
              builder: (context, _) {
                final unread = widget.activityFeedController!.unreadCount;
                return IconButton(
                  tooltip: l10n.notificationsTooltip,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ActivityFeedScreen(
                          controller: widget.activityFeedController!,
                          onOpenTournamentId: (tid) {
                            for (final t in _tournaments) {
                              if (t.id == tid) {
                                _openTournament(t);
                                break;
                              }
                            }
                          },
                        ),
                      ),
                    );
                  },
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text('$unread'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                );
              },
            ),
          IconButton(
            tooltip: l10n.lookupByCode,
            onPressed: _showLookupByCodeDialog,
            icon: const Icon(Icons.tag),
          ),
          IconButton(
            tooltip: l10n.importTorneo,
            onPressed: _importTorneo,
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    settingsController: widget.settingsController,
                    repository: widget.repository,
                    onTournamentsChanged: _loadTournaments,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _dismissAdIfOutside,
        child: Stack(
          children: [
            _loading
                ? const Center(child: CircularProgressIndicator())
                : _tournaments.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: () async {
                          await _loadTournaments();
                          await _syncFollowedOnlineTournaments();
                        },
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 680;
                            return ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                90,
                              ),
                              children: [
                                TextField(
                                  decoration: InputDecoration(
                                    hintText: l10n.searchTournamentsHint,
                                    prefixIcon: const Icon(Icons.search),
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _searchQuery = v),
                                ),
                                const SizedBox(height: 14),
                                if (!isWide)
                                  for (final t in visible)
                                    _buildTournamentCard(t)
                                else
                                  GridView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 0,
                                      mainAxisExtent: 158,
                                    ),
                                    itemCount: visible.length,
                                    itemBuilder: (_, i) =>
                                        _buildTournamentCard(visible[i]),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
            if (_startupAd != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 84,
                child: SafeArea(
                  top: false,
                  child: DiscreteAdSlider(
                    key: _adSliderKey,
                    item: _startupAd!,
                    onDismissed: () {
                      if (mounted) {
                        setState(() => _startupAd = null);
                      }
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createTournament,
        icon: const Icon(Icons.add),
        label: Text(l10n.createTournament),
      ),
    );
  }

  Widget _buildEmptyState() {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.emoji_events_outlined,
                size: 56,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              l10n.emptyStateHeadline,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.emptyStateBody,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _createTournament,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.createTournament),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _importTorneo,
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(l10n.importTorneo),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTournamentCard(Tournament t) {
    final champ = TournamentEngine.detectChampion(t);
    final accent = t.sport.accentColor;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _openTournament(t),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: accent.withValues(alpha: 0.18),
                    child: Icon(t.sport.icon, color: accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${t.sport.name} · ${t.format.shortLabel} · ${t.participants.length} ${t.isTeamMode ? "equipos" : "jugadores"}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: t.progress,
                  minHeight: 6,
                  color: accent,
                  backgroundColor: Colors.grey.withValues(alpha: 0.2),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${t.completedPlayableMatches} / ${t.totalPlayableMatches} partidos · ${t.shareCode}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (champ != null)
                    Flexible(
                      child: Text(
                        '🥇 ${champ.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.amber,
                          fontSize: 12,
                        ),
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (t.cloudSync.onlineSyncEnabled)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'LIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.green,
                              ),
                            ),
                          ),
                        Text(
                          t.cloudSync.isCreator ? 'Creador' : 'Seguidor',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: t.cloudSync.isCreator ? accent : Colors.amber,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

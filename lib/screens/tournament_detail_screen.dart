import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../engine/tournament_engine.dart';
import '../l10n/app_localizations.dart';
import '../models/app_settings.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';
import '../services/activity_feed_service.dart';
import '../services/notification_service.dart';
import '../services/pdf_export_service.dart';
import '../services/settings_service.dart';
import '../services/share_service.dart';
import '../services/storage_service.dart';
import '../widgets/bracket_view.dart';
import '../widgets/score_editor_dialog.dart';

class TournamentDetailScreen extends StatefulWidget {
  final Tournament tournament;
  final TournamentRepository repository;
  final SettingsController? settingsController;
  final ActivityFeedController? activityFeedController;
  final CloudSyncService? cloudSyncService;
  final ValueChanged<Tournament> onUpdated;
  final ValueChanged<Tournament>? onDuplicated;
  final ValueChanged<String> onDeleted;

  const TournamentDetailScreen({
    super.key,
    required this.tournament,
    required this.repository,
    this.settingsController,
    this.activityFeedController,
    this.cloudSyncService,
    required this.onUpdated,
    this.onDuplicated,
    required this.onDeleted,
  });

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen> {
  late Tournament _tournament;
  String _matchFilter = 'all'; // 'all' | 'pending' | 'completed'
  String _selectedRoundFilter = 'all';
  bool _showPlayoffBracketInGroups = false;
  bool _showTopScorersInTeamTab = false;
  LanShareServer? _lanServer;
  bool _startingLan = false;
  StreamSubscription<Tournament>? _realtimeSub;
  Tournament? _lastSyncedSnapshot;
  bool _cloudSyncBusy = false;
  int _localEditVersion = 0;
  bool _pendingRePush = false;
  String? _queuedNewPin;
  String? _lastCloudError;
  final GlobalKey _tableOrBracketCaptureKey = GlobalKey();

  CloudSyncService get _cloudSync =>
      widget.cloudSyncService ?? const CloudSyncPlaceholder();

  @override
  void initState() {
    super.initState();
    _tournament = widget.tournament;
    _lastSyncedSnapshot = _tournament;
    _showPlayoffBracketInGroups = _tournament.playoffsGenerated;
    _configureCloudWatcher();
    if (_tournament.cloudSync.onlineSyncEnabled &&
        _tournament.cloudSync.isCreator &&
        _tournament.cloudSync.pendingCloudSync &&
        _cloudSync.isAvailable) {
      unawaited(_pushToCloudSilently(_tournament));
    }
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _lanServer?.stop();
    super.dispose();
  }

  void _configureCloudWatcher() {
    _realtimeSub?.cancel();
    _realtimeSub = null;
    if (_tournament.cloudSync.onlineSyncEnabled && _cloudSync.isAvailable) {
      _realtimeSub = _cloudSync
          .watchByShareCode(_tournament.shareCode)
          .listen(
            _handleRemoteSnapshot,
            onError: (e) {
              if (!mounted) return;
              setState(() => _lastCloudError = e.toString());
            },
          );
    }
  }

  Future<void> _handleRemoteSnapshot(Tournament incoming) async {
    if (!mounted) return;

    if (_tournament.cloudSync.isCreator) {
      if (_cloudSyncBusy || _tournament.cloudSync.pendingCloudSync) {
        return;
      }
      if (!TournamentEngine.hasSnapshotDifference(_tournament, incoming)) {
        _lastSyncedSnapshot = incoming;
        if (incoming.cloudSync.hasRemotePin != _tournament.cloudSync.hasRemotePin &&
            mounted) {
          final updatedPinFlag = _tournament.copyWith(
            cloudSync: _tournament.cloudSync.copyWith(
              hasRemotePin: incoming.cloudSync.hasRemotePin,
            ),
          );
          setState(() => _tournament = updatedPinFlag);
          await widget.repository.save(updatedPinFlag);
          widget.onUpdated(updatedPinFlag);
        }
        return;
      }

      final previous = _tournament;
      final base = _lastSyncedSnapshot ?? previous;
      final merged = TournamentEngine.mergeConcurrentUpdates(
        base: base,
        local: previous,
        remote: incoming,
      ).copyWith(
        cloudSync: previous.cloudSync.copyWith(
          onlineSyncEnabled: true,
          cloudTournamentId: previous.shareCode,
          hasRemotePin:
              previous.cloudSync.hasRemotePin || incoming.cloudSync.hasRemotePin,
          lastSyncedAt: DateTime.now(),
          pendingCloudSync: false,
        ),
      );

      _lastSyncedSnapshot = incoming;
      setState(() {
        _tournament = merged;
        _lastCloudError = null;
        if (merged.playoffsGenerated) {
          _showPlayoffBracketInGroups = true;
        }
      });
      _lanServer?.updateTournament(merged);
      widget.onUpdated(merged);

      await widget.repository.save(merged);
      if (widget.activityFeedController != null) {
        unawaited(
          widget.activityFeedController!.recordDiff(
            previous: previous,
            incoming: merged,
            settings: widget.settingsController?.settings ?? const AppSettings(),
            dispatchSystemNotification: false,
          ),
        );
      }
      unawaited(
        NotificationService.syncTournamentReminders(
          tournament: merged,
          settings: widget.settingsController?.settings ?? const AppSettings(),
        ),
      );
      return;
    }

    final previous = _tournament;
    final normalized = incoming.copyWith(
      cloudSync: incoming.cloudSync.forPublicSharing().copyWith(
        onlineSyncEnabled: true,
        cloudTournamentId: _tournament.shareCode,
        lastSyncedAt: DateTime.now(),
        syncMode: 'online_follower',
      ),
    );

    if (!TournamentEngine.hasSnapshotDifference(previous, normalized) &&
        !normalized.updatedAt.isAfter(previous.updatedAt)) {
      return;
    }

    setState(() {
      _tournament = normalized;
      _lastSyncedSnapshot = normalized;
      _lastCloudError = null;
      if (normalized.playoffsGenerated) {
        _showPlayoffBracketInGroups = true;
      }
    });
    _lanServer?.updateTournament(normalized);
    widget.onUpdated(normalized);

    await widget.repository.save(normalized);
    if (widget.activityFeedController != null) {
      unawaited(
        widget.activityFeedController!.recordDiff(
          previous: previous,
          incoming: normalized,
          settings: widget.settingsController?.settings ?? const AppSettings(),
          dispatchSystemNotification: true,
        ),
      );
    }
    unawaited(
      NotificationService.syncTournamentReminders(
        tournament: normalized,
        settings: widget.settingsController?.settings ?? const AppSettings(),
      ),
    );
  }

  Future<void> _saveAndUpdate(
    Tournament updated, {
    bool skipCloudPush = false,
  }) async {
    final prevSnapshot = _lastSyncedSnapshot ?? _tournament;
    final shouldPush = !skipCloudPush &&
        updated.cloudSync.onlineSyncEnabled &&
        updated.cloudSync.isCreator &&
        _cloudSync.isAvailable;
    if (!skipCloudPush) {
      _localEditVersion++;
    }
    final toSave = shouldPush
        ? updated.copyWith(
            cloudSync: updated.cloudSync.copyWith(pendingCloudSync: true),
          )
        : updated;

    setState(() => _tournament = toSave);
    _lanServer?.updateTournament(toSave);
    await widget.repository.save(toSave);
    widget.onUpdated(toSave);
    if (shouldPush) {
      unawaited(
        _pushToCloudSilently(toSave, baseBeforeEdit: prevSnapshot),
      );
    }
  }

  Future<void> _pushToCloudSilently(
    Tournament t, {
    String? newPin,
    Tournament? baseBeforeEdit,
  }) async {
    if (!_cloudSync.isAvailable || !t.cloudSync.isCreator) return;
    if (_cloudSyncBusy) {
      _pendingRePush = true;
      if (newPin != null) _queuedNewPin = newPin;
      return;
    }

    final versionAtStart = _localEditVersion;
    if (mounted) {
      setState(() {
        _cloudSyncBusy = true;
        _lastCloudError = null;
      });
    } else {
      _cloudSyncBusy = true;
    }

    try {
      final synced = await _cloudSync.pushTournament(
        t,
        newPin: newPin,
        baseBeforeEdit: baseBeforeEdit,
      );
      if (!mounted) return;
      _lastSyncedSnapshot = synced;

      if (_localEditVersion != versionAtStart) {
        final nextPin = _queuedNewPin;
        _pendingRePush = false;
        _queuedNewPin = null;
        final updatedMeta = _tournament.copyWith(
          cloudSync: _tournament.cloudSync.copyWith(
            hasRemotePin: synced.cloudSync.hasRemotePin,
            lastSyncedAt: synced.cloudSync.lastSyncedAt,
            pendingCloudSync: true,
          ),
        );
        setState(() {
          _tournament = updatedMeta;
          _cloudSyncBusy = false;
          _lastCloudError = null;
        });
        await widget.repository.save(updatedMeta);
        widget.onUpdated(updatedMeta);
        unawaited(
          _pushToCloudSilently(
            updatedMeta,
            newPin: nextPin,
            baseBeforeEdit: synced,
          ),
        );
        return;
      }

      final merged = synced.copyWith(
        cloudSync: synced.cloudSync.copyWith(pendingCloudSync: false),
      );
      _lastSyncedSnapshot = merged;
      setState(() {
        _tournament = merged;
        _cloudSyncBusy = false;
        _lastCloudError = null;
      });
      await widget.repository.save(merged);
      widget.onUpdated(merged);

      if (_pendingRePush) {
        final nextPin = _queuedNewPin;
        _pendingRePush = false;
        _queuedNewPin = null;
        unawaited(
          _pushToCloudSilently(
            merged,
            newPin: nextPin,
            baseBeforeEdit: merged,
          ),
        );
      }
    } catch (e) {
      _pendingRePush = false;
      _queuedNewPin = null;
      if (!mounted) return;
      setState(() {
        _cloudSyncBusy = false;
        _lastCloudError = e.toString();
      });
    }
  }

  Future<void> _editMatch(MatchRecord match) async {
    if (!match.isPlayable) return;
    if (_tournament.isOnlineReadOnly) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Modo seguidor: solo el creador del torneo puede publicar resultados online.',
          ),
        ),
      );
      return;
    }

    final otherPending = _tournament.matches
        .where((m) => !m.isBye && !m.isCompleted && m.isPlayable && m.id != match.id)
        .toList();

    final res = await showScoreEditorDialog(
      context: context,
      tournament: _tournament,
      match: match,
      walkoverWinScore:
          widget.settingsController?.settings.walkoverWinScore ?? 3,
      hasNextPendingMatch: otherPending.isNotEmpty,
    );
    if (res == null) return;

    final updated = res.clearMatch
        ? TournamentEngine.clearMatchResult(
            tournament: _tournament,
            matchId: match.id,
          )
        : TournamentEngine.recordMatchResult(
            tournament: _tournament,
            matchId: match.id,
            homeScore: res.homeScore,
            awayScore: res.awayScore,
            sets: res.sets,
            scorers: res.scorers,
            forceDraw: res.forceDraw,
            isWalkover: res.isWalkover,
            partialLegOnly: res.partialLegOnly,
            tiebreakWinnerId: res.tiebreakWinnerId,
            notes: res.notes,
          );
    await _saveAndUpdate(updated);
    final updatedMatch = updated.matches.firstWhere(
      (m) => m.id == match.id,
      orElse: () => match,
    );
    await NotificationService.scheduleMatchReminder(
      tournament: updated,
      match: updatedMatch,
      settings: widget.settingsController?.settings ?? const AppSettings(),
    );

    if (res.saveAndNext && mounted) {
      final nextCandidates = updated.matches
          .where(
            (m) => !m.isBye && !m.isCompleted && m.isPlayable && m.id != match.id,
          )
          .toList();
      if (nextCandidates.isNotEmpty) {
        unawaited(_editMatch(nextCandidates.first));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final champ = TournamentEngine.detectChampion(_tournament);
    final accent = _tournament.sport.accentColor;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tournament.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                '${_tournament.sport.name} · ${_tournament.format.shortLabel} · ${_tournament.shareCode}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: l10n.tabShare,
              onPressed: _showQuickShareSheet,
              icon: const Icon(Icons.share),
            ),
          ],
          bottom: TabBar(
            indicatorColor: accent,
            labelColor: accent,
            isScrollable: false,
            tabs: [
              Tab(icon: const Icon(Icons.sports_score), text: l10n.tabMatches),
              Tab(
                icon: const Icon(Icons.leaderboard),
                text: l10n.tabStandingsBracket,
              ),
              Tab(icon: const Icon(Icons.groups), text: l10n.tabTeams),
              Tab(icon: const Icon(Icons.wifi_tethering), text: l10n.tabShare),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_tournament.cloudSync.onlineSyncEnabled)
              _buildOnlineStatusStrip(),
            if (champ != null)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Colors.amber.withValues(alpha: 0.16),
                child: Row(
                  children: [
                    const Icon(Icons.emoji_events, color: Colors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.championLabel(champ.name),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _showChampionCardDialog(champ),
                      icon: const Icon(Icons.ios_share, size: 16),
                      label: Text(l10n.championCardBtn),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildMatchesTab(),
                  _buildStandingsOrBracketTab(),
                  _buildParticipantsTab(),
                  _buildShareAndSettingsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMatchesTab() {
    final allNonBye = _tournament.matches.where((m) => !m.isBye).toList();
    final roundLabels = <String>[];
    for (final m in allNonBye) {
      final lbl = m.roundLabel ?? 'Ronda ${m.round}';
      if (!roundLabels.contains(lbl)) roundLabels.add(lbl);
    }
    final activeRound =
        (_selectedRoundFilter == 'all' || roundLabels.contains(_selectedRoundFilter))
            ? _selectedRoundFilter
            : 'all';

    final List<MatchRecord> filtered;
    if (_matchFilter == 'agenda') {
      filtered = allNonBye.where((m) => m.scheduledAt != null).toList()
        ..sort((a, b) => a.scheduledAt!.compareTo(b.scheduledAt!));
    } else {
      filtered = allNonBye.where((m) {
        final lbl = m.roundLabel ?? 'Ronda ${m.round}';
        if (activeRound != 'all' && lbl != activeRound) return false;
        if (_matchFilter == 'pending') return !m.isCompleted;
        if (_matchFilter == 'completed') return m.isCompleted;
        return true;
      }).toList();
    }

    final currentPendingRound = allNonBye
        .where((m) => !m.isCompleted)
        .map((m) => m.roundLabel ?? 'Ronda ${m.round}')
        .firstOrNull;
    final conflicts = TournamentEngine.findScheduleConflicts(_tournament);
    final stalePlayoffs = TournamentEngine.detectStalePlayoffs(_tournament);

    final currentSwissRound =
        _tournament.matches.fold<int>(0, (p, m) => max(p, m.round));
    final swissRoundComplete = _tournament.format == TournamentFormat.swiss &&
        _tournament.matches
            .where((m) => m.round == currentSwissRound)
            .every((m) => m.isCompleted);
    final canAdvanceSwiss = !_tournament.isOnlineReadOnly &&
        _tournament.format == TournamentFormat.swiss &&
        swissRoundComplete &&
        currentSwissRound < _tournament.formatConfig.swissRounds;

    final groupMatches = _tournament.matches
        .where((m) => m.stage == MatchStage.group)
        .toList();
    final allGroupsDone = groupMatches.isNotEmpty &&
        groupMatches.every((m) => m.isCompleted);
    final canGeneratePlayoffs = !_tournament.isOnlineReadOnly &&
        _tournament.format == TournamentFormat.groupsAndPlayoffs &&
        !_tournament.playoffsGenerated;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (canAdvanceSwiss)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: _tournament.sport.accentColor.withValues(alpha: 0.14),
              child: ListTile(
                leading: Icon(
                  Icons.auto_fix_high,
                  color: _tournament.sport.accentColor,
                ),
                title: Text(
                  'Ronda $currentSwissRound completada',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Genera la ronda ${currentSwissRound + 1} de ${_tournament.formatConfig.swissRounds} según la puntuación actual.',
                ),
                trailing: FilledButton(
                  onPressed: () {
                    final next =
                        TournamentEngine.advanceSwissRound(_tournament);
                    _saveAndUpdate(next);
                  },
                  child: const Text('Generar'),
                ),
              ),
            ),
          ),
        if (canGeneratePlayoffs)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: _tournament.sport.accentColor.withValues(alpha: 0.14),
              child: ListTile(
                leading: Icon(
                  Icons.account_tree,
                  color: _tournament.sport.accentColor,
                ),
                title: Text(
                  allGroupsDone
                      ? '¡Fase de grupos completada!'
                      : 'Fase de grupos en curso',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  allGroupsDone
                      ? 'Genera las llaves eliminatorias con los mejores de cada grupo.'
                      : 'Cuando terminen los grupos podrás generar las llaves finales.',
                ),
                trailing: FilledButton(
                  onPressed: allGroupsDone
                      ? () {
                          final updated =
                              TournamentEngine.generatePlayoffsFromGroups(
                            _tournament,
                          );
                          setState(() => _showPlayoffBracketInGroups = true);
                          _saveAndUpdate(updated);
                        }
                      : null,
                  child: const Text('Crear Llaves'),
                ),
              ),
            ),
          ),
        if (stalePlayoffs && !_tournament.isOnlineReadOnly)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: Colors.amber.withValues(alpha: 0.14),
              child: ListTile(
                leading: const Icon(Icons.sync_problem, color: Colors.amber),
                title: const Text(
                  'La tabla de grupos cambió',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Los clasificados actuales no coinciden con las llaves generadas.',
                ),
                trailing: FilledButton(
                  onPressed: () {
                    final rebuilt =
                        TournamentEngine.generatePlayoffsFromGroups(_tournament);
                    setState(() => _showPlayoffBracketInGroups = true);
                    _saveAndUpdate(rebuilt);
                  },
                  child: Text(AppLocalizations.of(context).regenerateBtn),
                ),
              ),
            ),
          ),
        if (conflicts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: Colors.orange.withValues(alpha: 0.14),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.event_busy, color: Colors.orange),
                title: Text(
                  '${conflicts.length} choque(s) de horario detectado(s)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${conflicts.first.$1.venue}: dos partidos con menos de 45 min de diferencia.',
                ),
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: Text('${AppLocalizations.of(context).filterAll} (${allNonBye.length})'),
              selected: _matchFilter == 'all',
              onSelected: (_) => setState(() => _matchFilter = 'all'),
            ),
            ChoiceChip(
              label: Text(
                '${AppLocalizations.of(context).filterPending} (${allNonBye.where((m) => !m.isCompleted).length})',
              ),
              selected: _matchFilter == 'pending',
              onSelected: (_) => setState(() => _matchFilter = 'pending'),
            ),
            ChoiceChip(
              label: Text(
                '${AppLocalizations.of(context).filterCompleted} (${allNonBye.where((m) => m.isCompleted).length})',
              ),
              selected: _matchFilter == 'completed',
              onSelected: (_) => setState(() => _matchFilter = 'completed'),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.calendar_month, size: 15),
              label: Text(
                '${AppLocalizations.of(context).filterAgenda} (${allNonBye.where((m) => m.scheduledAt != null).length})',
              ),
              selected: _matchFilter == 'agenda',
              onSelected: (_) => setState(() => _matchFilter = 'agenda'),
            ),
          ],
        ),
        if (roundLabels.length > 1 || allNonBye.any((m) => !m.isCompleted)) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (!_tournament.isOnlineReadOnly &&
                    allNonBye.any((m) => !m.isCompleted))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: Icon(Icons.event_repeat, size: 16, color: _tournament.sport.accentColor),
                      label: Text(AppLocalizations.of(context).scheduleRoundBtn),
                      onPressed: () => _bulkScheduleRoundDialog(
                        roundLabels,
                        activeRound == 'all'
                            ? (currentPendingRound ?? roundLabels.first)
                            : activeRound,
                      ),
                    ),
                  ),
                if (currentPendingRound != null &&
                    roundLabels.length > 1 &&
                    activeRound != currentPendingRound &&
                    _matchFilter != 'agenda')
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.bolt, size: 16),
                      label: Text('Actual: $currentPendingRound'),
                      onPressed: () => setState(() {
                        _selectedRoundFilter = currentPendingRound;
                        if (_matchFilter == 'completed') _matchFilter = 'all';
                      }),
                    ),
                  ),
                if (roundLabels.length > 1 && _matchFilter != 'agenda') ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(AppLocalizations.of(context).filterAllRounds),
                      selected: activeRound == 'all',
                      onSelected: (_) =>
                          setState(() => _selectedRoundFilter = 'all'),
                    ),
                  ),
                  for (final lbl in roundLabels)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(lbl),
                        selected: activeRound == lbl,
                        onSelected: (_) =>
                            setState(() => _selectedRoundFilter = lbl),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                _matchFilter == 'agenda'
                    ? 'Aún no hay partidos con fecha y hora programadas.'
                    : 'No hay partidos en este filtro.',
              ),
            ),
          )
        else if (activeRound == 'all' &&
            _matchFilter != 'agenda' &&
            roundLabels.length > 1)
          ..._buildGroupedMatchSections(filtered)
        else
          for (final m in filtered) _buildMatchTile(m),
      ],
    );
  }

  List<Widget> _buildGroupedMatchSections(List<MatchRecord> matches) {
    final byLabel = <String, List<MatchRecord>>{};
    for (final m in matches) {
      final lbl = m.roundLabel ?? 'Ronda ${m.round}';
      byLabel.putIfAbsent(lbl, () => []).add(m);
    }
    final widgets = <Widget>[];
    for (final entry in byLabel.entries) {
      final done = entry.value.where((m) => m.isCompleted).length;
      final total = entry.value.length;
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8, left: 2, right: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  entry.key,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: _tournament.sport.accentColor,
                  ),
                ),
              ),
              Text(
                '$done / $total',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
      for (final m in entry.value) {
        widgets.add(_buildMatchTile(m));
      }
    }
    return widgets;
  }

  Widget _buildMatchTile(MatchRecord m) {
    final homeP = _tournament.participantById(m.homeId);
    final awayP = _tournament.participantById(m.awayId);
    final homeName = homeP?.name ?? 'Por definir';
    final awayName = awayP?.name ?? 'Por definir';
    final accent = _tournament.sport.accentColor;

    String centerScore = 'vs';
    if (m.hasFirstLegOnly) {
      centerScore = 'Ida ${m.sets.first.home}-${m.sets.first.away}';
    } else if (m.isCompleted) {
      if (_tournament.sport.scoreInputMode == ScoreInputMode.sets &&
          m.sets.isNotEmpty) {
        centerScore = '${m.homeScore?.toInt() ?? 0} - ${m.awayScore?.toInt() ?? 0}';
      } else if (_tournament.sport.scoreInputMode ==
          ScoreInputMode.chessOutcome) {
        centerScore = m.isDraw
            ? '½ - ½'
            : (m.winnerId == m.homeId ? '1 - 0' : '0 - 1');
      } else {
        centerScore = '${_fmt(m.homeScore)} - ${_fmt(m.awayScore)}';
      }
    }
    final isChess =
        _tournament.sport.scoreInputMode == ScoreInputMode.chessOutcome;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: m.isPlayable ? () => _editMatch(m) : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      m.roundLabel ?? 'Ronda ${m.round}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!m.isCompleted && m.isPlayable)
                        IconButton(
                          tooltip: 'Programar hora y alarma',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            m.scheduledAt != null
                                ? Icons.alarm_on
                                : Icons.alarm_add_outlined,
                            size: 18,
                            color: m.scheduledAt != null
                                ? accent
                                : Colors.grey.shade400,
                          ),
                          onPressed: () => _scheduleMatchDialog(m),
                        ),
                      if (m.isWalkover)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'W.O.',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.amber,
                            ),
                          ),
                        ),
                      if (m.isCompleted)
                        const Icon(
                          Icons.check_circle,
                          size: 16,
                          color: Colors.green,
                        )
                      else if (m.isPlayable)
                        Text(
                          m.hasFirstLegOnly ? 'Vuelta' : 'Anotar',
                          style: TextStyle(
                            fontSize: 11,
                            color: m.hasFirstLegOnly
                                ? Colors.amber
                                : Colors.grey.shade400,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            isChess ? '$homeName ⬜' : homeName,
                            textAlign: TextAlign.end,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: m.winnerId == m.homeId
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: m.winnerId == m.homeId ? accent : null,
                            ),
                          ),
                        ),
                        if (homeP != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: homeP.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: m.isCompleted
                          ? accent.withValues(alpha: 0.16)
                          : Colors.grey.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      centerScore,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: m.isCompleted ? accent : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        if (awayP != null) ...[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: awayP.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            isChess ? '⬛ $awayName' : awayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: m.winnerId == m.awayId
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: m.winnerId == m.awayId ? accent : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (m.sets.isNotEmpty) ...[
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    m.isTwoLegged
                        ? (m.sets.length >= 2
                            ? 'Ida: ${m.sets[0].home}-${m.sets[0].away}  ·  Vuelta: ${m.sets[1].home}-${m.sets[1].away}'
                            : 'Ida: ${m.sets[0].home}-${m.sets[0].away}  ·  Falta Vuelta')
                        : 'Sets: ${m.sets.map((s) => '${s.home}-${s.away}').join('  ·  ')}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
              if (m.scheduledAt != null || m.secondLegScheduledAt != null) ...[
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _formatMatchSchedule(m),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ],
              if (m.notes != null && m.notes!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    m.notes!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatMatchSchedule(MatchRecord m) {
    final appSettings =
        widget.settingsController?.settings ?? const AppSettings();
    final mins = m.reminderMinutesOverride ?? appSettings.defaultReminderMinutes;
    final alarmNote = (!appSettings.matchRemindersEnabled || mins < 0 || m.isCompleted)
        ? ''
        : ' · 🔔 ${NotificationService.formatLeadTime(mins)} antes';

    String fmtOne(DateTime dt, String? venueStr, {String prefix = ''}) {
      final dd = dt.day.toString().padLeft(2, '0');
      final mo = dt.month.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final mi = dt.minute.toString().padLeft(2, '0');
      final v = (venueStr != null && venueStr.isNotEmpty) ? ' · $venueStr' : '';
      return '📅 $prefix$dd/$mo · $hh:$mi$v$alarmNote';
    }

    final parts = <String>[];
    if (m.scheduledAt != null) {
      parts.add(
        fmtOne(
          m.scheduledAt!,
          m.venue,
          prefix: m.isTwoLegged ? 'Ida: ' : '',
        ),
      );
    }
    if (m.isTwoLegged && m.secondLegScheduledAt != null) {
      parts.add(
        fmtOne(
          m.secondLegScheduledAt!,
          m.secondLegVenue,
          prefix: 'Vuelta: ',
        ),
      );
    }
    return parts.join('\n');
  }

  Future<void> _scheduleMatchDialog(MatchRecord m) async {
    final now = DateTime.now();
    var selectedDateTime =
        m.scheduledAt ?? now.add(const Duration(hours: 2));
    final venueCtrl = TextEditingController(text: m.venue ?? '');
    var hasSecondLegSchedule = m.secondLegScheduledAt != null;
    var secondLegDateTime =
        m.secondLegScheduledAt ?? selectedDateTime.add(const Duration(days: 7));
    final secondLegVenueCtrl = TextEditingController(text: m.secondLegVenue ?? '');
    int? reminderOverride = m.reminderMinutesOverride;
    final defaultMins =
        widget.settingsController?.settings.defaultReminderMinutes ?? 60;

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final dd = selectedDateTime.day.toString().padLeft(2, '0');
            final mo = selectedDateTime.month.toString().padLeft(2, '0');
            final yr = selectedDateTime.year;
            final hh = selectedDateTime.hour.toString().padLeft(2, '0');
            final mi = selectedDateTime.minute.toString().padLeft(2, '0');

            final dd2 = secondLegDateTime.day.toString().padLeft(2, '0');
            final mo2 = secondLegDateTime.month.toString().padLeft(2, '0');
            final yr2 = secondLegDateTime.year;
            final hh2 = secondLegDateTime.hour.toString().padLeft(2, '0');
            final mi2 = secondLegDateTime.minute.toString().padLeft(2, '0');

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Programar horario y alarma',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (m.isTwoLegged)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Partido de Ida:',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: selectedDateTime,
                                firstDate: now.subtract(
                                  const Duration(days: 1),
                                ),
                                lastDate: now.add(const Duration(days: 365)),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  selectedDateTime = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    selectedDateTime.hour,
                                    selectedDateTime.minute,
                                  );
                                });
                              }
                            },
                            icon: const Icon(Icons.calendar_today, size: 18),
                            label: Text('$dd/$mo/$yr'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime:
                                    TimeOfDay.fromDateTime(selectedDateTime),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  selectedDateTime = DateTime(
                                    selectedDateTime.year,
                                    selectedDateTime.month,
                                    selectedDateTime.day,
                                    picked.hour,
                                    picked.minute,
                                  );
                                });
                              }
                            },
                            icon: const Icon(Icons.access_time, size: 18),
                            label: Text('$hh:$mi'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: venueCtrl,
                      decoration: InputDecoration(
                        labelText: m.isTwoLegged
                            ? 'Cancha / Sede Ida (opcional)'
                            : 'Cancha / Mesa / Lugar (opcional)',
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                    ),
                    if (m.isTwoLegged) ...[
                      const SizedBox(height: 12),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Programar también horario de Vuelta',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        value: hasSecondLegSchedule,
                        onChanged: (v) =>
                            setModalState(() => hasSecondLegSchedule = v),
                      ),
                      if (hasSecondLegSchedule) ...[
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: secondLegDateTime,
                                    firstDate: now.subtract(
                                      const Duration(days: 1),
                                    ),
                                    lastDate: now.add(const Duration(days: 365)),
                                  );
                                  if (picked != null) {
                                    setModalState(() {
                                      secondLegDateTime = DateTime(
                                        picked.year,
                                        picked.month,
                                        picked.day,
                                        secondLegDateTime.hour,
                                        secondLegDateTime.minute,
                                      );
                                    });
                                  }
                                },
                                icon: const Icon(Icons.calendar_today, size: 18),
                                label: Text('$dd2/$mo2/$yr2'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime: TimeOfDay.fromDateTime(
                                      secondLegDateTime,
                                    ),
                                  );
                                  if (picked != null) {
                                    setModalState(() {
                                      secondLegDateTime = DateTime(
                                        secondLegDateTime.year,
                                        secondLegDateTime.month,
                                        secondLegDateTime.day,
                                        picked.hour,
                                        picked.minute,
                                      );
                                    });
                                  }
                                },
                                icon: const Icon(Icons.access_time, size: 18),
                                label: Text('$hh2:$mi2'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: secondLegVenueCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Cancha / Sede Vuelta (opcional)',
                            prefixIcon: Icon(Icons.place_outlined),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'Alarma / Recordatorio:',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(
                            'Por defecto (${NotificationService.formatLeadTime(defaultMins)})',
                          ),
                          selected: reminderOverride == null,
                          onSelected: (_) =>
                              setModalState(() => reminderOverride = null),
                        ),
                        for (final mins in [15, 30, 60, 120])
                          ChoiceChip(
                            label: Text(
                              '${NotificationService.formatLeadTime(mins)} antes',
                            ),
                            selected: reminderOverride == mins,
                            onSelected: (_) =>
                                setModalState(() => reminderOverride = mins),
                          ),
                        ChoiceChip(
                          label: const Text('Sin alarma'),
                          selected: reminderOverride == -1,
                          onSelected: (_) =>
                              setModalState(() => reminderOverride = -1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(ctx, 'save'),
                      icon: const Icon(Icons.alarm_on),
                      label: const Text('Guardar horario y alarma'),
                    ),
                    if (m.scheduledAt != null || m.secondLegScheduledAt != null) ...[
                      const SizedBox(height: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                        ),
                        onPressed: () => Navigator.pop(ctx, 'clear'),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Quitar horario y alarma'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    final venueText = venueCtrl.text;
    final secondLegVenueText = secondLegVenueCtrl.text;
    venueCtrl.dispose();
    secondLegVenueCtrl.dispose();
    if (action == null || !mounted) return;

    final updated = TournamentEngine.scheduleMatch(
      tournament: _tournament,
      matchId: m.id,
      scheduledAt: action == 'clear' ? null : selectedDateTime,
      venue: action == 'clear' ? null : venueText,
      secondLegScheduledAt:
          (action == 'clear' || !m.isTwoLegged || !hasSecondLegSchedule)
              ? null
              : secondLegDateTime,
      secondLegVenue:
          (action == 'clear' || !m.isTwoLegged || !hasSecondLegSchedule)
              ? null
              : secondLegVenueText,
      reminderMinutesOverride: action == 'clear' ? null : reminderOverride,
    );
    await _saveAndUpdate(updated);

    final settings =
        widget.settingsController?.settings ?? const AppSettings();
    if (action == 'save' &&
        settings.matchRemindersEnabled &&
        (reminderOverride ?? settings.defaultReminderMinutes) >= 0) {
      await NotificationService.requestPermissions();
    }

    final targetMatch = updated.matches.firstWhere((x) => x.id == m.id);
    await NotificationService.scheduleMatchReminder(
      tournament: updated,
      match: targetMatch,
      settings: settings,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          action == 'clear'
              ? 'Horario y alarma eliminados.'
              : 'Horario guardado y recordatorio programado.',
        ),
      ),
    );
  }

  Widget _buildStandingsOrBracketTab() {
    final Widget content;
    if (_tournament.format == TournamentFormat.singleElimination ||
        _tournament.format == TournamentFormat.doubleElimination) {
      content = BracketView(
        tournament: _tournament,
        onMatchTap: _editMatch,
        captureKey: _tableOrBracketCaptureKey,
      );
    } else if (_tournament.format == TournamentFormat.groupsAndPlayoffs) {
      content = Column(
        children: [
          if (_tournament.playoffsGenerated)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Tablas de Grupos')),
                  ButtonSegment(value: true, label: Text('Llaves Finales')),
                ],
                selected: {_showPlayoffBracketInGroups},
                onSelectionChanged: (s) =>
                    setState(() => _showPlayoffBracketInGroups = s.first),
              ),
            ),
          Expanded(
            child: _showPlayoffBracketInGroups
                ? BracketView(
                    tournament: _tournament,
                    onMatchTap: _editMatch,
                    captureKey: _tableOrBracketCaptureKey,
                  )
                : _buildGroupedStandings(),
          ),
        ],
      );
    } else {
      final standings = TournamentEngine.calculateStandings(
        participants: _tournament.participants,
        matches: _tournament.matches,
        sport: _tournament.sport,
      );
      content = _StandingsTableView(
        standings: standings,
        sport: _tournament.sport,
        tournamentName: _tournament.name,
        captureKey: _tableOrBracketCaptureKey,
        onParticipantTap: _showParticipantDetailSheet,
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: _shareCurrentViewAsPng,
                icon: const Icon(Icons.image_outlined, size: 18),
                label: Text(AppLocalizations.of(context).shareImageBtn),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => PdfExportService.shareTournamentPdf(_tournament),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(AppLocalizations.of(context).sharePdfBtn),
              ),
            ],
          ),
        ),
        Expanded(child: content),
      ],
    );
  }

  Future<void> _shareCurrentViewAsPng() async {
    try {
      final ok = await ShareService.shareWidgetAsPng(
        repaintKey: _tableOrBracketCaptureKey,
        fileName: '${_tournament.name}_tabla',
        shareText: '🏆 ${_tournament.name} · Código: ${_tournament.shareCode}',
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo capturar la imagen.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al compartir imagen: $e')),
      );
    }
  }

  Widget _buildGroupedStandings() {
    final groupIds = _tournament.participants
        .map((p) => p.groupId ?? 'A')
        .toSet()
        .toList()
      ..sort();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: RepaintBoundary(
        key: _tableOrBracketCaptureKey,
        child: Container(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final gid in groupIds) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, top: 6),
                  child: Text(
                    'Grupo $gid',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                _StandingsCard(
                  standings: TournamentEngine.calculateStandings(
                    participants: _tournament.participants
                        .where((p) => (p.groupId ?? 'A') == gid)
                        .toList(),
                    matches: _tournament.matches
                        .where(
                          (m) => m.stage == MatchStage.group && m.groupId == gid,
                        )
                        .toList(),
                    sport: _tournament.sport,
                  ),
                  sport: _tournament.sport,
                  highlightTop: _tournament.formatConfig.advancePerGroup,
                  onParticipantTap: _showParticipantDetailSheet,
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildParticipantsTab() {
    final standings = TournamentEngine.calculateStandings(
      participants: _tournament.participants,
      matches: _tournament.matches,
      sport: _tournament.sport,
    );
    final byId = {for (final s in standings) s.participant.id: s};
    final topScorers = TournamentEngine.calculateTopScorers(_tournament);

    return Column(
      children: [
        if (_tournament.isTeamMode)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: SegmentedButton<bool>(
              segments: [
                const ButtonSegment(
                  value: false,
                  label: Text('Equipos'),
                  icon: Icon(Icons.groups, size: 18),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(
                    '${_tournament.sport.scorerRoleLabel} (${topScorers.length})',
                  ),
                  icon: const Icon(Icons.star_outline, size: 18),
                ),
              ],
              selected: {_showTopScorersInTeamTab},
              onSelectionChanged: (s) =>
                  setState(() => _showTopScorersInTeamTab = s.first),
            ),
          ),
        Expanded(
          child: _showTopScorersInTeamTab && _tournament.isTeamMode
              ? (topScorers.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          'Todavía no registraste ${_tournament.sport.scorerRoleLabel.toLowerCase()}. Actívalos al ingresar el marcador de cualquier partido.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: topScorers.length,
                      itemBuilder: (ctx, i) {
                        final sc = topScorers[i];
                        final team = _tournament.participantById(sc.participantId);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: (team?.color ??
                                      _tournament.sport.accentColor)
                                  .withValues(alpha: 0.2),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: team?.color ??
                                      _tournament.sport.accentColor,
                                ),
                              ),
                            ),
                            title: Text(
                              sc.playerName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(team?.name ?? 'Equipo'),
                            trailing: Text(
                              '${sc.count} ${_tournament.sport.scoreUnitLabel.toLowerCase()}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _tournament.sport.accentColor,
                              ),
                            ),
                          ),
                        );
                      },
                    ))
              : Column(
                  children: [
                    if (!_tournament.isOnlineReadOnly &&
                        _tournament.completedPlayableMatches == 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _addParticipantDialog,
                              icon: const Icon(Icons.person_add_alt_1, size: 18),
                              label: const Text('Agregar participante'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final updated =
                                    TournamentEngine.rebuildFixturesBeforeStart(
                                  tournament: _tournament,
                                  participants: _tournament.participants,
                                  shuffleOrder: true,
                                );
                                await _saveAndUpdate(updated);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Fixture re-sorteado.'),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.shuffle, size: 18),
                              label: const Text('Re-sortear'),
                            ),
                            if (_tournament.format ==
                                    TournamentFormat.groupsAndPlayoffs &&
                                _tournament.participants.length >= 4)
                              OutlinedButton.icon(
                                onPressed: _swapGroupsDialog,
                                icon: const Icon(Icons.swap_horiz, size: 18),
                                label: Text(AppLocalizations.of(context).swapGroupsBtn),
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: _tournament.participants.length,
                        itemBuilder: (ctx, i) {
                          final p = _tournament.participants[i];
                          final st = byId[p.id];
                          final canRemove = _tournament.completedPlayableMatches == 0 &&
                              _tournament.participants.length >
                                  (_tournament.format ==
                                          TournamentFormat.groupsAndPlayoffs
                                      ? 4
                                      : 2);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              onTap: () => _showParticipantDetailSheet(p),
                              leading: InkWell(
                                onTap: () => _pickParticipantColor(p),
                                borderRadius: BorderRadius.circular(20),
                                child: CircleAvatar(
                                  backgroundColor:
                                      p.color.withValues(alpha: 0.22),
                                  child: Text(
                                    p.initials,
                                    style: TextStyle(
                                      color: p.color,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      p.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        decoration: p.isDropped
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                  ),
                                  if (p.isDropped) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        AppLocalizations.of(context).withdrawnLabel,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                [
                                  if (p.groupId != null) 'Grupo ${p.groupId}',
                                  if (st != null)
                                    '${st.played} PJ · ${st.wins}G ${st.draws}E ${st.losses}P',
                                ].join(' · '),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (st != null)
                                    Text(
                                      '${_fmt(st.points)} pts',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  if (!_tournament.isOnlineReadOnly) ...[
                                    IconButton(
                                      tooltip: 'Renombrar',
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () => _renameParticipant(p),
                                    ),
                                    if (canRemove)
                                      IconButton(
                                        tooltip: 'Quitar',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 18,
                                        ),
                                        onPressed: () async {
                                          final updated = TournamentEngine
                                              .removeParticipantAndRebuild(
                                            tournament: _tournament,
                                            participantId: p.id,
                                          );
                                          await _saveAndUpdate(updated);
                                        },
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _showParticipantDetailSheet(Participant p) async {
    final standings = TournamentEngine.calculateStandings(
      participants: _tournament.participants,
      matches: _tournament.matches,
      sport: _tournament.sport,
    );
    final st = standings.where((s) => s.participant.id == p.id).firstOrNull;
    final pMatches = _tournament.matches
        .where(
          (m) => !m.isBye && (m.homeId == p.id || m.awayId == p.id),
        )
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: p.color.withValues(alpha: 0.22),
                  child: Text(
                    p.initials,
                    style: TextStyle(
                      color: p.color,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (st != null)
                        Text(
                          '${st.played} PJ · ${st.wins}G ${st.draws}E ${st.losses}P · ${_fmt(st.points)} pts',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (st != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text('Favor: ${_fmt(st.scoreFor)}')),
                  Chip(label: Text('Contra: ${_fmt(st.scoreAgainst)}')),
                  Chip(label: Text('Dif: ${_fmt(st.scoreDiff)}')),
                  if (st.recentForm.isNotEmpty)
                    Chip(label: Text('Racha: ${st.recentForm.join("-")}')),
                ],
              ),
            ],
            if (!_tournament.isOnlineReadOnly) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _renameParticipant(p);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Renombrar'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _pickParticipantColor(p);
                    },
                    icon: const Icon(Icons.palette_outlined, size: 17),
                    label: const Text('Color'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.isDropped ? Colors.green : Colors.redAccent,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _toggleDroppedDialog(p);
                    },
                    icon: Icon(
                      p.isDropped ? Icons.replay : Icons.person_off_outlined,
                      size: 17,
                    ),
                    label: Text(p.isDropped ? 'Reactivar' : 'Retirar del torneo'),
                  ),
                ],
              ),
            ],
            const Divider(height: 24),
            const Text(
              'Partidos',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            if (pMatches.isEmpty)
              const Text('Sin partidos asignados todavía.')
            else
              for (final m in pMatches)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: m.isPlayable
                        ? () {
                            Navigator.pop(ctx);
                            _editMatch(m);
                          }
                        : null,
                    title: Text(
                      '${_tournament.participantById(m.homeId)?.name ?? "TBD"} vs ${_tournament.participantById(m.awayId)?.name ?? "TBD"}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(m.roundLabel ?? 'Ronda ${m.round}'),
                    trailing: Text(
                      m.isCompleted
                          ? '${_fmt(m.homeScore)} - ${_fmt(m.awayScore)}'
                          : (m.hasFirstLegOnly
                              ? 'Ida ${m.sets.first.home}-${m.sets.first.away}'
                              : 'Pend.'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: m.isCompleted
                            ? _tournament.sport.accentColor
                            : Colors.grey,
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleDroppedDialog(Participant p) async {
    if (p.isDropped) {
      final updated = TournamentEngine.toggleParticipantDropped(
        tournament: _tournament,
        participantId: p.id,
        dropped: false,
      );
      await _saveAndUpdate(updated);
      return;
    }

    var forfeitPending = _tournament.format != TournamentFormat.swiss;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Retirar a ${p.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tournament.format == TournamentFormat.swiss
                    ? 'No volverá a ser emparejado en próximas rondas suizas, conservando sus puntos actuales.'
                    : 'Se marcará como retirado del torneo.',
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Dar W.O. en sus partidos pendientes',
                  style: TextStyle(fontSize: 13),
                ),
                value: forfeitPending,
                onChanged: (v) => setDialogState(() => forfeitPending = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar retiro'),
            ),
          ],
        ),
      ),
    );
    if (confirm == true) {
      final updated = TournamentEngine.toggleParticipantDropped(
        tournament: _tournament,
        participantId: p.id,
        dropped: true,
        forfeitPendingMatches: forfeitPending,
      );
      await _saveAndUpdate(updated);
    }
  }

  Future<void> _swapGroupsDialog() async {
    final list = _tournament.participants;
    if (list.length < 2) return;
    var firstId = list.first.id;
    var secondId = list
        .firstWhere(
          (p) => p.groupId != list.first.groupId,
          orElse: () => list[1],
        )
        .id;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Intercambiar grupos'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: firstId,
                decoration: const InputDecoration(labelText: 'Participante 1'),
                items: list
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.id,
                        child: Text('${p.name} (Grupo ${p.groupId ?? "A"})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => firstId = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: secondId,
                decoration: const InputDecoration(labelText: 'Participante 2'),
                items: list
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.id,
                        child: Text('${p.name} (Grupo ${p.groupId ?? "A"})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => secondId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Intercambiar'),
            ),
          ],
        ),
      ),
    );
    if (confirm == true && firstId != secondId) {
      final updated = TournamentEngine.swapParticipantGroups(
        tournament: _tournament,
        participantAId: firstId,
        participantBId: secondId,
      );
      await _saveAndUpdate(updated);
    }
  }

  Future<void> _addParticipantDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Agregar participante'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nombre del equipo o jugador',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      final updated = TournamentEngine.addParticipantAndRebuild(
        tournament: _tournament,
        name: name,
      );
      await _saveAndUpdate(updated);
    }
  }

  Future<void> _bulkScheduleRoundDialog(
    List<String> roundLabels,
    String initialRound,
  ) async {
    if (roundLabels.isEmpty) return;
    var selectedRound = initialRound;
    var startTime = DateTime.now().add(const Duration(hours: 2));
    var intervalMins = 60;
    var fieldCount = 1;
    var onlyUnscheduled = false;
    final prefixCtrl = TextEditingController(text: 'Cancha');

    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final dd = startTime.day.toString().padLeft(2, '0');
          final mo = startTime.month.toString().padLeft(2, '0');
          final hh = startTime.hour.toString().padLeft(2, '0');
          final mi = startTime.minute.toString().padLeft(2, '0');

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 18,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Programar toda una jornada',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRound,
                    decoration: const InputDecoration(labelText: 'Jornada / Ronda'),
                    items: roundLabels
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedRound = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: startTime,
                              firstDate: DateTime.now().subtract(
                                const Duration(days: 1),
                              ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365),
                              ),
                            );
                            if (d != null) {
                              setModalState(() {
                                startTime = DateTime(
                                  d.year,
                                  d.month,
                                  d.day,
                                  startTime.hour,
                                  startTime.minute,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text('$dd/$mo'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final t = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay.fromDateTime(startTime),
                            );
                            if (t != null) {
                              setModalState(() {
                                startTime = DateTime(
                                  startTime.year,
                                  startTime.month,
                                  startTime.day,
                                  t.hour,
                                  t.minute,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text('$hh:$mi'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Intervalo entre partidos:',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [0, 30, 45, 60, 90].map((m) {
                      return ChoiceChip(
                        label: Text(m == 0 ? 'Simultáneos' : '$m min'),
                        selected: intervalMins == m,
                        onSelected: (_) => setModalState(() => intervalMins = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: prefixCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Prefijo sede (ej. Cancha, Mesa)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      DropdownButton<int>(
                        value: fieldCount,
                        items: [1, 2, 3, 4, 5, 6, 7, 8]
                            .map(
                              (n) => DropdownMenuItem(
                                value: n,
                                child: Text('$n ${n == 1 ? "cancha" : "canchas"}'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => fieldCount = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Solo programar partidos sin horario'),
                    value: onlyUnscheduled,
                    onChanged: (v) => setModalState(() => onlyUnscheduled = v),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.event_available),
                    label: const Text('Aplicar horarios y alarmas'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    final prefix = prefixCtrl.text.trim().isEmpty ? 'Cancha' : prefixCtrl.text.trim();
    prefixCtrl.dispose();
    if (confirm != true || !mounted) return;

    final updated = TournamentEngine.scheduleRoundBulk(
      tournament: _tournament,
      roundLabel: selectedRound,
      firstMatchTime: startTime,
      intervalMinutes: intervalMins,
      fieldCount: fieldCount,
      fieldPrefix: prefix,
      onlyUnscheduled: onlyUnscheduled,
    );
    await _saveAndUpdate(updated);
    final settings =
        widget.settingsController?.settings ?? const AppSettings();
    if (settings.matchRemindersEnabled) {
      await NotificationService.requestPermissions();
      await NotificationService.syncTournamentReminders(
        tournament: updated,
        settings: settings,
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Horarios aplicados a $selectedRound.')),
    );
  }

  Future<void> _showChampionCardDialog(Participant champ) async {
    final champKey = GlobalKey();
    final accent = _tournament.sport.accentColor;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.all(16),
        content: RepaintBoundary(
          key: champKey,
          child: Container(
            width: 300,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF0F172A),
                  champ.color.withValues(alpha: 0.35),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.amber, width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.emoji_events, color: Colors.amber, size: 54),
                const SizedBox(height: 8),
                const Text(
                  'CAMPEÓN',
                  style: TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 16),
                CircleAvatar(
                  radius: 34,
                  backgroundColor: champ.color.withValues(alpha: 0.28),
                  child: Text(
                    champ.initials,
                    style: TextStyle(
                      color: champ.color,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  champ.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _tournament.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_tournament.sport.name} · ${_tournament.format.shortLabel}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await ShareService.shareWidgetAsPng(
                repaintKey: champKey,
                fileName: '${_tournament.name}_campeon',
                shareText: '🏆 ¡${champ.name} campeón de ${_tournament.name}!',
              );
            },
            icon: const Icon(Icons.share, size: 18),
            label: const Text('Compartir'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickParticipantColor(Participant p) async {
    if (_tournament.isOnlineReadOnly) return;
    final selected = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Color de ${p.name}'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final hex in Participant.defaultPalette)
              InkWell(
                onTap: () => Navigator.pop(ctx, hex),
                borderRadius: BorderRadius.circular(20),
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: Color(hex),
                  child: p.color.toARGB32() == hex
                      ? const Icon(Icons.check, color: Colors.white)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
    if (selected != null) {
      final updated = TournamentEngine.updateParticipantColor(
        tournament: _tournament,
        participantId: p.id,
        colorValue: selected,
      );
      await _saveAndUpdate(updated);
    }
  }

  Future<void> _renameParticipant(Participant p) async {
    final controller = TextEditingController(text: p.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar participante'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nuevo nombre'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newName != null && newName.isNotEmpty && newName != p.name) {
      final updated = TournamentEngine.renameParticipant(
        tournament: _tournament,
        participantId: p.id,
        newName: newName,
      );
      await _saveAndUpdate(updated);
    }
  }

  String _roleLabel() {
    if (!_tournament.cloudSync.isCreator) {
      return AppLocalizations.of(context).roleFollower;
    }
    if (_tournament.cloudSync.syncMode == 'online_organizer_pin') {
      return 'Admin (PIN)';
    }
    return AppLocalizations.of(context).roleCreator;
  }

  Future<void> _showQuickShareSheet() async {
    final accent = _tournament.sport.accentColor;
    final cs = _tournament.cloudSync;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Compartir "${_tournament.name}"',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          cs.onlineSyncEnabled
                              ? 'En vivo (Supabase) · ${_roleLabel()}'
                              : 'Solo offline local · ${_roleLabel()}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Chip(
                    label: Text(
                      cs.onlineSyncEnabled ? 'LIVE' : 'OFFLINE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: cs.onlineSyncEnabled ? Colors.green : Colors.amber,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (cs.onlineSyncEnabled)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: QrImageView(
                      data: ShareService.buildJoinDeepLink(_tournament.shareCode),
                      version: QrVersions.auto,
                      size: 148,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _tournament.shareCode,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                          color: accent,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Copiar código',
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _tournament.shareCode),
                        );
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Código ${_tournament.shareCode} copiado'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (cs.onlineSyncEnabled)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ShareService.shareLiveInvite(_tournament);
                  },
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Enviar invitación y enlace en vivo'),
                )
              else if (cs.isCreator && _cloudSync.isAvailable)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _publishOnlineDialog();
                  },
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Publicar Online en Vivo'),
                ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.pop(ctx);
                  ShareService.shareTorneoFile(_tournament);
                },
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('Enviar copia offline (.torneo)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        ShareService.shareSummaryText(_tournament);
                      },
                      icon: const Icon(Icons.chat_outlined, size: 18),
                      label: const Text('Resumen'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        PdfExportService.shareTournamentPdf(_tournament);
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('PDF'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Las copias .torneo abren sin internet; si el torneo está en vivo, se actualizarán automáticamente en modo solo lectura (solo editables con PIN).',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShareAndSettingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildOnlineSyncCard(),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Copias Offline (.torneo) y Reportes',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Exporta una copia en formato .torneo para abrirla sin internet en cualquier teléfono. Si el torneo está en vivo, los receptores verán en solo lectura y se sincronizarán apenas tengan conexión (a menos que ingresen tu PIN).',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () =>
                            ShareService.shareTorneoFile(_tournament),
                        icon: const Icon(Icons.file_upload_outlined),
                        label: const Text('Copia .torneo'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            ShareService.shareSummaryText(_tournament),
                        icon: const Icon(Icons.chat_outlined),
                        label: const Text('Resumen WhatsApp'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        PdfExportService.shareTournamentPdf(_tournament),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Exportar reporte completo en PDF'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.wifi_tethering,
                      color: _tournament.sport.accentColor,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Compartir por Red Local (LAN / Wi-Fi / Hotspot)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Enciende un servidor temporal en tu teléfono. Quienes estén en el mismo Wi-Fi o zona Wi-Fi pueden escanear el QR para ver el torneo en vivo y descargar el archivo .torneo.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                if (_lanServer == null || !_lanServer!.isRunning)
                  FilledButton.icon(
                    onPressed: _startingLan ? null : _toggleLanServer,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(
                      _startingLan
                          ? 'Iniciando servidor...'
                          : 'Iniciar Servidor LAN',
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: QrImageView(
                        data: _lanServer!.primaryUrl!,
                        version: QrVersions.auto,
                        size: 170,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final url in _lanServer!.urls)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        url,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.copy),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: url));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('URL copiada')),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _toggleLanServer,
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text('Detener Servidor LAN'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!_tournament.isOnlineReadOnly)
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: const Text(
                    'Editar nombre o descripción',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _tournament.description ?? 'Sin descripción/sede',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _editTournamentInfo,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.copy_all_outlined),
                  title: const Text(
                    'Duplicar como nueva edición',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Crea un torneo nuevo con los mismos participantes y reglas, con marcadores en cero.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _duplicateTournament,
                ),
              ],
            ),
          )
        else
          Card(
            child: ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: const Text(
                'Duplicar como torneo propio',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Crea una copia local editable con los mismos participantes y reglas.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _duplicateTournament,
            ),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.redAccent,
            side: const BorderSide(color: Colors.redAccent),
          ),
          onPressed: _confirmDelete,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Eliminar Torneo del Dispositivo'),
        ),
      ],
    );
  }

  Future<void> _toggleLanServer() async {
    if (_lanServer != null && _lanServer!.isRunning) {
      await _lanServer!.stop();
      setState(() {});
      return;
    }

    setState(() => _startingLan = true);
    try {
      final server = LanShareServer(_tournament);
      await server.start();
      if (!mounted) return;
      setState(() {
        _lanServer = server;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo iniciar LAN: $e')),
      );
    } finally {
      if (mounted) setState(() => _startingLan = false);
    }
  }

  Future<void> _editTournamentInfo() async {
    final nameCtrl = TextEditingController(text: _tournament.name);
    final descCtrl = TextEditingController(text: _tournament.description ?? '');
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar datos del torneo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre del torneo'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Descripción / Sede'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    final newName = nameCtrl.text.trim();
    final newDesc = descCtrl.text.trim();
    nameCtrl.dispose();
    descCtrl.dispose();
    if (save == true && newName.isNotEmpty) {
      await _saveAndUpdate(
        _tournament.copyWith(
          name: newName,
          description: newDesc.isEmpty ? null : newDesc,
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _duplicateTournament() async {
    final dup = TournamentEngine.duplicateTournament(tournament: _tournament);
    await widget.repository.save(dup);
    widget.onDuplicated?.call(dup);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Nueva edición "${dup.name}" creada.')),
    );
  }

  Future<void> _confirmDelete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar torneo'),
        content: Text(
          '¿Seguro que deseas eliminar "${_tournament.name}" de este dispositivo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await NotificationService.cancelTournamentReminders(_tournament);
      await widget.repository.delete(_tournament.id);
      widget.onDeleted(_tournament.id);
      if (mounted) Navigator.pop(context);
    }
  }

  Widget _buildOnlineStatusStrip() {
    final isCreator = _tournament.cloudSync.isCreator;
    final hasError = _lastCloudError != null;
    final color = hasError
        ? Colors.orange
        : (isCreator ? Colors.green : Colors.cyan);
    final lastSync = _tournament.cloudSync.lastSyncedAt;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      color: color.withValues(alpha: 0.14),
      child: Row(
        children: [
          Icon(
            isCreator ? Icons.cloud_done_outlined : Icons.podcasts,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isCreator
                  ? (_cloudSyncBusy
                      ? 'Sincronizando cambios online...'
                      : (hasError || _tournament.cloudSync.pendingCloudSync
                          ? 'Guardado local · pendiente de nube'
                          : (_tournament.cloudSync.syncMode ==
                                  'online_organizer_pin'
                              ? 'Online en vivo · Admin PIN${lastSync != null ? " · ${_fmtClock(lastSync)}" : ""}'
                              : 'Online en vivo${lastSync != null ? " · ${_fmtClock(lastSync)}" : ""}')))
                  : 'Siguiendo en vivo · Solo lectura',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          if (!isCreator) ...[
            if (_cloudSync.isAvailable)
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _cloudSyncBusy ? null : _manualRefreshOnline,
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text('Actualizar', style: TextStyle(fontSize: 12)),
              ),
            if (_tournament.cloudSync.hasRemotePin && _cloudSync.isAvailable)
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _cloudSyncBusy ? null : _unlockWithPinDialog,
                icon: const Icon(Icons.lock_open, size: 15),
                label: const Text('PIN', style: TextStyle(fontSize: 12)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildOnlineSyncCard() {
    final cs = _tournament.cloudSync;
    final accent = _tournament.sport.accentColor;
    final available = _cloudSync.isAvailable;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  cs.onlineSyncEnabled ? Icons.cloud_done : Icons.cloud_outlined,
                  color: cs.onlineSyncEnabled ? Colors.green : Colors.amber,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sincronización Online en Vivo (Supabase)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                Chip(
                  label: Text(
                    '${_roleLabel()} · ${cs.onlineSyncEnabled ? "En vivo" : "Offline"}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: cs.onlineSyncEnabled ? Colors.green : Colors.amber,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      _tournament.shareCode,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: accent,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Copiar código',
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: _tournament.shareCode),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Código ${_tournament.shareCode} copiado'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'Enviar invitación',
                    onPressed: () => ShareService.shareLiveInvite(_tournament),
                    icon: const Icon(Icons.send_outlined),
                  ),
                ],
              ),
            ),
            if (cs.onlineSyncEnabled) ...[
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: QrImageView(
                    data: ShareService.buildJoinDeepLink(_tournament.shareCode),
                    version: QrVersions.auto,
                    size: 148,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  'Escanea este QR o ingresa ${_tournament.shareCode} en Inicio',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (!cs.onlineSyncEnabled) ...[
              const Text(
                'Este torneo está guardado solo en tu dispositivo. Activa la nube para que cualquiera pueda verlo en tiempo real con el código o el QR.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: (!available || _cloudSyncBusy)
                    ? null
                    : _publishOnlineDialog,
                icon: _cloudSyncBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  available
                      ? 'Publicar Online en Vivo'
                      : 'Servicio online no disponible',
                ),
              ),
            ] else if (cs.isCreator) ...[
              Text(
                '${(cs.organizerPin != null && cs.organizerPin!.isNotEmpty) || cs.hasRemotePin ? "PIN de co-organizador activo${cs.organizerPin != null ? " (${cs.organizerPin})" : ""}. Otros árbitros también reciben y publican en tiempo real." : "Sin PIN compartido (solo este dispositivo puede editar; los demás solo ven)."}'
                '${cs.lastSyncedAt != null ? "\nÚltima sincronización: ${_fmtClock(cs.lastSyncedAt!)}" : ""}',
                style: const TextStyle(fontSize: 13),
              ),
              if (_lastCloudError != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Último aviso: $_lastCloudError',
                  style: const TextStyle(color: Colors.orange, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: accent),
                    onPressed: (!available || _cloudSyncBusy)
                        ? null
                        : () => _pushToCloudSilently(_tournament),
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Sincronizar ahora'),
                  ),
                  if (cs.syncMode == 'online_organizer_pin')
                    OutlinedButton.icon(
                      onPressed: (!available || _cloudSyncBusy)
                          ? null
                          : _manualRefreshOnline,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Traer de nube'),
                    ),
                  OutlinedButton.icon(
                    onPressed: (!available || _cloudSyncBusy)
                        ? null
                        : _configurePinDialog,
                    icon: const Icon(Icons.pin_outlined, size: 18),
                    label: Text(
                      cs.hasRemotePin || (cs.organizerPin?.isNotEmpty ?? false)
                          ? 'Cambiar PIN'
                          : 'Agregar PIN',
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                    ),
                    onPressed: (!available || _cloudSyncBusy)
                        ? null
                        : _unpublishOnlineDialog,
                    icon: const Icon(Icons.cloud_off_outlined, size: 18),
                    label: const Text('Pasar a solo offline'),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Estás viendo la versión en vivo publicada por el organizador (${_tournament.shareCode}). Los resultados y horarios se actualizan automáticamente en tu teléfono.'
                '${cs.lastSyncedAt != null ? "\nÚltima actualización: ${_fmtClock(cs.lastSyncedAt!)}" : ""}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: (!available || _cloudSyncBusy)
                        ? null
                        : _manualRefreshOnline,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Actualizar ahora'),
                  ),
                  if (cs.hasRemotePin)
                    OutlinedButton.icon(
                      onPressed: (!available || _cloudSyncBusy)
                          ? null
                          : _unlockWithPinDialog,
                      icon: const Icon(Icons.lock_open, size: 18),
                      label: const Text('Desbloquear con PIN'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _publishOnlineDialog() async {
    var chosenPin = '';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publicar torneo online'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Se publicará con el código ${_tournament.shareCode} para que cualquiera pueda verlo en tiempo real.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextFormField(
              keyboardType: TextInputType.number,
              maxLength: 8,
              onChanged: (v) => chosenPin = v,
              decoration: const InputDecoration(
                labelText: 'PIN de organizador (opcional)',
                hintText: 'Ej. 1234 para otro árbitro',
                helperText:
                    'Déjalo vacío si solo editarás desde este teléfono.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Publicar'),
          ),
        ],
      ),
    );
    chosenPin = chosenPin.trim();
    if (confirm != true || !mounted) return;

    await _pushToCloudSilently(
      _tournament,
      newPin: chosenPin.isEmpty ? '' : chosenPin,
    );
    _configureCloudWatcher();
    if (!mounted) return;
    if (_lastCloudError == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Publicado online con código ${_tournament.shareCode}.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo publicar online: $_lastCloudError'),
        ),
      );
    }
  }

  Future<void> _configurePinDialog() async {
    var pinText = _tournament.cloudSync.organizerPin ?? '';
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN de co-organizador'),
        content: TextFormField(
          initialValue: pinText,
          keyboardType: TextInputType.number,
          maxLength: 8,
          onChanged: (v) => pinText = v,
          decoration: const InputDecoration(
            labelText: 'Nuevo PIN (4 a 8 dígitos)',
            hintText: 'Ej. 4820',
          ),
        ),
        actions: [
          if (_tournament.cloudSync.hasRemotePin ||
              (_tournament.cloudSync.organizerPin?.isNotEmpty ?? false))
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'clear'),
              child: const Text('Quitar PIN'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    pinText = pinText.trim();
    if (action == null || action == 'cancel' || !mounted) return;

    if (action == 'clear') {
      await _pushToCloudSilently(_tournament, newPin: '');
    } else if (pinText.isNotEmpty) {
      await _pushToCloudSilently(_tournament, newPin: pinText);
    }
  }

  Future<void> _unlockWithPinDialog() async {
    var pinValue = '';
    final pin = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modo organizador'),
        content: TextFormField(
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 8,
          onChanged: (v) => pinValue = v,
          decoration: const InputDecoration(
            labelText: 'Ingresa el PIN del organizador',
            prefixIcon: Icon(Icons.lock_outline),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, pinValue.trim()),
            child: const Text('Desbloquear'),
          ),
        ],
      ),
    );
    if (pin == null || pin.isEmpty || !mounted) return;

    setState(() => _cloudSyncBusy = true);
    try {
      final ok = await _cloudSync.verifyOrganizerPin(
        shareCode: _tournament.shareCode,
        pin: pin,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _cloudSyncBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PIN incorrecto.')),
        );
        return;
      }

      final unlocked = _tournament.copyWith(
        cloudSync: _tournament.cloudSync.copyWith(
          isCreator: true,
          organizerPin: pin,
          hasRemotePin: true,
          syncMode: 'online_organizer_pin',
        ),
      );
      await _saveAndUpdate(unlocked, skipCloudPush: true);
      _configureCloudWatcher();
      if (!mounted) return;
      setState(() => _cloudSyncBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Modo organizador desbloqueado. Ya puedes editar marcadores.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _cloudSyncBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al verificar PIN: $e')),
      );
    }
  }

  Future<void> _manualRefreshOnline() async {
    if (!_cloudSync.isAvailable) return;
    setState(() => _cloudSyncBusy = true);
    try {
      final remote = await _cloudSync.fetchByShareCode(_tournament.shareCode);
      if (remote != null) {
        await _handleRemoteSnapshot(remote);
      }
      if (!mounted) return;
      setState(() => _cloudSyncBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            remote != null
                ? 'Torneo actualizado desde la nube.'
                : 'El torneo ya no está publicado en la nube.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cloudSyncBusy = false;
        _lastCloudError = e.toString();
      });
    }
  }

  Future<void> _unpublishOnlineDialog() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar torneo de la nube'),
        content: const Text(
          'Tu copia local en este teléfono seguirá intacta, pero los espectadores dejarán de recibir actualizaciones en vivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _cloudSyncBusy = true);
    try {
      await _cloudSync.unpublishTournament(_tournament);
      final localOnly = _tournament.copyWith(
        cloudSync: _tournament.cloudSync.copyWith(
          onlineSyncEnabled: false,
          pendingCloudSync: false,
          syncMode: 'local_only',
        ),
      );
      await _saveAndUpdate(localOnly, skipCloudPush: true);
      _configureCloudWatcher();
      if (!mounted) return;
      setState(() {
        _cloudSyncBusy = false;
        _lastCloudError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Torneo desconectado de la nube.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cloudSyncBusy = false;
        _lastCloudError = e.toString();
      });
    }
  }

  String _fmtClock(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _fmt(double? v) {
    if (v == null) return '-';
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }
}

class _StandingsTableView extends StatelessWidget {
  final List<StandingEntry> standings;
  final SportConfig sport;
  final String tournamentName;
  final GlobalKey? captureKey;
  final ValueChanged<Participant>? onParticipantTap;

  const _StandingsTableView({
    required this.standings,
    required this.sport,
    required this.tournamentName,
    this.captureKey,
    this.onParticipantTap,
  });

  @override
  Widget build(BuildContext context) {
    final tableBlock = Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StandingsCard(
            standings: standings,
            sport: sport,
            onParticipantTap: onParticipantTap,
          ),
          const SizedBox(height: 10),
          Text(
            'Desempate: ${sport.tiebreakers.map((t) => t.label).join(' → ')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      child: captureKey != null
          ? RepaintBoundary(key: captureKey, child: tableBlock)
          : tableBlock,
    );
  }
}

class _StandingsCard extends StatelessWidget {
  final List<StandingEntry> standings;
  final SportConfig sport;
  final int highlightTop;
  final ValueChanged<Participant>? onParticipantTap;

  const _StandingsCard({
    required this.standings,
    required this.sport,
    this.highlightTop = 0,
    this.onParticipantTap,
  });

  @override
  Widget build(BuildContext context) {
    final showBuchholz = sport.tiebreakers.contains(TiebreakerType.buchholz);
    final showSb = sport.tiebreakers.contains(TiebreakerType.sonnebornBerger);
    final showSets = sport.scoreInputMode == ScoreInputMode.sets;
    final isChess = sport.scoreInputMode == ScoreInputMode.chessOutcome;

    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 12,
          horizontalMargin: 12,
          columns: [
            const DataColumn(label: Text('#')),
            const DataColumn(label: Text('Participante')),
            const DataColumn(label: Text('PJ'), numeric: true),
            const DataColumn(label: Text('G'), numeric: true),
            if (sport.allowDraws)
              const DataColumn(label: Text('E'), numeric: true),
            const DataColumn(label: Text('P'), numeric: true),
            if (showSets)
              const DataColumn(label: Text('DS'), numeric: true),
            if (!isChess) ...[
              const DataColumn(label: Text('GF'), numeric: true),
              const DataColumn(label: Text('GC'), numeric: true),
              const DataColumn(label: Text('DIF'), numeric: true),
            ],
            if (showBuchholz)
              const DataColumn(label: Text('BHZ'), numeric: true),
            if (showSb)
              const DataColumn(label: Text('SB'), numeric: true),
            const DataColumn(label: Text('Racha')),
            const DataColumn(label: Text('PTS'), numeric: true),
          ],
          rows: [
            for (var i = 0; i < standings.length; i++)
              DataRow(
                color: highlightTop > 0 && i < highlightTop
                    ? WidgetStatePropertyAll(
                        sport.accentColor.withValues(alpha: 0.1),
                      )
                    : null,
                cells: [
                  DataCell(
                    Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: highlightTop > 0 && i < highlightTop
                            ? sport.accentColor
                            : null,
                      ),
                    ),
                  ),
                  DataCell(
                    onTap: onParticipantTap != null
                        ? () => onParticipantTap!(standings[i].participant)
                        : null,
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: standings[i].participant.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              standings[i].participant.isDropped
                                  ? '${standings[i].participant.name} (Ret.)'
                                  : standings[i].participant.name,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: standings[i].participant.isDropped
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  DataCell(Text('${standings[i].played}')),
                  DataCell(Text('${standings[i].wins}')),
                  if (sport.allowDraws) DataCell(Text('${standings[i].draws}')),
                  DataCell(Text('${standings[i].losses}')),
                  if (showSets) DataCell(Text('${standings[i].setsDiff}')),
                  if (!isChess) ...[
                    DataCell(Text(_fmtNum(standings[i].scoreFor))),
                    DataCell(Text(_fmtNum(standings[i].scoreAgainst))),
                    DataCell(Text(_fmtNum(standings[i].scoreDiff))),
                  ],
                  if (showBuchholz)
                    DataCell(Text(_fmtNum(standings[i].buchholz))),
                  if (showSb)
                    DataCell(Text(_fmtNum(standings[i].sonnebornBerger))),
                  DataCell(
                    standings[i].recentForm.isEmpty
                        ? const Text('-')
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final r in standings[i].recentForm)
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: r == 'W'
                                        ? Colors.green
                                        : (r == 'D'
                                            ? Colors.amber
                                            : Colors.redAccent),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  DataCell(
                    Text(
                      _fmtNum(standings[i].points),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: sport.accentColor,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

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
  bool _cloudSyncBusy = false;
  String? _lastCloudError;
  final GlobalKey _tableOrBracketCaptureKey = GlobalKey();

  CloudSyncService get _cloudSync =>
      widget.cloudSyncService ?? const CloudSyncPlaceholder();

  @override
  void initState() {
    super.initState();
    _tournament = widget.tournament;
    _showPlayoffBracketInGroups = _tournament.playoffsGenerated;
    _configureCloudWatcher();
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
    if (_tournament.isOnlineReadOnly && _cloudSync.isAvailable) {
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
    if (!mounted || _tournament.cloudSync.isCreator) return;
    final previous = _tournament;
    final normalized = incoming.copyWith(
      cloudSync: incoming.cloudSync.forPublicSharing().copyWith(
        onlineSyncEnabled: true,
        cloudTournamentId: _tournament.shareCode,
        lastSyncedAt: DateTime.now(),
        syncMode: 'online_follower',
      ),
    );

    if (widget.activityFeedController != null) {
      await widget.activityFeedController!.recordDiff(
        previous: previous,
        incoming: normalized,
        settings: widget.settingsController?.settings ?? const AppSettings(),
        dispatchSystemNotification: true,
      );
    }

    await widget.repository.save(normalized);
    await NotificationService.syncTournamentReminders(
      tournament: normalized,
      settings: widget.settingsController?.settings ?? const AppSettings(),
    );
    if (!mounted) return;
    setState(() {
      _tournament = normalized;
      _lastCloudError = null;
      if (normalized.playoffsGenerated) {
        _showPlayoffBracketInGroups = true;
      }
    });
    _lanServer?.updateTournament(normalized);
    widget.onUpdated(normalized);
  }

  Future<void> _saveAndUpdate(
    Tournament updated, {
    bool skipCloudPush = false,
  }) async {
    setState(() => _tournament = updated);
    _lanServer?.updateTournament(updated);
    await widget.repository.save(updated);
    widget.onUpdated(updated);
    if (!skipCloudPush &&
        updated.cloudSync.onlineSyncEnabled &&
        updated.cloudSync.isCreator &&
        _cloudSync.isAvailable) {
      unawaited(_pushToCloudSilently(updated));
    }
  }

  Future<void> _pushToCloudSilently(Tournament t, {String? newPin}) async {
    if (!_cloudSync.isAvailable || !t.cloudSync.isCreator) return;
    if (mounted) {
      setState(() {
        _cloudSyncBusy = true;
        _lastCloudError = null;
      });
    }
    try {
      final synced = await _cloudSync.pushTournament(t, newPin: newPin);
      if (!mounted) return;
      // Preserve any newer local edits while updating sync metadata
      final merged = _tournament.copyWith(cloudSync: synced.cloudSync);
      setState(() {
        _tournament = merged;
        _cloudSyncBusy = false;
        _lastCloudError = null;
      });
      await widget.repository.save(merged);
      widget.onUpdated(merged);
    } catch (e) {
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
    final res = await showScoreEditorDialog(
      context: context,
      tournament: _tournament,
      match: match,
      walkoverWinScore:
          widget.settingsController?.settings.walkoverWinScore ?? 3,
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
              tooltip: 'Compartir archivo .torneo',
              onPressed: () => ShareService.shareTorneoFile(_tournament),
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

    final filtered = allNonBye.where((m) {
      final lbl = m.roundLabel ?? 'Ronda ${m.round}';
      if (activeRound != 'all' && lbl != activeRound) return false;
      if (_matchFilter == 'pending') return !m.isCompleted;
      if (_matchFilter == 'completed') return m.isCompleted;
      return true;
    }).toList();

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
                        activeRound == 'all' ? roundLabels.first : activeRound,
                      ),
                    ),
                  ),
                if (roundLabels.length > 1) ...[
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
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('No hay partidos en este filtro.')),
          )
        else
          for (final m in filtered) _buildMatchTile(m),
      ],
    );
  }

  Widget _buildMatchTile(MatchRecord m) {
    final homeP = _tournament.participantById(m.homeId);
    final awayP = _tournament.participantById(m.awayId);
    final homeName = homeP?.name ?? 'Por definir';
    final awayName = awayP?.name ?? 'Por definir';
    final accent = _tournament.sport.accentColor;

    String centerScore = 'vs';
    if (m.isCompleted) {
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
                      if (m.isCompleted)
                        const Icon(
                          Icons.check_circle,
                          size: 16,
                          color: Colors.green,
                        )
                      else if (m.isPlayable)
                        Text(
                          'Anotar',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade400,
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
                            homeName,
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
                            awayName,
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
                    m.isTwoLegged && m.sets.length >= 2
                        ? 'Ida: ${m.sets[0].home}-${m.sets[0].away}  ·  Vuelta: ${m.sets[1].home}-${m.sets[1].away}'
                        : 'Sets: ${m.sets.map((s) => '${s.home}-${s.away}').join('  ·  ')}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
              if (m.scheduledAt != null) ...[
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _formatMatchSchedule(m),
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
    final dt = m.scheduledAt!;
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    final venue = (m.venue != null && m.venue!.isNotEmpty) ? ' · ${m.venue}' : '';
    final appSettings =
        widget.settingsController?.settings ?? const AppSettings();
    final mins = m.reminderMinutesOverride ?? appSettings.defaultReminderMinutes;
    final alarmNote = (!appSettings.matchRemindersEnabled || mins < 0 || m.isCompleted)
        ? ''
        : ' · 🔔 ${NotificationService.formatLeadTime(mins)} antes';
    return '📅 $dd/$mo · $hh:$mi$venue$alarmNote';
  }

  Future<void> _scheduleMatchDialog(MatchRecord m) async {
    final now = DateTime.now();
    var selectedDateTime =
        m.scheduledAt ?? now.add(const Duration(hours: 2));
    final venueCtrl = TextEditingController(text: m.venue ?? '');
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
                      decoration: const InputDecoration(
                        labelText: 'Cancha / Mesa / Lugar (opcional)',
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                    ),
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
                    if (m.scheduledAt != null) ...[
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
    venueCtrl.dispose();
    if (action == null || !mounted) return;

    final updated = TournamentEngine.scheduleMatch(
      tournament: _tournament,
      matchId: m.id,
      scheduledAt: action == 'clear' ? null : selectedDateTime,
      venue: action == 'clear' ? null : venueText,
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
    Widget content;
    if (_tournament.format == TournamentFormat.singleElimination ||
        _tournament.format == TournamentFormat.doubleElimination) {
      content = BracketView(
        tournament: _tournament,
        onMatchTap: _editMatch,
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
        Expanded(
          child: RepaintBoundary(
            key: _tableOrBracketCaptureKey,
            child: Container(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: content,
            ),
          ),
        ),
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

    return ListView(
      padding: const EdgeInsets.all(14),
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
                  .where((m) => m.stage == MatchStage.group && m.groupId == gid)
                  .toList(),
              sport: _tournament.sport,
            ),
            sport: _tournament.sport,
            highlightTop: _tournament.formatConfig.advancePerGroup,
          ),
          const SizedBox(height: 12),
        ],
      ],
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
                  label: Text('Goleadores (${topScorers.length})'),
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
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Text(
                          'Todavía no registraste goleadores o anotadores. Actívalos al ingresar el marcador de cualquier partido.',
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
                              title: Text(
                                p.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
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
                        items: [1, 2, 3, 4]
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
                  const SizedBox(height: 18),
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

  Widget _buildShareAndSettingsTab() {
    final isCreator = _tournament.cloudSync.isCreator;
    final accent = _tournament.sport.accentColor;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.qr_code_2, color: accent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Código identificador del torneo',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Chip(
                      label: Text(
                        isCreator ? 'Creador' : 'Seguidor',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isCreator ? accent : Colors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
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
                              content: Text(
                                'Código ${_tournament.shareCode} copiado',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isCreator
                      ? 'Eres el creador de este torneo. En el modo online solo tú podrás publicar resultados; los demás usarán este código para verlo y recibir actualizaciones automáticas.'
                      : 'Importaste este torneo como seguidor. Cuando se active la sincronización online, los resultados publicados por el creador se actualizarán automáticamente con este código.',
                  style: Theme.of(context).textTheme.bodySmall,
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
                const Text(
                  'Compartir Torneo (.torneo)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Exporta este torneo en formato propio .torneo para enviarlo por WhatsApp, Telegram o Nearby Share y que cualquiera lo importe en su app.',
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
                        label: const Text('Enviar .torneo'),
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
        const SizedBox(height: 12),
        _buildOnlineSyncCard(),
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
                      : (hasError
                          ? 'Guardado local · pendiente de nube'
                          : 'Online en vivo${lastSync != null ? " · ${_fmtClock(lastSync)}" : ""}'))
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
                    cs.onlineSyncEnabled ? 'En vivo' : 'Offline',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: cs.onlineSyncEnabled ? Colors.green : Colors.amber,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!cs.onlineSyncEnabled) ...[
              const Text(
                'Publica este torneo en la nube para que jugadores y espectadores lo sigan en tiempo real con el código identificador y reciban notificaciones al instante.',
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
                'Código público: ${_tournament.shareCode}\n'
                '${(cs.organizerPin != null && cs.organizerPin!.isNotEmpty) || cs.hasRemotePin ? "PIN de co-organizador activo${cs.organizerPin != null ? " (${cs.organizerPin})" : ""}." : "Sin PIN compartido (solo este dispositivo puede editar)."}'
                '${cs.lastSyncedAt != null ? "\nÚltimo envío: ${_fmtClock(cs.lastSyncedAt!)}" : ""}',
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
                    label: const Text('Quitar de la nube'),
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
          syncMode: 'local_only',
        ),
      );
      await _saveAndUpdate(localOnly, skipCloudPush: true);
      if (!mounted) return;
      setState(() => _cloudSyncBusy = false);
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

  const _StandingsTableView({
    required this.standings,
    required this.sport,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _StandingsCard(standings: standings, sport: sport),
        const SizedBox(height: 10),
        Text(
          'Desempate: ${sport.tiebreakers.map((t) => t.label).join(' → ')}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _StandingsCard extends StatelessWidget {
  final List<StandingEntry> standings;
  final SportConfig sport;
  final int highlightTop;

  const _StandingsCard({
    required this.standings,
    required this.sport,
    this.highlightTop = 0,
  });

  @override
  Widget build(BuildContext context) {
    final showBuchholz = sport.tiebreakers.contains(TiebreakerType.buchholz);
    final showSets = sport.scoreInputMode == ScoreInputMode.sets;

    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 14,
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
            if (!showBuchholz)
              const DataColumn(label: Text('DIF'), numeric: true)
            else
              const DataColumn(label: Text('BHZ'), numeric: true),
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
                              standings[i].participant.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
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
                  if (!showBuchholz)
                    DataCell(Text(_fmtNum(standings[i].scoreDiff)))
                  else
                    DataCell(Text(_fmtNum(standings[i].buchholz))),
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

import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/tournament_event.dart';
import '../services/activity_feed_service.dart';

class ActivityFeedScreen extends StatefulWidget {
  final ActivityFeedController controller;
  final ValueChanged<String>? onOpenTournamentId;

  const ActivityFeedScreen({
    super.key,
    required this.controller,
    this.onOpenTournamentId,
  });

  @override
  State<ActivityFeedScreen> createState() => _ActivityFeedScreenState();
}

class _ActivityFeedScreenState extends State<ActivityFeedScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.markAllRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final events = widget.controller.events;
        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.activityTitle),
            actions: [
              if (events.isNotEmpty)
                IconButton(
                  tooltip: 'Limpiar historial',
                  onPressed: () => widget.controller.clearAll(),
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
            ],
          ),
          body: events.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      l10n.activityEmpty,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: events.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final ev = events[i];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              _colorForType(ev.type).withValues(alpha: 0.18),
                          child: Icon(
                            _iconForType(ev.type),
                            color: _colorForType(ev.type),
                          ),
                        ),
                        title: Text(
                          ev.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(ev.body),
                            const SizedBox(height: 4),
                            Text(
                              '${ev.shareCode} · ${_formatTime(ev.createdAt)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        onTap: widget.onOpenTournamentId == null
                            ? null
                            : () {
                                Navigator.pop(context);
                                widget.onOpenTournamentId!(ev.tournamentId);
                              },
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  IconData _iconForType(TournamentEventType type) {
    switch (type) {
      case TournamentEventType.newResult:
        return Icons.sports_score;
      case TournamentEventType.resultUpdated:
        return Icons.edit_note;
      case TournamentEventType.scheduleChanged:
        return Icons.schedule;
      case TournamentEventType.newRoundOrPlayoffs:
        return Icons.account_tree_outlined;
      case TournamentEventType.championCrowned:
        return Icons.emoji_events;
    }
  }

  Color _colorForType(TournamentEventType type) {
    switch (type) {
      case TournamentEventType.newResult:
        return const Color(0xFF10B981);
      case TournamentEventType.resultUpdated:
        return const Color(0xFF38BDF8);
      case TournamentEventType.scheduleChanged:
        return Colors.orangeAccent;
      case TournamentEventType.newRoundOrPlayoffs:
        return Colors.purpleAccent;
      case TournamentEventType.championCrowned:
        return Colors.amber;
    }
  }

  String _formatTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mo $hh:$mi';
  }
}

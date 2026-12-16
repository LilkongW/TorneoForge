import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/app_links.dart';
import '../l10n/app_localizations.dart';
import '../models/app_settings.dart';
import '../models/sport_config.dart';
import '../models/tournament_event.dart';
import '../models/tournament_models.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/storage_service.dart';
import '../services/update_service.dart';
import 'help_guide_screen.dart';

class SettingsScreen extends StatefulWidget {
  final SettingsController settingsController;
  final LocalTournamentRepository repository;
  final VoidCallback onTournamentsChanged;

  const SettingsScreen({
    super.key,
    required this.settingsController,
    required this.repository,
    required this.onTournamentsChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  PackageInfo? _packageInfo;
  bool _checkingUpdate = false;
  bool _backingUp = false;

  @override
  void initState() {
    super.initState();
    AppUpdateService.getPackageInfo().then((info) {
      if (mounted) setState(() => _packageInfo = info);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final s = widget.settingsController.settings;
        final allSports = [...SportPresets.all, ...s.customSports];
        final selectedSport = allSports.any((sp) => sp.id == s.defaultSportId)
            ? s.defaultSportId
            : 'football';

        return Scaffold(
          appBar: AppBar(title: Text(l10n.settingsTitle)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _SectionTitle(l10n.settingsAppearance),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsThemeLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<AppThemePreference>(
                        segments: [
                          ButtonSegment(
                            value: AppThemePreference.system,
                            icon: const Icon(Icons.brightness_auto, size: 18),
                            label: Text(l10n.settingsThemeAuto),
                          ),
                          ButtonSegment(
                            value: AppThemePreference.dark,
                            icon: const Icon(Icons.dark_mode, size: 18),
                            label: Text(l10n.settingsThemeDark),
                          ),
                          ButtonSegment(
                            value: AppThemePreference.light,
                            icon: const Icon(Icons.light_mode, size: 18),
                            label: Text(l10n.settingsThemeLight),
                          ),
                        ],
                        selected: {s.themePreference},
                        onSelectionChanged: (sel) {
                          widget.settingsController.update(
                            s.copyWith(themePreference: sel.first),
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        initialValue: s.localeCode,
                        decoration: InputDecoration(
                          labelText: l10n.settingsLanguageTitle,
                          prefixIcon: const Icon(Icons.translate),
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(l10n.settingsLanguageAuto),
                          ),
                          DropdownMenuItem<String?>(
                            value: 'es',
                            child: Text(l10n.settingsLanguageEs),
                          ),
                          DropdownMenuItem<String?>(
                            value: 'en',
                            child: Text(l10n.settingsLanguageEn),
                          ),
                          DropdownMenuItem<String?>(
                            value: 'pt',
                            child: Text(l10n.settingsLanguagePt),
                          ),
                        ],
                        onChanged: (val) {
                          widget.settingsController.update(
                            s.copyWith(localeCode: val),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle(l10n.settingsCreationDefaults),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selectedSport,
                        decoration: const InputDecoration(
                          labelText: 'Deporte predeterminado',
                        ),
                        items: allSports
                            .where((sp) => !sp.isCustom || sp.id != 'custom')
                            .map(
                              (sp) => DropdownMenuItem(
                                value: sp.id,
                                child: Text(sp.name),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            widget.settingsController.update(
                              s.copyWith(defaultSportId: val),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<TournamentFormat>(
                        initialValue: s.defaultFormat,
                        decoration: const InputDecoration(
                          labelText: 'Formato predeterminado',
                        ),
                        items: TournamentFormat.values
                            .map(
                              (f) => DropdownMenuItem(
                                value: f,
                                child: Text(f.label),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            widget.settingsController.update(
                              s.copyWith(defaultFormat: val),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Modo Equipos por defecto'),
                        subtitle: const Text(
                          'Desactívalo si creas torneos individuales con más frecuencia',
                        ),
                        value: s.defaultIsTeamMode,
                        onChanged: (v) {
                          widget.settingsController.update(
                            s.copyWith(defaultIsTeamMode: v),
                          );
                        },
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Publicar torneos online por defecto'),
                        subtitle: const Text(
                          'Sube torneos nuevos a la nube para verlos en vivo y guarda copia offline local',
                        ),
                        value: s.defaultOnlineSync,
                        onChanged: (v) {
                          widget.settingsController.update(
                            s.copyWith(defaultOnlineSync: v),
                          );
                        },
                      ),
                      const Divider(),
                      Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Marcador por W.O. (ausencia)',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  'Puntos/goles asignados al ganador por W.O.',
                                  style: TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          IconButton.filledTonal(
                            onPressed: s.walkoverWinScore > 1
                                ? () => widget.settingsController.update(
                                      s.copyWith(
                                        walkoverWinScore: s.walkoverWinScore - 1,
                                      ),
                                    )
                                : null,
                            icon: const Icon(Icons.remove, size: 18),
                          ),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '${s.walkoverWinScore}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          IconButton.filledTonal(
                            onPressed: s.walkoverWinScore < 20
                                ? () => widget.settingsController.update(
                                      s.copyWith(
                                        walkoverWinScore: s.walkoverWinScore + 1,
                                      ),
                                    )
                                : null,
                            icon: const Icon(Icons.add, size: 18),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (s.customSports.isNotEmpty) ...[
                const SizedBox(height: 16),
                _SectionTitle('Mis deportes guardados'),
                Card(
                  child: Column(
                    children: [
                      for (final cs in s.customSports)
                        ListTile(
                          leading: Icon(cs.icon, color: cs.accentColor),
                          title: Text(cs.name),
                          subtitle: Text(
                            '${cs.scoreUnitLabel} · V:${_fmt(cs.winPoints)} E:${_fmt(cs.drawPoints)} D:${_fmt(cs.lossPoints)}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () =>
                                widget.settingsController.deleteCustomSport(cs.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _SectionTitle('Respaldo de datos'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cloud_download_outlined),
                      title: const Text('Exportar respaldo completo'),
                      subtitle: const Text(
                        'Guarda todos tus torneos y deportes personalizados en un archivo .torneobackup',
                      ),
                      trailing: _backingUp
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _backingUp ? null : _exportBackup,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.restore),
                      title: const Text('Restaurar respaldo (.torneobackup)'),
                      subtitle: const Text(
                        'Recupera torneos y plantillas desde un archivo de respaldo',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _backingUp ? null : _importBackup,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle('Notificaciones y Alarmas'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Recordatorios de partidos'),
                      subtitle: const Text(
                        'Avisa antes de la hora programada de cada partido',
                      ),
                      value: s.matchRemindersEnabled,
                      onChanged: (v) async {
                        if (v) {
                          await NotificationService.requestPermissions();
                        }
                        await widget.settingsController.update(
                          s.copyWith(matchRemindersEnabled: v),
                        );
                        final all = await widget.repository.loadAll();
                        for (final t in all) {
                          await NotificationService.syncTournamentReminders(
                            tournament: t,
                            settings: widget.settingsController.settings,
                          );
                        }
                      },
                    ),
                    if (s.matchRemindersEnabled) ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Anticipación predeterminada de la alarma',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [15, 30, 60, 120].map((mins) {
                                return ChoiceChip(
                                  label: Text(
                                    '${NotificationService.formatLeadTime(mins)} antes',
                                  ),
                                  selected: s.defaultReminderMinutes == mins,
                                  onSelected: (_) async {
                                    await widget.settingsController.update(
                                      s.copyWith(defaultReminderMinutes: mins),
                                    );
                                    final all = await widget.repository.loadAll();
                                    for (final t in all) {
                                      await NotificationService.syncTournamentReminders(
                                        tournament: t,
                                        settings:
                                            widget.settingsController.settings,
                                      );
                                    }
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Nuevos resultados y correcciones'),
                      subtitle: const Text(
                        'Avisa cuando un torneo seguido recibe un marcador nuevo o actualizado',
                      ),
                      value: s.notifyNewResults,
                      onChanged: (v) async {
                        if (v) await NotificationService.requestPermissions();
                        await widget.settingsController.update(
                          s.copyWith(notifyNewResults: v),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Horarios y cambios de cancha'),
                      subtitle: const Text(
                        'Avisa cuando se programa o cambia la hora de un partido',
                      ),
                      value: s.notifyScheduleChanges,
                      onChanged: (v) async {
                        if (v) await NotificationService.requestPermissions();
                        await widget.settingsController.update(
                          s.copyWith(notifyScheduleChanges: v),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Nuevas rondas, llaves y campeón'),
                      subtitle: const Text(
                        'Avisa al generarse playoffs, rondas suizas o coronarse un campeón',
                      ),
                      value: s.notifyRoundAndChampion,
                      onChanged: (v) async {
                        if (v) await NotificationService.requestPermissions();
                        await widget.settingsController.update(
                          s.copyWith(notifyRoundAndChampion: v),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Notificar nuevas versiones'),
                      subtitle: const Text(
                        'Muestra una notificación cuando exista actualización en Google Play',
                      ),
                      value: s.notifyNewAppVersion,
                      onChanged: (v) {
                        widget.settingsController.update(
                          s.copyWith(notifyNewAppVersion: v),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: const Text('Probar alarma / recordatorio'),
                      subtitle: const Text(
                        'Verifica permisos y sonido de aviso en tu teléfono',
                      ),
                      trailing: const Icon(Icons.send_outlined),
                      onTap: () async {
                        await NotificationService.showTestNotification();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Notificación de prueba enviada.'),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.sports_score),
                      title: const Text('Probar alerta de nuevo resultado'),
                      subtitle: const Text(
                        'Simula cómo se entera el jugador de un cambio en línea',
                      ),
                      trailing: const Icon(Icons.send_outlined),
                      onTap: () async {
                        await NotificationService.requestPermissions();
                        await NotificationService.showTournamentEvents([
                          TournamentEvent(
                            id: 'demo_event',
                            tournamentId: 'demo',
                            tournamentName: 'Copa Verano',
                            shareCode: 'TF-DEMO',
                            type: TournamentEventType.newResult,
                            title: 'Nuevo resultado · Copa Verano',
                            body: 'Halcones FC 3 - 1 Real Centro (Fecha 2)',
                            createdAt: DateTime.now(),
                          ),
                        ]);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Alerta de resultado enviada.'),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle('Actualizaciones (Google Play) y Legal'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Buscar actualizaciones al iniciar'),
                      subtitle: const Text(
                        'Usa la API oficial de Google Play In-App Updates',
                      ),
                      value: s.checkUpdatesOnLaunch,
                      onChanged: (v) {
                        widget.settingsController.update(
                          s.copyWith(checkUpdatesOnLaunch: v),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.system_update),
                      title: const Text('Buscar actualizaciones ahora'),
                      subtitle: Text(
                        _packageInfo != null
                            ? 'Versión instalada: ${_packageInfo!.version} (${_packageInfo!.buildNumber})'
                            : 'Comprobar última versión en Play Store',
                      ),
                      trailing: _checkingUpdate
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _checkingUpdate ? null : _checkUpdates,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Privacidad y datos locales'),
                      subtitle: const Text(
                        'Sin cuentas ni rastreo: todo se guarda localmente en tu teléfono.',
                      ),
                      onTap: _showPrivacyDialog,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('Licencias de código abierto'),
                      onTap: () {
                        showLicensePage(
                          context: context,
                          applicationName: 'TorneoForge',
                          applicationVersion: _packageInfo?.version ?? '1.0.0',
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle(l10n.settingsAboutSection),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(
                        l10n.settingsCreditsTitle,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text('victoromand@gmail.com'),
                      trailing: IconButton(
                        tooltip: 'Copiar correo',
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(
                            const ClipboardData(text: 'victoromand@gmail.com'),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Correo victoromand@gmail.com copiado'),
                            ),
                          );
                        },
                      ),
                      onTap: () {
                        showAboutDialog(
                          context: context,
                          applicationName: l10n.appTitle,
                          applicationVersion: _packageInfo != null
                              ? 'v${_packageInfo!.version} (${_packageInfo!.buildNumber})'
                              : 'v1.0.0',
                          applicationLegalese:
                              'Victor Toro\nvictoromand@gmail.com',
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.help_outline),
                      title: const Text('Ayuda y Guía de Uso'),
                      subtitle: const Text(
                        'Cómo crear torneos, publicar online, compartir PIN y usar LAN',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const HelpGuideScreen(),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.public_outlined),
                      title: const Text('Documentación y FAQ online (Web)'),
                      subtitle: const Text(
                        'Abre la guía oficial en GitHub Pages en tu navegador',
                      ),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () => _openExternalUrl(AppLinks.helpCenterUrl),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.auto_stories_outlined),
                      title: Text(l10n.settingsReplayOnboarding),
                      onTap: () {
                        widget.settingsController.update(
                          s.copyWith(hasSeenOnboarding: false),
                        );
                        Navigator.pop(context);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'TorneoForge · Victor Toro · victoromand@gmail.com',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey,
                        fontSize: 11,
                      ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  Future<void> _exportBackup() async {
    setState(() => _backingUp = true);
    try {
      final count =
          await widget.settingsController.exportFullBackup(widget.repository);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Respaldo exportado ($count torneos).')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo exportar respaldo: $e')),
      );
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _importBackup() async {
    setState(() => _backingUp = true);
    try {
      final count =
          await widget.settingsController.importFullBackup(widget.repository);
      if (!mounted) return;
      if (count > 0) {
        widget.onTournamentsChanged();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Se restauraron $count torneos.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo restaurar el respaldo: $e')),
      );
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _checkUpdates() async {
    setState(() => _checkingUpdate = true);
    final res = await AppUpdateService.checkForPlayUpdate();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);

    if (res.status == UpdateStatus.flexibleAvailable) {
      final ok = await AppUpdateService.runFlexibleUpdate();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Actualización lista.'
                : 'No se pudo completar la actualización flexible.',
          ),
        ),
      );
      return;
    }

    if (res.status == UpdateStatus.immediateRequired) {
      await AppUpdateService.runImmediateUpdate();
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  void _showPrivacyDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Privacidad y Publicidad'),
        content: const Text(
          '• Tus torneos, participantes y marcadores se guardan localmente en tu dispositivo en archivos .torneo.\n\n'
          '• Solo si publicas un torneo Online (Supabase), su copia pública se sincroniza mediante código sin exigir cuenta.\n\n'
          '• La app puede mostrar un cartel discreto de patrocinio en la parte inferior al iniciar, sin rastreadores publicitarios de terceros.',
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _openExternalUrl(AppLinks.privacyPolicyUrl);
            },
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Ver online'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir el enlace en el navegador.'),
        ),
      );
    }
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

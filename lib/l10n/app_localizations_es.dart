// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'TorneoForge';

  @override
  String get createTournament => 'Crear Torneo';

  @override
  String get importTorneo => 'Importar .torneo';

  @override
  String get searchTournamentsHint => 'Buscar torneo o deporte...';

  @override
  String get lookupByCode => 'Ver torneo por código';

  @override
  String get notificationsTooltip => 'Novedades';

  @override
  String get settingsTitle => 'Ajustes';

  @override
  String get emptyStateHeadline => 'Crea cualquier torneo en segundos';

  @override
  String get emptyStateBody =>
      'Fútbol, Básquet, Tenis, Ajedrez, Vóley, eSports o reglas personalizadas. Liga, Eliminación Directa, Doble Eliminación, Grupos o Sistema Suizo.\n\nTodo guardado en tu teléfono y listo para compartir en .torneo, WhatsApp o LAN.';

  @override
  String matchesCountLabel(int done, int total) {
    return '$done / $total partidos';
  }

  @override
  String get roleCreator => 'Creador';

  @override
  String get roleFollower => 'Seguidor';

  @override
  String get teamsWord => 'equipos';

  @override
  String get playersWord => 'jugadores';

  @override
  String get onboardingSkip => 'Saltar';

  @override
  String get onboardingNext => 'Siguiente';

  @override
  String get onboardingStart => '¡Empezar!';

  @override
  String get onboarding1Title => 'Crea cualquier torneo en segundos';

  @override
  String get onboarding1Body =>
      'Fútbol, Básquet, Tenis, Pádel, Ajedrez, eSports o reglas personalizadas. Elige entre Liga, Eliminación Directa, Doble Eliminación, Grupos + Playoffs o Sistema Suizo.';

  @override
  String get onboarding2Title => 'Comparte por .torneo, WhatsApp o LAN';

  @override
  String get onboarding2Body =>
      'Cada torneo tiene un código único. Compártelo como archivo .torneo, resumen de WhatsApp o enciende el servidor LAN con QR para verlo en vivo en la misma red Wi-Fi.';

  @override
  String get onboarding3Title => 'Alarmas, tablas en PNG y PDF oficial';

  @override
  String get onboarding3Body =>
      'Programa horarios con recordatorio antes de cada partido, lleva tabla de goleadores, y comparte la clasificación o llaves como imagen o documento PDF.';

  @override
  String get adBadge => 'ESPACIO';

  @override
  String get adRentTitle => 'Alquila este anuncio';

  @override
  String get adRentSubtitle =>
      'Publicidad discreta para clubes, ligas o marcas locales';

  @override
  String get adCloseTooltip => 'Cerrar anuncio';

  @override
  String get settingsAppearance => 'Apariencia';

  @override
  String get settingsThemeLabel => 'Tema de la aplicación';

  @override
  String get settingsThemeAuto => 'Auto';

  @override
  String get settingsThemeDark => 'Oscuro';

  @override
  String get settingsThemeLight => 'Claro';

  @override
  String get settingsLanguageTitle => 'Idioma';

  @override
  String get settingsLanguageAuto => 'Automático (Sistema)';

  @override
  String get settingsLanguageEs => 'Español';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsLanguagePt => 'Português';

  @override
  String get settingsCreationDefaults => 'Preferencias de creación';

  @override
  String get settingsDefaultSport => 'Deporte predeterminado';

  @override
  String get settingsDefaultFormat => 'Formato predeterminado';

  @override
  String get settingsTeamModeDefault => 'Modo Equipos por defecto';

  @override
  String get settingsTeamModeSub =>
      'Desactívalo si creas torneos individuales con más frecuencia';

  @override
  String get settingsWalkoverScore => 'Marcador por W.O. (ausencia)';

  @override
  String get settingsWalkoverScoreSub =>
      'Puntos/goles asignados al ganador por W.O.';

  @override
  String get settingsSavedSports => 'Mis deportes guardados';

  @override
  String get settingsNotificationsSection => 'Notificaciones y Alarmas';

  @override
  String get settingsMatchReminders => 'Recordatorios de partidos';

  @override
  String get settingsMatchRemindersSub =>
      'Avisa antes de la hora programada de cada partido';

  @override
  String get settingsLeadTimeLabel =>
      'Anticipación predeterminada de la alarma';

  @override
  String get settingsNotifyResults => 'Nuevos resultados y correcciones';

  @override
  String get settingsNotifyResultsSub =>
      'Avisa cuando un torneo seguido recibe un marcador nuevo o actualizado';

  @override
  String get settingsNotifySchedules => 'Horarios y cambios de cancha';

  @override
  String get settingsNotifySchedulesSub =>
      'Avisa cuando se programa o cambia la hora de un partido';

  @override
  String get settingsNotifyRounds => 'Nuevas rondas, llaves y campeón';

  @override
  String get settingsNotifyRoundsSub =>
      'Avisa al generarse playoffs, rondas suizas o coronarse un campeón';

  @override
  String get settingsNotifyUpdates => 'Notificar nuevas versiones';

  @override
  String get settingsNotifyUpdatesSub =>
      'Muestra una notificación cuando exista actualización en Google Play';

  @override
  String get settingsTestAlarm => 'Probar alarma / recordatorio';

  @override
  String get settingsTestAlarmSub =>
      'Verifica permisos y sonido de aviso en tu teléfono';

  @override
  String get settingsTestResultAlert => 'Probar alerta de nuevo resultado';

  @override
  String get settingsTestResultAlertSub =>
      'Simula cómo se entera el jugador de un cambio en línea';

  @override
  String get settingsBackupSection => 'Respaldo de datos';

  @override
  String get settingsExportBackup => 'Exportar respaldo completo';

  @override
  String get settingsExportBackupSub =>
      'Guarda todos tus torneos y deportes personalizados en un archivo .torneobackup';

  @override
  String get settingsRestoreBackup => 'Restaurar respaldo (.torneobackup)';

  @override
  String get settingsRestoreBackupSub =>
      'Recupera torneos y plantillas desde un archivo de respaldo';

  @override
  String get settingsUpdatesLegalSection =>
      'Actualizaciones (Google Play) y Legal';

  @override
  String get settingsCheckUpdatesOnLaunch =>
      'Buscar actualizaciones al iniciar';

  @override
  String get settingsCheckUpdatesOnLaunchSub =>
      'Usa la API oficial de Google Play In-App Updates';

  @override
  String get settingsCheckUpdatesNow => 'Buscar actualizaciones ahora';

  @override
  String get settingsPrivacyTitle => 'Privacidad y datos locales';

  @override
  String get settingsPrivacySub =>
      'Sin cuentas ni rastreo: todo se guarda localmente en tu teléfono.';

  @override
  String get settingsLicensesTitle => 'Licencias de código abierto';

  @override
  String get settingsAboutSection => 'Acerca de';

  @override
  String get settingsCreditsTitle => 'Desarrollado por Victor Toro';

  @override
  String get settingsReplayOnboarding => 'Ver guía de bienvenida';

  @override
  String get tabMatches => 'Partidos';

  @override
  String get tabStandingsBracket => 'Tabla/Llave';

  @override
  String get tabTeams => 'Equipos';

  @override
  String get tabShare => 'Compartir';

  @override
  String get filterAll => 'Todos';

  @override
  String get filterPending => 'Pendientes';

  @override
  String get filterCompleted => 'Jugados';

  @override
  String get filterAllRounds => 'Todas las jornadas';

  @override
  String get scheduleRoundBtn => 'Programar jornada';

  @override
  String get shareImageBtn => 'Imagen';

  @override
  String get sharePdfBtn => 'PDF';

  @override
  String championLabel(String name) {
    return '¡Campeón: $name!';
  }

  @override
  String get championCardBtn => 'Tarjeta';

  @override
  String get newTournamentTitle => 'Nuevo Torneo';

  @override
  String get stepBack => 'Atrás';

  @override
  String get stepNext => 'Siguiente';

  @override
  String get stepCreate => '¡Crear Torneo!';

  @override
  String get activityTitle => 'Novedades de Torneos';

  @override
  String get activityEmpty =>
      'Aquí verás las alertas cuando un torneo tenga nuevos resultados, cambios de horario, nuevas rondas o un campeón definido.';

  @override
  String get cancelBtn => 'Cancelar';

  @override
  String get saveBtn => 'Guardar';

  @override
  String get closeBtn => 'Cerrar';

  @override
  String get saveResultBtn => 'Guardar Resultado';

  @override
  String get clearMatchBtn => 'Limpiar / Reabrir partido';

  @override
  String get filterAgenda => 'Agenda';

  @override
  String get saveAndNextBtn => 'Guardar y sig.';

  @override
  String get withdrawnLabel => 'Retirado';

  @override
  String get swapGroupsBtn => 'Intercambiar grupos';

  @override
  String get regenerateBtn => 'Regenerar';
}

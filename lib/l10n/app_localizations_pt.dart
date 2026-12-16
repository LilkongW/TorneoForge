// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'TorneoForge';

  @override
  String get createTournament => 'Criar Torneio';

  @override
  String get importTorneo => 'Importar .torneo';

  @override
  String get searchTournamentsHint => 'Buscar torneio ou esporte...';

  @override
  String get lookupByCode => 'Buscar torneio por código';

  @override
  String get notificationsTooltip => 'Novidades';

  @override
  String get settingsTitle => 'Configurações';

  @override
  String get emptyStateHeadline => 'Crie qualquer torneio em segundos';

  @override
  String get emptyStateBody =>
      'Futebol, Basquete, Tênis, Xadrez, Vôlei, eSports ou regras personalizadas. Liga, Eliminação Direta, Dupla Eliminação, Grupos ou Sistema Suíço.\n\nTudo salvo no seu celular e pronto para compartilhar em .torneo, WhatsApp ou LAN.';

  @override
  String matchesCountLabel(int done, int total) {
    return '$done / $total jogos';
  }

  @override
  String get roleCreator => 'Criador';

  @override
  String get roleFollower => 'Seguidor';

  @override
  String get teamsWord => 'equipes';

  @override
  String get playersWord => 'jogadores';

  @override
  String get onboardingSkip => 'Pular';

  @override
  String get onboardingNext => 'Próximo';

  @override
  String get onboardingStart => 'Começar!';

  @override
  String get onboarding1Title => 'Crie qualquer torneio em segundos';

  @override
  String get onboarding1Body =>
      'Futebol, Basquete, Tênis, Padel, Xadrez, eSports ou regras personalizadas. Escolha Liga, Eliminação Direta, Dupla Eliminação, Grupos + Playoffs ou Sistema Suíço.';

  @override
  String get onboarding2Title => 'Compartilhe via .torneo, WhatsApp ou LAN';

  @override
  String get onboarding2Body =>
      'Cada torneio tem um código único. Compartilhe como arquivo .torneo, resumo do WhatsApp ou ligue o servidor LAN com QR para ver ao vivo na mesma rede Wi-Fi.';

  @override
  String get onboarding3Title => 'Alarmes, tabelas em PNG e PDF oficial';

  @override
  String get onboarding3Body =>
      'Agende horários com lembretes antes de cada jogo, acompanhe artilheiros e compartilhe a tabela ou chaves como imagem PNG ou PDF.';

  @override
  String get adBadge => 'ESPAÇO';

  @override
  String get adRentTitle => 'Alugue este anúncio';

  @override
  String get adRentSubtitle =>
      'Publicidade discreta para clubes, ligas ou marcas locais';

  @override
  String get adCloseTooltip => 'Fechar anúncio';

  @override
  String get settingsAppearance => 'Aparência';

  @override
  String get settingsThemeLabel => 'Tema do aplicativo';

  @override
  String get settingsThemeAuto => 'Auto';

  @override
  String get settingsThemeDark => 'Escuro';

  @override
  String get settingsThemeLight => 'Claro';

  @override
  String get settingsLanguageTitle => 'Idioma';

  @override
  String get settingsLanguageAuto => 'Padrão do sistema';

  @override
  String get settingsLanguageEs => 'Español';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsLanguagePt => 'Português';

  @override
  String get settingsCreationDefaults => 'Padrões de criação';

  @override
  String get settingsDefaultSport => 'Esporte padrão';

  @override
  String get settingsDefaultFormat => 'Formato padrão';

  @override
  String get settingsTeamModeDefault => 'Modo Equipes por padrão';

  @override
  String get settingsTeamModeSub =>
      'Desative se costuma criar torneios individuais';

  @override
  String get settingsWalkoverScore => 'Placar por W.O.';

  @override
  String get settingsWalkoverScoreSub =>
      'Gols/pontos atribuídos ao vencedor por W.O.';

  @override
  String get settingsSavedSports => 'Meus esportes salvos';

  @override
  String get settingsNotificationsSection => 'Notificações e Alarmes';

  @override
  String get settingsMatchReminders => 'Lembretes de jogos';

  @override
  String get settingsMatchRemindersSub =>
      'Avisa antes do horário agendado de cada partida';

  @override
  String get settingsLeadTimeLabel => 'Antecedência padrão do alarme';

  @override
  String get settingsNotifyResults => 'Novos resultados e correções';

  @override
  String get settingsNotifyResultsSub =>
      'Avisa quando um torneio seguido recebe um placar novo ou atualizado';

  @override
  String get settingsNotifySchedules => 'Horários e mudanças de quadra';

  @override
  String get settingsNotifySchedulesSub =>
      'Avisa quando um horário é agendado ou alterado';

  @override
  String get settingsNotifyRounds => 'Novas rodadas, chaves e campeão';

  @override
  String get settingsNotifyRoundsSub =>
      'Avisa quando playoffs, rodadas suíças ou campeão são definidos';

  @override
  String get settingsNotifyUpdates => 'Notificar novas versões';

  @override
  String get settingsNotifyUpdatesSub =>
      'Mostra uma notificação quando há atualização na Google Play';

  @override
  String get settingsTestAlarm => 'Testar alarme / lembrete';

  @override
  String get settingsTestAlarmSub =>
      'Verifique permissões e som no seu celular';

  @override
  String get settingsTestResultAlert => 'Testar alerta de novo resultado';

  @override
  String get settingsTestResultAlertSub =>
      'Simula como os jogadores recebem mudanças online';

  @override
  String get settingsBackupSection => 'Backup de dados';

  @override
  String get settingsExportBackup => 'Exportar backup completo';

  @override
  String get settingsExportBackupSub =>
      'Salve todos os torneios e esportes personalizados em um arquivo .torneobackup';

  @override
  String get settingsRestoreBackup => 'Restaurar backup (.torneobackup)';

  @override
  String get settingsRestoreBackupSub =>
      'Recupere torneios e modelos de um arquivo de backup';

  @override
  String get settingsUpdatesLegalSection =>
      'Atualizações (Google Play) e Legal';

  @override
  String get settingsCheckUpdatesOnLaunch =>
      'Verificar atualizações ao iniciar';

  @override
  String get settingsCheckUpdatesOnLaunchSub =>
      'Usa a API oficial Google Play In-App Updates';

  @override
  String get settingsCheckUpdatesNow => 'Verificar atualizações agora';

  @override
  String get settingsPrivacyTitle => 'Privacidade e dados locais';

  @override
  String get settingsPrivacySub =>
      'Sem contas ou rastreamento: tudo fica salvo localmente no seu celular.';

  @override
  String get settingsLicensesTitle => 'Licenças de código aberto';

  @override
  String get settingsAboutSection => 'Sobre';

  @override
  String get settingsCreditsTitle => 'Desenvolvido por Victor Toro';

  @override
  String get settingsReplayOnboarding => 'Ver guia de boas-vindas';

  @override
  String get tabMatches => 'Jogos';

  @override
  String get tabStandingsBracket => 'Tabela/Chave';

  @override
  String get tabTeams => 'Equipes';

  @override
  String get tabShare => 'Compartilhar';

  @override
  String get filterAll => 'Todos';

  @override
  String get filterPending => 'Pendentes';

  @override
  String get filterCompleted => 'Jogados';

  @override
  String get filterAllRounds => 'Todas as rodadas';

  @override
  String get scheduleRoundBtn => 'Agendar rodada';

  @override
  String get shareImageBtn => 'Imagem';

  @override
  String get sharePdfBtn => 'PDF';

  @override
  String championLabel(String name) {
    return 'Campeão: $name!';
  }

  @override
  String get championCardBtn => 'Cartão';

  @override
  String get newTournamentTitle => 'Novo Torneio';

  @override
  String get stepBack => 'Voltar';

  @override
  String get stepNext => 'Próximo';

  @override
  String get stepCreate => 'Criar Torneio!';

  @override
  String get activityTitle => 'Novidades dos Torneios';

  @override
  String get activityEmpty =>
      'Aqui você verá alertas quando um torneio tiver novos resultados, horários, novas rodadas ou um campeão definido.';

  @override
  String get cancelBtn => 'Cancelar';

  @override
  String get saveBtn => 'Salvar';

  @override
  String get closeBtn => 'Fechar';

  @override
  String get saveResultBtn => 'Salvar Resultado';

  @override
  String get clearMatchBtn => 'Limpar / Reabrir jogo';

  @override
  String get filterAgenda => 'Agenda';

  @override
  String get saveAndNextBtn => 'Salvar e próx.';

  @override
  String get withdrawnLabel => 'Retirado';

  @override
  String get swapGroupsBtn => 'Trocar grupos';

  @override
  String get regenerateBtn => 'Regenerar';
}

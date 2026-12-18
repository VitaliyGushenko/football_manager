import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../../controllers/career_controller.dart';
import '../../services/audio/audio_service.dart';
import '../../services/save/save_repository.dart';
import '../advisor/advisor_screen.dart';
import '../board/board_screen.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../cup/cup_screen.dart';
import '../europe/european_screen.dart';
import '../finance/finance_screen.dart';
import '../match/live_match_screen.dart';
import '../match/match_report_dialog.dart';
import '../match/team_talk_dialog.dart';
import '../news/news_screen.dart';
import '../pre_match/pre_match_analysis_screen.dart';
import '../press/press_dialog.dart';
import '../saves/save_slots_screen.dart';
import '../squad/squad_screen.dart';
import '../start/coach_profile.dart';
import '../tactics/tactics_screen.dart';
import '../training/training_screen.dart';
import '../trophy/trophy_room_screen.dart';
import '../transfers/transfers_screen.dart';
import '../world/club_screen.dart';
import '../world/competition_screen.dart';
import '../world/world_screen.dart';

class HubScreen extends StatefulWidget {
  const HubScreen({
    super.key,
    required this.data,
    required this.baseData,
    required this.initialCareer,
    required this.repository,
    this.autoAdvanceDelay = CareerController.defaultAutoAdvanceDelay,
  });

  /// Клон датасета, принадлежащий этой карьере (изменяется трансферами и сезонами).
  final GameData data;

  /// Исходный датасет для клонирования при загрузке другого сохранения.
  final GameData baseData;

  final CareerState initialCareer;
  final SaveRepository repository;

  /// Задержка между днями автоматического прогона (в тестах можно уменьшить).
  final Duration autoAdvanceDelay;

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _MatchDayFlow {
  _MatchDayFlow({required this.fixtureId, required this.basePlan});

  final String fixtureId;
  TacticalPlan basePlan;
  TacticalPlan? planOverride;
  bool pressDone = false;
  bool talkDone = false;
  bool analysisDone = false;
}

class _HubScreenState extends State<HubScreen> with WidgetsBindingObserver {
  late final CareerController _controller;

  /// Единое состояние подготовки матчевого дня: фикстур, пресса, установка и
  /// выбранный на матч план. Сбрасывается после матча или смены фикстура.
  _MatchDayFlow? _matchDayFlow;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioService.instance.playMusic('menu');
    _controller = CareerController(
      data: widget.data,
      initialState: widget.initialCareer,
      repository: widget.repository,
      autoAdvanceDelay: widget.autoAdvanceDelay,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _controller.pauseAutoAdvance();
    }
  }

  /// Любое действие, открывающее экран или диалог, ставит автопрогон на паузу.
  void _pauseAutoForInteraction() {
    if (_controller.autoRunning) _controller.pauseAutoAdvance();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showError() {
    final error = _controller.error;
    if (error != null) _snack(error);
  }

  Future<void> _showReport(MatchReport report, {String closeLabel = 'Продолжить'}) async {
    _pauseAutoForInteraction();
    await showMatchReportDialog(
      context,
      data: widget.data,
      report: report,
      userClubId: _controller.state.clubId,
      closeLabel: closeLabel,
    );
  }

  Future<void> _runPress(PressConference conference) async {
    _pauseAutoForInteraction();
    await showPressConferenceDialog(
      context,
      career: _controller.state,
      conference: conference,
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  /// Единый вход подготовки матча пользователя:
  /// день матча (подготовленный автопрогоном) → пресса → командная установка →
  /// «Подготовка к матчу» → живой 2D-матч → отчёт → послематчевый разбор.
  Future<void> _playNextMatch() async {
    _pauseAutoForInteraction();
    if (_controller.busy) return;
    var nextFixture = _controller.nextFixture;
    if (nextFixture == null) {
      _snack('Матчей у клуба больше нет.');
      return;
    }
    final today = isoDate(_controller.state.date);
    if (nextFixture.date.compareTo(today) > 0) {
      final current = _controller.state.date;
      final tomorrow = isoDate(DateTime(current.year, current.month, current.day).add(const Duration(days: 1)));
      if (nextFixture.date == tomorrow) {
        // До матча остался ровно один день: готовим день матча (остальные
        // матчи этого дня), матч пользователя играем в живом потоке.
        final prepared = await _controller.prepareMatchDay();
        if (!mounted) return;
        if (prepared == null) {
          _showError();
          return;
        }
        if (prepared.seasonFinished) {
          _snack('Сезон завершён. Итоговые таблицы готовы.');
          return;
        }
        nextFixture = _controller.nextFixture;
      } else {
        // Матч ещё дальше: запускаем пошаговый прогон до остановки перед матчем.
        _controller.startAutoAdvance();
        return;
      }
    }
    if (nextFixture == null) {
      _snack('Матчей у клуба больше нет.');
      return;
    }
    final fixture = nextFixture;
    var flow = _matchDayFlow;
    if (flow == null || flow.fixtureId != fixture.id) {
      flow = _MatchDayFlow(fixtureId: fixture.id, basePlan: _controller.state.tacticalPlan);
      _matchDayFlow = flow;
    }
    // 2. Пресс-конференция — один раз на фикстур.
    if (!flow.pressDone) {
      await _runPress(PressConference.beforeMatch(widget.data, _controller.state, fixture));
      if (!mounted) return;
      flow.pressDone = true;
    }
    // 3. Командная установка — один раз на фикстур.
    if (!flow.talkDone) {
      final preTalk = TeamTalkEngine.preMatch(widget.data, _controller.state, fixture);
      final preOption = await showTeamTalkDialog(context, talk: preTalk);
      if (!mounted) return;
      flow.talkDone = true;
      if (preOption != null) {
        final reaction = TeamTalkEngine.applyPreMatch(widget.data, _controller.state, fixture, preOption);
        await _controller.commitExternalChange();
        if (!mounted) return;
        _snack(reaction);
      }
    }
    // 4. «Подготовка к матчу» — последний экран перед стартовым свистком.
    // Убираем всплывающие сообщения хаба, чтобы они не перекрывали нижнюю
    // панель действий «Начать матч».
    ScaffoldMessenger.of(context).clearSnackBars();
    final initialPlan = flow.planOverride ?? _controller.state.tacticalPlan;
    final result = await showPreMatchAnalysisScreen(
      context,
      data: widget.data,
      career: _controller.state,
      fixture: fixture,
      initialPlan: initialPlan,
      originalPlan: flow.basePlan,
    );
    if (!mounted) return;
    if (result == null) {
      // Закрыли экран без результата — остаёмся в хабе, подготовка сохраняется.
      setState(() {});
      return;
    }
    if (result.careerChanged) {
      await _controller.commitExternalChange();
      if (!mounted) return;
      flow.basePlan = _controller.state.tacticalPlan;
    }
    flow.planOverride = result.planModified && !result.careerChanged ? result.matchPlan : null;
    if (!result.startMatch) {
      // Игрок вернулся в хаб: матч не сыгран, при повторном входе пресса и
      // установка не повторяются — поток возобновляется с подготовки.
      setState(() {});
      return;
    }
    flow.analysisDone = true;
    final planForMatch = flow.planOverride ?? _controller.state.tacticalPlan;
    PreMatchExpectation? expectation;
    try {
      final analysis = PreMatchAnalyzer.analyze(
        data: widget.data,
        state: _controller.state,
        fixture: fixture,
        userPlan: planForMatch,
      );
      expectation = PreMatchExpectation.fromAnalysis(
        analysis,
        planModified: flow.planOverride != null,
      );
      final state = _controller.state;
      state.lastPreMatchExpectedXg = expectation.userExpectedXg;
      state.lastPreMatchOpponentXg = expectation.opponentExpectedXg;
      state.lastPreMatchPossession = expectation.userPossession;
      state.lastPreMatchFormation = expectation.userFormation;
      state.lastPreMatchPlanModified = expectation.planModified;
    } catch (_) {
      expectation = null;
    }
    // Убираем всплывающие сообщения хаба, чтобы они не перекрывали поле и
    // кнопки управления в новом матче.
    ScaffoldMessenger.of(context).clearSnackBars();
    final outcome = await showLiveMatchScreen(
      context,
      data: widget.data,
      career: _controller.state,
      fixture: fixture,
      userPlan: flow.planOverride,
      expectation: expectation,
    );
    if (!mounted || outcome == null) return;
    final report = await _controller.completeLiveMatch(
      outcome.report,
      savePlan: outcome.saveTactics ? outcome.finalPlan : null,
    );
    if (!mounted) return;
    if (report == null) {
      _showError();
      return;
    }
    _controller.state.recordMatchLessons(report.review?.lessons ?? const []);
    _controller.state.lastMatchWatermark = _controller.state.results.length;
    await _controller.commitExternalChange();
    if (!mounted) return;
    _matchDayFlow = null;
    await _showReport(report);
    if (!mounted) return;
    final postTalk = TeamTalkEngine.postMatch(widget.data, _controller.state, report);
    final postOption = await showTeamTalkDialog(context, talk: postTalk);
    if (!mounted) return;
    if (postOption != null) {
      final reaction = TeamTalkEngine.applyPostMatch(widget.data, _controller.state, report, postOption);
      await _controller.commitExternalChange();
      if (!mounted) return;
      _snack(reaction);
    }
    await _runPress(PressConference.afterMatch(widget.data, _controller.state, report));
  }

  Future<bool> _confirm(String title, String message) async {
    _pauseAutoForInteraction();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(message, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Продолжить')),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _onFinishSeason() async {
    _pauseAutoForInteraction();
    final ok = await _confirm(
      'Доиграть сезон?',
      'Оставшиеся матчи всех лиг будут симулированы автоматически. Это может занять несколько секунд.',
    );
    if (!ok) return;
    final result = await _controller.finishSeason();
    if (!mounted) return;
    if (result == null) {
      _showError();
      return;
    }
    _snack('Сезон завершён. Итоговые таблицы готовы.');
  }

  Future<void> _openSquad() async {
    _pauseAutoForInteraction();
    final club = _controller.club;
    if (club == null) return;
    final state = _controller.state;
    final nationality = coachNationalityByName(state.coachNationality);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SquadScreen(
          data: widget.data,
          club: club,
          coach: CoachProfile(
            name: state.coachName,
            nationalityName: nationality.nameRu,
            nationalityIso3: nationality.iso3,
            age: state.coachAge,
          ),
          career: state,
          onCareerChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _openTactics() async {
    _pauseAutoForInteraction();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TacticsScreen(data: widget.data, career: _controller.state),
      ),
    );
    if (!mounted) return;
    if (changed == true) {
      // План на конкретный матч не теряется при переходе в тактику.
      await _controller.commitExternalChange();
      if (mounted) setState(() {});
    }
  }

  Future<void> _openTransfers() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TransfersScreen(
          data: widget.data,
          career: _controller.state,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _openSaves() async {
    _pauseAutoForInteraction();
    final loaded = await Navigator.of(context).push<CareerState>(
      MaterialPageRoute<CareerState>(
        builder: (_) => SaveSlotsScreen(
          repository: widget.repository,
          mode: SaveSlotsMode.save,
          currentState: _controller.state,
        ),
      ),
    );
    if (!mounted || loaded == null) return;
    // Загружаем сохранение в свежий клон датасета и заменяем текущий экран карьеры.
    final freshData = widget.baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => HubScreen(
          data: freshData,
          baseData: widget.baseData,
          initialCareer: loaded,
          repository: widget.repository,
        ),
      ),
    );
  }

  Future<void> _openFinance() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FinanceScreen(
          data: widget.data,
          career: _controller.state,
        ),
      ),
    );
  }

  Future<void> _openBoard() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BoardScreen(data: widget.data, career: _controller.state),
      ),
    );
  }

  Future<void> _openCup() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CupScreen(data: widget.data, career: _controller.state),
      ),
    );
  }

  Future<void> _openEurope() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EuropeanScreen(data: widget.data, career: _controller.state),
      ),
    );
  }

  Future<void> _openTrophyRoom() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrophyRoomScreen(data: widget.data, career: _controller.state),
      ),
    );
  }

  Future<void> _openAdvisor() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdvisorScreen(
          data: widget.data,
          career: _controller.state,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _openWorld() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorldScreen(
          data: widget.data,
          career: _controller.state,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _openCompetition(String competitionId, {int initialTab = 0}) async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompetitionScreen(
          data: widget.data,
          career: _controller.state,
          competitionId: competitionId,
          initialTab: initialTab,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _openClub(String clubId) async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: widget.data,
          career: _controller.state,
          clubId: clubId,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _openTraining() async {
    _pauseAutoForInteraction();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TrainingScreen(data: widget.data, career: _controller.state),
      ),
    );
    if (!mounted) return;
    if (changed == true) {
      await _controller.commitExternalChange();
      if (mounted) _snack('Тренировки сохранены');
    }
  }

  Future<void> _onStartNextSeason() async {
    _pauseAutoForInteraction();
    if (_controller.state.careerOver) return;
    final ok = await _confirm(
      'Начать новый сезон?',
      'Будут обновлены составы лиг, календарь, аренды, контракты, бюджеты и развитие игроков. '
      'Совет директоров оценит итоги сезона.',
    );
    if (!ok || !mounted) return;
    final result = await _controller.startNextSeason();
    if (!mounted) return;
    if (result == null) {
      _showError();
      return;
    }
    if (result.dismissed) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            'Вы уволены',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.danger),
          ),
          content: SingleChildScrollView(
            child: Text(
              result.message,
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.35),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('К предложениям'),
            ),
          ],
        ),
      );
      return;
    }
    if (!result.success) {
      _snack(result.message);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Сезон ${result.newSeason}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Text(
            result.message,
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.35),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Продолжить'),
          ),
        ],
      ),
    );
  }

  Future<void> _acceptOffer(JobOffer offer, {required bool confirm}) async {
    _pauseAutoForInteraction();
    final club = widget.data.clubById(offer.clubId);
    if (club == null) return;
    final league = widget.data.leagueById(club.leagueId);
    if (confirm) {
      final current = _controller.club;
      final currentName = current?.name ?? 'текущий клуб';
      final ok = await _confirm(
        'Возглавить ${club.name}?',
        'Вы покинете $currentName и возглавите ${club.name} (${league?.name ?? ''}). '
        'Состав, тактика, трансферный список и задачи совета будут сброшены под новый клуб.',
      );
      if (!ok || !mounted) return;
    }
    final success = await _controller.acceptJobOffer(offer.id);
    if (!mounted) return;
    if (!success) {
      _showError();
      return;
    }
    _snack('Вы возглавили ${club.name}');
  }

  Future<void> _declineOffer(JobOffer offer) async {
    _pauseAutoForInteraction();
    await _controller.declineJobOffer(offer.id);
    if (!mounted) return;
    final club = widget.data.clubById(offer.clubId);
    _snack('Предложение от ${club?.name ?? 'клуба'} отклонено');
  }

  Future<void> _endCareer() async {
    _pauseAutoForInteraction();
    final ok = await _confirm(
      'Завершить карьеру?',
      'Вы откажетесь от всех предложений клубов, и текущая карьера тренера будет завершена.',
    );
    if (!ok || !mounted) return;
    await _controller.endCareer();
  }

  Widget _buildCareerOverScreen(BuildContext context, CareerState state) {
    final reason = state.careerOverReason.isNotEmpty
        ? state.careerOverReason
        : 'Карьера тренера завершена.';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.sports_soccer, size: 40, color: AppColors.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    'Карьера завершена',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.danger),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${state.coachName} · репутация тренера ${state.coachReputation}%',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textDim),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.center,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: const Text('В главное меню'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnemployedScreen(BuildContext context, CareerState state) {
    final reason = state.careerOverReason;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                    ),
                    child: Icon(Icons.gavel_rounded, size: 20, color: AppColors.danger),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Вы уволены', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          '${state.coachName} · репутация тренера ${state.coachReputation}% · ${state.season}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    onPressed: _controller.busy ? null : _endCareer,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 15),
                    label: const Text('Завершить карьеру', style: TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
              if (reason.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    reason,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionTitle('Предложения клубов', icon: Icons.work_outline_rounded),
                      const SizedBox(height: 6),
                      Expanded(
                        child: state.jobOffers.isEmpty
                            ? Center(
                                child: Text(
                                  'Предложений пока нет. Завершите карьеру, чтобы вернуться в меню.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                ),
                              )
                            : ListView.separated(
                                padding: EdgeInsets.zero,
                                itemCount: state.jobOffers.length,
                                separatorBuilder: (_, index) => const SizedBox(height: 6),
                                itemBuilder: (context, index) {
                                  final offer = state.jobOffers[index];
                                  final club = widget.data.clubById(offer.clubId);
                                  if (club == null) return const SizedBox.shrink();
                                  final league = widget.data.leagueById(club.leagueId);
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceHigh,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Row(
                                      children: [
                                        ClubBadge(
                                          asset: club.badgeAsset,
                                          name: club.name,
                                          primary: colorFromHex(club.colors.primary),
                                          secondary: colorFromHex(club.colors.secondary),
                                          size: 38,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                club.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                                              ),
                                              Text(
                                                '${league?.name ?? ''} · репутация клуба ${club.reputation}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                offer.message,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.25),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          height: 34,
                                          child: FilledButton.icon(
                                            onPressed: _controller.busy ? null : () => _acceptOffer(offer, confirm: false),
                                            style: FilledButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 10),
                                              minimumSize: const Size(0, 34),
                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                            ),
                                            icon: const Icon(Icons.check_rounded, size: 15),
                                            label: const Text('Возглавить', style: TextStyle(fontSize: 11.5)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openInbox() async {
    _pauseAutoForInteraction();
    _controller.markAllInboxRead();
    await showDialog<void>(
      context: context,
      builder: (_) => _InboxDialog(items: List<InboxMessage>.of(_controller.state.inbox)),
    );
  }

  Future<void> _openNews({String? articleId}) async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NewsScreen(
          controller: _controller,
          initialArticleId: articleId,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final state = _controller.state;
        final club = _controller.club;
        if (club == null) {
          if (state.careerOver) {
            return _buildCareerOverScreen(context, state);
          }
          if (state.clubId.isEmpty || state.jobOffers.isNotEmpty) {
            return _buildUnemployedScreen(context, state);
          }
          return const Scaffold(
            body: Center(child: Text('Клуб не найден')),
          );
        }
        return Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Column(
                    children: [
                      _buildHeader(context, state, club),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 5, child: _buildOverview(context, state, club)),
                            const SizedBox(width: 10),
                            Expanded(flex: 6, child: _buildStandings(context, state, club)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_controller.busy && !_controller.autoRunning)
                  Positioned.fill(
                    child: AbsorbPointer(
                      child: ColoredBox(
                        color: Color(0x99000000),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent),
                              SizedBox(height: 10),
                              Text('Симуляция…', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, CareerState state, Club club) {
    final league = widget.data.leagueById(club.leagueId);
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 1500;
        final gap = compact ? 2.0 : 6.0;
        return Row(
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              tooltip: 'Выйти в меню',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                side: BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: const Size(38, 38),
                maximumSize: const Size(38, 38),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
            ),
            const SizedBox(width: 8),
            ClubBadge(
              asset: club.badgeAsset,
              name: club.name,
              primary: primary,
              secondary: secondary,
              size: 40,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    club.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${league?.name ?? ''} · ${state.coachName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today_rounded, size: 12, color: AppColors.teal),
                  const SizedBox(width: 5),
                  Text(
                    compact ? formatShortDate(state.date) : formatDateLongRu(state.date),
                    style: TextStyle(fontSize: compact ? 10.5 : 11.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.public_rounded,
              label: 'Турниры',
              compact: compact,
              onTap: _openWorld,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.swap_horiz_rounded,
              label: 'Трансферы',
              compact: compact,
              onTap: _openTransfers,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.groups_2_outlined,
              label: 'Состав',
              compact: compact,
              onTap: _openSquad,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.dashboard_customize_outlined,
              label: 'Тактика',
              compact: compact,
              onTap: _openTactics,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.fitness_center_rounded,
              label: 'Тренировки',
              compact: compact,
              onTap: _openTraining,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.emoji_events_outlined,
              label: 'Кубок',
              compact: compact,
              onTap: _openCup,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.public_rounded,
              label: 'Еврокубки',
              compact: compact,
              onTap: _openEurope,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.gavel_rounded,
              label: 'Совет',
              compact: compact,
              onTap: _openBoard,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.account_balance_outlined,
              label: 'Финансы',
              compact: compact,
              onTap: _openFinance,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.save_outlined,
              label: 'Сохранения',
              compact: compact,
              onTap: _openSaves,
            ),
            SizedBox(width: gap),
            _HeaderAction(
              icon: Icons.mail_outline_rounded,
              label: 'Входящие',
              compact: compact,
              badge: state.unreadInboxCount,
              onTap: _openInbox,
            ),
          ],
        );
      },
    );
  }

  Widget _buildOverview(BuildContext context, CareerState state, Club club) {
    final autoStatus = _buildAutoAdvanceStatus(state);
    final league = _controller.league;
    final next = _controller.nextFixture;
    final seasonFinished = _controller.seasonFinished;
    final fixtures = league == null ? const <Fixture>[] : widget.data.fixturesOfLeague(league.id);
    final played = fixtures.where((fixture) => state.results.containsKey(fixture.id)).length;
    final topScorer = _topScorer(state, club.id);
    final mainArticle = NewsEngine.frontPageArticle(state.newsFeed);

    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Следующий матч', icon: Icons.event_rounded),
            const SizedBox(height: 6),
            if (next != null)
              _NextMatchCard(data: widget.data, club: club, league: league, fixture: next)
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.careerOver
                          ? 'Карьера завершена'
                          : (seasonFinished ? 'Сезон завершён' : 'Матчей у клуба больше нет'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: state.careerOver ? AppColors.danger : AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      state.careerOver
                          ? (state.careerOverReason.isNotEmpty
                              ? state.careerOverReason
                              : 'Совет директоров расторг контракт. Начните новую карьеру в главном меню.')
                          : (seasonFinished
                              ? 'Все матчи сезона ${state.season} симулированы. Нажмите «Начать новый сезон» — совет директоров оценит итоги, а составы лиг, календарь, аренды и игроки будут обновлены.'
                              : 'Нажмите «Доиграть сезон», чтобы завершить чемпионаты всех лиг.'),
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            _buildBoardMiniCard(state),
            if (state.jobOffers.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildJobOffersCard(state),
            ],
            const SizedBox(height: 8),
            _buildStaffCard(),
            if (autoStatus != null) ...[
              const SizedBox(height: 8),
              autoStatus,
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (!seasonFinished && next != null) ...[
                  if (_controller.autoRunning)
                    FilledButton.icon(
                      key: const ValueKey('auto-stop'),
                      onPressed: _controller.stopAutoAdvance,
                      icon: const Icon(Icons.pause_rounded, size: 17),
                      label: const Text('Остановить'),
                    )
                  else if (_controller.matchBlocksAutoAdvance)
                    FilledButton.icon(
                      key: const ValueKey('go-match'),
                      onPressed: _controller.busy ? null : _playNextMatch,
                      icon: const Icon(Icons.sports_soccer_rounded, size: 17),
                      label: const Text('К матчу'),
                    )
                  else
                    FilledButton.icon(
                      key: const ValueKey('auto-play'),
                      onPressed: _controller.busy ? null : _controller.startAutoAdvance,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Играть'),
                    ),
                ],
                if (!seasonFinished && next == null)
                  FilledButton.icon(
                    onPressed: _controller.busy ? null : _onFinishSeason,
                    icon: const Icon(Icons.fast_forward_rounded, size: 17),
                    label: const Text('Доиграть сезон'),
                  ),
                if (seasonFinished && state.careerOver)
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('В главное меню'),
                  ),
                if (seasonFinished && !state.careerOver)
                  FilledButton.icon(
                    onPressed: _controller.busy ? null : _onStartNextSeason,
                    icon: const Icon(Icons.emoji_events_outlined, size: 17),
                    label: const Text('Начать новый сезон'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _buildTrophyCard(state),
            if (_matchDayFlow?.planOverride != null) ...[
              const SizedBox(height: 6),
              Text(
                'План на ближайший матч сохранён в подготовке — нажмите «К матчу», чтобы вернуться к нему.',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.accent),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              '${league?.shortName ?? ''}: сыграно $played из ${fixtures.length} матчей',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
            if (topScorer != null) ...[
              const SizedBox(height: 2),
              InkWell(
                key: const ValueKey('hub-top-scorer'),
                borderRadius: BorderRadius.circular(6),
                onTap: league == null ? null : () => _openCompetition(league.id, initialTab: 2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Лучший бомбардир: ${topScorer.$1} (${topScorer.$2})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                        ),
                      ),
                      if (league != null) ...[
                        const SizedBox(width: 3),
                        Icon(Icons.chevron_right_rounded, size: 14, color: AppColors.textDim),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (state.lastMatchReport != null) ...[
              const SizedBox(height: 10),
              _LastMatchCard(
                report: state.lastMatchReport!,
                onTap: () => _showReport(state.lastMatchReport!, closeLabel: 'Закрыть'),
              ),
            ],
            const SizedBox(height: 10),
            SectionTitle(
              'Главная новость',
              icon: Icons.newspaper_rounded,
              trailing: TextButton(
                onPressed: () => _openNews(),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Все новости', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 4),
            if (mainArticle == null)
              Text('Новостей пока нет', style: TextStyle(fontSize: 11.5, color: AppColors.textMuted))
            else
              _MainNewsCard(
                article: mainArticle,
                onTap: () => _openNews(articleId: mainArticle.id),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _buildAutoAdvanceStatus(CareerState state) {
    if (_controller.autoRunning) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.hourglass_top_rounded, size: 14, color: AppColors.accent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'Идёт симуляция дней: ${formatDateLongRu(state.date)}. Следующий день — через мгновение…',
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, height: 1.25),
              ),
            ),
          ],
        ),
      );
    }
    final stop = _controller.autoStopReason;
    if (stop == null) return null;
    Color color;
    IconData icon;
    String text;
    String? actionLabel;
    VoidCallback? action;
    switch (stop) {
      case AutoAdvanceStopReason.inbox:
        color = AppColors.warning;
        icon = Icons.mail_outline_rounded;
        text = 'Симуляция остановлена: есть непрочитанные входящие (${state.unreadInboxCount}).';
        actionLabel = 'Открыть входящие';
        action = _openInbox;
        break;
      case AutoAdvanceStopReason.matchDay:
        color = AppColors.accent;
        icon = Icons.sports_soccer_rounded;
        final next = _controller.nextFixture;
        final matchText = next == null ? 'день матча' : _fixtureOpponentLabel(next);
        text = _controller.matchPendingToday
            ? 'Сегодня матч: $matchText. Симуляция остановлена перед матчем.'
            : 'Завтра матч: $matchText. Симуляция остановлена перед матчем.';
        break;
      case AutoAdvanceStopReason.manual:
        color = AppColors.textMuted;
        icon = Icons.pause_circle_outline_rounded;
        text = 'Симуляция остановлена вручную. Нажмите «Играть», чтобы продолжить.';
        break;
      case AutoAdvanceStopReason.seasonFinished:
        color = AppColors.teal;
        icon = Icons.emoji_events_outlined;
        text = 'Сезон завершён — симуляция остановлена.';
        break;
      case AutoAdvanceStopReason.careerOver:
        color = AppColors.danger;
        icon = Icons.info_outline_rounded;
        text = 'Карьера завершена.';
        break;
      case AutoAdvanceStopReason.error:
        color = AppColors.danger;
        icon = Icons.error_outline_rounded;
        text = _controller.error ?? 'Ошибка симуляции дня.';
        break;
    }
    return Container(
      padding: EdgeInsets.fromLTRB(9, 5, actionLabel == null ? 9 : 4, 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, height: 1.25),
            ),
          ),
          if (actionLabel != null && action != null)
            TextButton(
              onPressed: action,
              style: TextButton.styleFrom(
                foregroundColor: color,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(actionLabel, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }

  String _fixtureOpponentLabel(Fixture fixture) {
    final isHome = fixture.homeClubId == _controller.state.clubId;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final name = widget.data.clubById(opponentId)?.name ?? 'соперник';
    return isHome ? '$name (дома)' : '$name (в гостях)';
  }

  Widget _buildBoardMiniCard(CareerState state) {
    final confidence = state.boardConfidence;
    final color = confidence >= 70
        ? AppColors.teal
        : (confidence >= 50 ? AppColors.accent : (confidence >= 30 ? AppColors.warning : AppColors.danger));
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _openBoard,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.gavel_rounded, size: 13, color: AppColors.accent),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'СОВЕТ ДИРЕКТОРОВ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'Доверие $confidence%',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              'Цель: ${state.objectiveText.toLowerCase()} (не ниже ${state.objectiveTarget}-го места)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (confidence / 100).clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: AppColors.surfaceHigher,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStaffCard() {
    return InkWell(
      key: const ValueKey('hub-staff-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: _openAdvisor,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.support_agent_rounded, size: 15, color: AppColors.teal),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ШТАБ ПОМОЩНИКОВ',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Почему тактика не работает, кого купить и что поправить в тренировках',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, height: 1.2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.teal),
          ],
        ),
      ),
    );
  }

  Widget _buildTrophyCard(CareerState state) {
    final clubId = state.clubId;
    final total = clubId.isEmpty ? 0 : TrophyEngine.clubTotalHonours(widget.data, state, clubId);
    final thisSeason = clubId.isEmpty ? 0 : TrophyEngine.currentSeasonHonours(widget.data, state, clubId).length;
    return InkWell(
      key: const ValueKey('hub-trophy-room-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: _openTrophyRoom,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.emoji_events_rounded, size: 16, color: AppColors.gold),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ТРОФЕЙНАЯ КОМНАТА · $total',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    thisSeason > 0
                        ? 'В этом сезоне пополнение: +$thisSeason. Открыть витрину кубков'
                        : 'История трофеев клуба и витрина кубков',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, height: 1.2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.gold),
          ],
        ),
      ),
    );
  }

  Widget _buildJobOffersCard(CareerState state) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.work_outline_rounded, size: 13, color: AppColors.info),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'ПРЕДЛОЖЕНИЯ КЛУБОВ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.info),
                ),
              ),
              Text(
                '${state.jobOffers.length}',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.info),
              ),
            ],
          ),
          const SizedBox(height: 3),
          for (final offer in state.jobOffers) _buildCompactOfferRow(offer),
        ],
      ),
    );
  }

  Widget _buildCompactOfferRow(JobOffer offer) {
    final club = widget.data.clubById(offer.clubId);
    if (club == null) return const SizedBox.shrink();
    final league = widget.data.leagueById(club.leagueId);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          ClubBadge(
            asset: club.badgeAsset,
            name: club.name,
            primary: colorFromHex(club.colors.primary),
            secondary: colorFromHex(club.colors.secondary),
            size: 20,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  club.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                ),
                Text(
                  league?.shortName ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 8.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          Tooltip(
            message: 'Возглавить ${club.name}',
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: _controller.busy ? null : () => _acceptOffer(offer, confirm: true),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppColors.info.withValues(alpha: 0.5)),
                ),
                child: Icon(Icons.check_rounded, size: 15, color: AppColors.info),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Отклонить',
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: _controller.busy ? null : () => _declineOffer(offer),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigher,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppColors.border),
                ),
                child: Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }

  (String, int)? _topScorer(CareerState state, String clubId) {
    String? name;
    var goals = 0;
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      if (entry.value.goals > goals) {
        goals = entry.value.goals;
        name = widget.data.playerById(entry.key)?.shortName;
      }
    }
    if (name == null || goals == 0) return null;
    return (name, goals);
  }

  Widget _buildStandings(BuildContext context, CareerState state, Club club) {
    final league = _controller.league;
    final table = _controller.table;
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Турнирная таблица · ${league?.shortName ?? ''}',
            icon: Icons.leaderboard_outlined,
            trailing: TextButton(
              key: const ValueKey('hub-all-competitions'),
              onPressed: _openWorld,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Все турниры', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 5),
          const _StandingsHeader(),
          const SizedBox(height: 2),
          Expanded(
            child: table.isEmpty
                ? Center(
                    child: Text('Таблица недоступна', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: table.length,
                    itemBuilder: (context, index) {
                      final row = table[index];
                      final rowClub = widget.data.clubById(row.clubId);
                      final position = index + 1;
                      final topZone = league == null
                          ? 4
                          : (league.promotionSpots > 0 ? league.promotionSpots : 4);
                      final inTopZone = position <= topZone;
                      final inRelegationZone = league != null &&
                          league.relegationSpots > 0 &&
                          position > table.length - league.relegationSpots;
                      return _StandingsRow(
                        key: ValueKey('hub-standings-row-${row.clubId}'),
                        position: position,
                        row: row,
                        club: rowClub,
                        isUserClub: row.clubId == club.id,
                        inTopZone: inTopZone,
                        inRelegationZone: inRelegationZone,
                        onTap: () => _openClub(row.clubId),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.compact,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final content = Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 36,
          width: compact ? 26 : null,
          padding: compact ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: compact ? 15 : 17, color: AppColors.accent),
              if (!compact) ...[
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ],
            ],
          ),
        ),
      ),
    );
    return Tooltip(
      message: label,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          if (badge > 0)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$badge',
                  style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Colors.white, height: 1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NextMatchCard extends StatelessWidget {
  const _NextMatchCard({
    required this.data,
    required this.club,
    required this.league,
    required this.fixture,
  });

  final GameData data;
  final Club club;
  final League? league;
  final Fixture fixture;

  @override
  Widget build(BuildContext context) {
    final isHome = fixture.homeClubId == club.id;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final opponent = data.clubById(opponentId);
    final cup = CupEngine.competitionForFixture(fixture);
    final euro = EuropeanCupEngine.competitionForFixture(fixture);
    final competitionName =
        cup?.shortName ?? euro?.shortName ?? data.leagueById(fixture.leagueId)?.name ?? league?.name ?? '';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          if (opponent != null)
            ClubBadge(
              asset: opponent.badgeAsset,
              name: opponent.name,
              primary: colorFromHex(opponent.colors.primary),
              secondary: colorFromHex(opponent.colors.secondary),
              size: 42,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (isHome ? AppColors.accent : AppColors.info).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isHome ? 'ДОМА' : 'В ГОСТЯХ',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                          color: isHome ? AppColors.accent : AppColors.info,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        cup != null || euro != null ? fixture.roundLabel : 'Тур ${fixture.round}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  opponent?.name ?? opponentId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatDateRu(fixture.date)}${fixture.time != null ? ' · ${fixture.time}' : ''} · $competitionName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StandingsHeader extends StatelessWidget {
  const _StandingsHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          SizedBox(width: 22, child: _Cell('#', center: true)),
          Expanded(child: _Cell('Клуб')),
          SizedBox(width: 22, child: _Cell('И', center: true)),
          SizedBox(width: 20, child: _Cell('В', center: true)),
          SizedBox(width: 20, child: _Cell('Н', center: true)),
          SizedBox(width: 20, child: _Cell('П', center: true)),
          SizedBox(width: 28, child: _Cell('РМ', center: true)),
          SizedBox(width: 28, child: _Cell('О', center: true)),
          SizedBox(width: 46, child: _Cell('Форма', center: true)),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.center = false});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.left,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: AppColors.textDim,
      ),
    );
  }
}

class _StandingsRow extends StatelessWidget {
  const _StandingsRow({
    super.key,
    required this.position,
    required this.row,
    required this.club,
    required this.isUserClub,
    required this.inTopZone,
    required this.inRelegationZone,
    this.onTap,
  });

  final int position;
  final TableRow row;
  final Club? club;
  final bool isUserClub;
  final bool inTopZone;
  final bool inRelegationZone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final posColor = inRelegationZone
        ? AppColors.danger
        : (inTopZone ? AppColors.accent : AppColors.textMuted);
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: isUserClub ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: isUserClub ? AppColors.accent.withValues(alpha: 0.35) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$position',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: posColor),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                if (club != null)
                  ClubBadge(
                    asset: club!.badgeAsset,
                    name: club!.name,
                    primary: colorFromHex(club!.colors.primary),
                    secondary: colorFromHex(club!.colors.secondary),
                    size: 16,
                  ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    club?.shortName ?? row.clubId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isUserClub ? FontWeight.w800 : FontWeight.w600,
                      color: isUserClub ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 22, child: _NumberCell('${row.played}')),
          SizedBox(width: 20, child: _NumberCell('${row.won}')),
          SizedBox(width: 20, child: _NumberCell('${row.drawn}')),
          SizedBox(width: 20, child: _NumberCell('${row.lost}')),
          SizedBox(width: 28, child: _NumberCell(row.goalDifference > 0 ? '+${row.goalDifference}' : '${row.goalDifference}')),
          SizedBox(
            width: 28,
            child: Text(
              '${row.points}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: AppColors.text),
            ),
          ),
          SizedBox(
            width: 46,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (row.lastFive.isEmpty)
                  Text('—', style: TextStyle(fontSize: 10, color: AppColors.textDim))
                else
                  for (final result in row.lastFive)
                    Container(
                      width: 6.5,
                      height: 6.5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: result == 'W'
                            ? AppColors.accent
                            : (result == 'D' ? AppColors.warning : AppColors.danger),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _NumberCell extends StatelessWidget {
  const _NumberCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
    );
  }
}

class _LastMatchCard extends StatelessWidget {
  const _LastMatchCard({required this.report, required this.onTap});

  final MatchReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const ValueKey('last-match-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.sports_soccer_rounded, size: 14, color: AppColors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ПОСЛЕДНИЙ МАТЧ',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${report.homeClubName} ${report.homeScore}:${report.awayScore} ${report.awayClubName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Отчёт и разбор',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
}

class _InboxDialog extends StatelessWidget {
  const _InboxDialog({required this.items});

  final List<InboxMessage> items;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 420),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: SectionTitle('Входящие', icon: Icons.mail_outline_rounded),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Закрыть',
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text('Входящих пока нет', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: items.length,
                        separatorBuilder: (_, index) => Divider(height: 12, color: AppColors.border),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceHigher,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      _categoryLabel(item.category),
                                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.teal),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    formatDateRu(item.date),
                                    style: TextStyle(fontSize: 10, color: AppColors.textDim),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.title,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.body,
                                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.3),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _categoryLabel(String category) {
    switch (category) {
      case 'match':
        return 'МАТЧ';
      case 'club':
        return 'КЛУБ';
      case 'squad':
        return 'СОСТАВ';
      case 'injury':
        return 'ТРАВМА';
      default:
        return category.toUpperCase();
    }
  }
}

/// Компактное окно главной новости в меню карьеры. Нажатие открывает раздел
/// «Новости» сразу на этой публикации.
class _MainNewsCard extends StatelessWidget {
  const _MainNewsCard({required this.article, required this.onTap});

  final NewsArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outlet = NewsOutlets.resolve(article.outletId);
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    categoryLabel(article.category),
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: AppColors.accent),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${outlet.name} · ${formatDateRu(article.date)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                  ),
                ),
                if (!article.isRead)
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(left: 6),
                    decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              article.headline,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: article.isRead ? FontWeight.w700 : FontWeight.w900,
                height: 1.2,
              ),
            ),
            if (article.lead.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                article.lead,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
              ),
            ],
            const SizedBox(height: 3),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Читать →',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

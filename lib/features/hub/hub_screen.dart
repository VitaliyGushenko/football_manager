import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../../app/ui/atmosphere.dart';
import '../../app/ui/club_identity.dart';
import '../../app/ui/cutscene/cutscene_host.dart';
import '../../app/ui/cutscene/cutscene_settings.dart';
import '../story/cutscene_catalog.dart';
import '../../controllers/career_controller.dart';
import '../../services/audio/audio_service.dart';
import '../../services/audio/ui_feedback.dart';
import '../../services/meta/almanac_store.dart';
import '../../services/save/save_repository.dart';
import '../board/board_screen.dart';
import '../common/format.dart';
import '../common/league_standings.dart';
import '../common/widgets.dart';
import '../coach/coach_profile_screen.dart';
import '../finance/finance_screen.dart';
import '../journal/chronicle_screen.dart';
import '../world/player_screen.dart';
import '../match/live_match_screen.dart';
import '../match/match_report_dialog.dart';
import '../match/team_talk_dialog.dart';
import '../player/player_hub_screen.dart';
import '../common/choice_reaction_dialog.dart';
import '../news/news_screen.dart';
import '../pre_match/pre_match_analysis_screen.dart';
import '../press/press_dialog.dart';
import '../saves/save_slots_screen.dart';
import '../world/club_screen.dart';
import '../world/competition_screen.dart';
import '../world/world_screen.dart';
import '../transfers/transfers_screen.dart';
import '../transfers/transfer_window_recap_dialog.dart';
import 'season_ceremony_dialog.dart';

import '../../l10n/arb_consts.dart';
part 'hub_widgets.dart';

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
  bool talkDone = false;
  bool analysisDone = false;
}

class _HubScreenState extends State<HubScreen> with WidgetsBindingObserver {
  late final CareerController _controller;

  /// Единое состояние подготовки матчевого дня: фикстур, пресса, установка и
  /// выбранный на матч план. Сбрасывается после матча или смены фикстура.
  _MatchDayFlow? _matchDayFlow;

  /// Открыт ли диалог итогов закрывшегося трансферного окна.
  bool _recapDialogOpen = false;

  void _scheduleTransferRecap() {
    if (_recapDialogOpen) return;
    if (_controller.state.pendingTransferWindowRecaps.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showPendingTransferRecaps();
    });
  }

  Future<void> _showPendingTransferRecaps() async {
    if (_recapDialogOpen || !mounted) return;
    _recapDialogOpen = true;
    try {
      while (mounted) {
        final state = _controller.state;
        if (state.pendingTransferWindowRecaps.isEmpty) break;
        _pauseAutoForInteraction();
        final key = state.pendingTransferWindowRecaps.first;
        await showTransferWindowRecapDialog(
          context,
          data: _controller.data,
          career: state,
          windowKey: key,
          onChanged: _controller.commitExternalChange,
        );
        if (!mounted) break;
        state.pendingTransferWindowRecaps.remove(key);
        await _controller.commitExternalChange();
        if (!mounted) break;
      }
    } finally {
      _recapDialogOpen = false;
    }
    if (mounted) {
      if (_controller.state.pendingTransferWindowRecaps.isNotEmpty) {
        _scheduleTransferRecap();
      }
      setState(() {});
    }
  }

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
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached) {
        _controller.commitExternalChange();
      }
    }
  }

  bool _exitDialogOpen = false;
  bool _drainingMoments = false;
  bool _momentDrainScheduled = false;
  bool _drainingInbox = false;
  bool _inboxDrainScheduled = false;

  /// Планирует автоматическое открытие входящих, из-за которых остановился
  /// автопрогон. Сообщения показываются по одному, затем помечаются прочитанными.
  bool get _shouldDrainInbox =>
      _controller.autoStopReason == AutoAdvanceStopReason.inbox &&
      _controller.nextActionableUnreadInbox != null;

  void _scheduleInboxDrain() {
    if (!mounted || _inboxDrainScheduled || _drainingInbox) return;
    if (_recapDialogOpen || _drainingMoments) return;
    if (_controller.autoRunning || _controller.busy) return;
    if (_controller.state.mode == CareerMode.player) return;
    if (!_shouldDrainInbox) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    _inboxDrainScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _inboxDrainScheduled = false;
      await _drainInbox();
    });
  }

  /// Открывает непрочитанные «входящие, требующие действия» по очереди.
  Future<void> _drainInbox() async {
    if (!mounted || _drainingInbox) return;
    if (_recapDialogOpen || _drainingMoments) return;
    if (_controller.autoRunning || _controller.busy) return;
    if (!_shouldDrainInbox) return;
    if (_controller.state.mode == CareerMode.player) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    _drainingInbox = true;
    final total = _controller.state.inbox
        .where((m) => !m.isRead && m.requiresAction)
        .length;
    var shown = 0;
    try {
      while (mounted) {
        final currentRoute = ModalRoute.of(context);
        if (currentRoute != null && !currentRoute.isCurrent) break;
        final next = _controller.nextActionableUnreadInbox;
        if (next == null) break;
        shown++;
        _pauseAutoForInteraction();
        final action = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _InboxMessageDialog(
            message: next,
            index: shown,
            total: total,
          ),
        );
        if (!mounted) break;
        _controller.markInboxMessageRead(next.id);
        await _controller.commitExternalChange();
        if (!mounted) break;
        if (action == true) {
          await _handleInboxAction(next);
          if (!mounted) break;
        }
      }
    } finally {
      _drainingInbox = false;
    }
    if (mounted) setState(() {});
  }

  /// Планирует показ очереди кат-сцен, когда хаб свободен и автопрогон стоит.
  void _scheduleMomentDrain() {
    if (!mounted || _momentDrainScheduled || _drainingMoments) return;
    if (_controller.autoRunning || _controller.busy) return;
    if (_controller.state.mode == CareerMode.player) return;
    if (_controller.state.story.cues.isEmpty) return;
    // Поверх хаба открыт диалог или другой экран — подождём возвращения.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    _momentDrainScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _momentDrainScheduled = false;
      await _drainMoments();
    });
  }

  /// Показывает кат-сцены из очереди по одной, снимает их и сохраняет игру.
  Future<void> _drainMoments() async {
    if (!mounted || _drainingMoments) return;
    _drainingMoments = true;
    var processed = false;
    final shouldResume = _controller.autoStopReason == AutoAdvanceStopReason.moment;
    try {
      while (true) {
        if (!mounted) break;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) break;
        final cues = _controller.state.story.cues;
        if (cues.isEmpty) break;
        final cue = _controller.state.story.nextCue;
        if (cue == null) break;
        processed = true;
        if (!CutsceneSettingsController.instance.allows(cue)) {
          StoryEngine.takeCue(_controller.state, cue.id);
          continue;
        }
        final script = buildCutsceneScript(
          cue,
          data: _controller.data,
          career: _controller.state,
        );
        final reduceMotion = MotionScope.reduceMotionOf(context);
        if (!mounted) break;
        await showCutscene(
          context,
          cue: cue,
          script: script,
          reduceMotion: reduceMotion,
        );
        StoryEngine.takeCue(_controller.state, cue.id);
        await _controller.commitExternalChange();
        if (!mounted) break;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    } finally {
      _drainingMoments = false;
    }
    if (!mounted || !processed) return;
    setState(() {});
    if (shouldResume && !_controller.autoRunning && _controller.autoBlockReason == null) {
      _controller.startAutoAdvance();
    }
  }

  Future<void> _returnToMainMenu() async {
    await _controller.commitExternalChange();
    if (!mounted) return;
    // Возвращаемся к корневому маршруту (главному меню), даже если карьера была
    // начата через экран выбора клуба. Императивный pop() обходит PopScope.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _confirmExitHub() async {
    if (_exitDialogOpen) return;
    if (_controller.busy && !_controller.autoRunning) return;
    _pauseAutoForInteraction();
    _exitDialogOpen = true;
    bool? leave;
    try {
      leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('hub-exit-dialog'),
          backgroundColor: AppColors.surface,
          title: const Text(
            ArbStrings.hubExitTitle,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          content: Text(
            ArbStrings.hubExitBody,
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
          actions: [
            TextButton(
              key: const ValueKey('hub-exit-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(ArbStrings.cancel),
            ),
            FilledButton(
              key: const ValueKey('hub-exit-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(ArbStrings.hubExitConfirm),
            ),
          ],
        ),
      );
    } finally {
      _exitDialogOpen = false;
    }
    if (leave == true && mounted) {
      await _returnToMainMenu();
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

  Future<void> _showReport(MatchReport report, {String closeLabel = ArbStrings.continueGame}) async {
    _pauseAutoForInteraction();
    await showMatchReportDialog(
      context,
      data: _controller.data,
      report: report,
      userClubId: _controller.state.clubId,
      attendance: MatchdayEngine.attendanceFor(
        data: _controller.data,
        state: _controller.state,
        homeClubId: report.homeClubId,
        fixtureId: report.fixtureId,
      ),
      closeLabel: closeLabel,
    );
  }

  Future<void> _runPress(PressConference conference) async {
    _pauseAutoForInteraction();
    if (conference.questions.isEmpty) return;
    await showPressConferenceDialog(
      context,
      career: _controller.state,
      conference: conference,
      data: _controller.data,
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  bool _hasPressRecord(String fixtureId, {required bool preMatch}) {
    if (fixtureId.isEmpty) return false;
    for (final record in _controller.state.pressHistory) {
      if (record.fixtureId == fixtureId && record.preMatch == preMatch) return true;
    }
    return false;
  }

  /// Пресс-конференция перед ближайшим матчем — запускается только по кнопке.
  Future<void> _runPreMatchPress() async {
    _pauseAutoForInteraction();
    if (_controller.busy || _controller.autoRunning) return;
    final fixture = _controller.nextFixture;
    if (fixture == null) return;
    final conference = PressConference.beforeMatch(_controller.data, _controller.state, fixture);
    await _runPress(conference);
    if (mounted) setState(() {});
  }

  /// Послематчевая пресс-конференция — запускается только по кнопке из хаба.
  Future<void> _runPostMatchPress() async {
    _pauseAutoForInteraction();
    if (_controller.busy || _controller.autoRunning) return;
    final report = _controller.state.lastMatchReport;
    if (report == null) return;
    final conference = PressConference.afterMatch(_controller.data, _controller.state, report);
    await _runPress(conference);
    if (mounted) setState(() {});
  }

  /// Быстрая симуляция ближайшего матча без живого 2D-экрана и без
  /// автоматических пресс-конференций/установок.
  Future<void> _simulateNextMatch() async {
    _pauseAutoForInteraction();
    if (_controller.busy || _controller.autoRunning) return;
    final report = await _controller.simulateNextMatch();
    if (!mounted) return;
    if (report == null) {
      _showError();
      return;
    }
    _matchDayFlow = null;
    setState(() {});
    await _showReport(report);
    if (mounted) setState(() {});
  }

  /// Единый вход подготовки матча пользователя:
  /// день матча (подготовленный автопрогоном) → командная установка →
  /// «Подготовка к матчу» → живой 2D-матч → отчёт → послематчевый разбор.
  /// Пресс-конференции в этот поток не входят — они открываются кнопками.
  Future<void> _playNextMatch() async {
    _pauseAutoForInteraction();
    if (_controller.busy) return;
    var nextFixture = _controller.nextFixture;
    if (nextFixture == null) {
      _snack(ArbStrings.ui_207);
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
          _snack(ArbStrings.ui_208);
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
      _snack(ArbStrings.ui_207);
      return;
    }
    final fixture = nextFixture;
    var flow = _matchDayFlow;
    if (flow == null || flow.fixtureId != fixture.id) {
      flow = _MatchDayFlow(fixtureId: fixture.id, basePlan: _controller.state.tacticalPlan);
      _matchDayFlow = flow;
    }
    // 2. Командная установка — один раз на фикстур.
    if (!flow.talkDone) {
      final preTalk = TeamTalkEngine.preMatch(_controller.data, _controller.state, fixture);
      final preOption = await showTeamTalkDialog(
        context,
        talk: preTalk,
        onOptionSelected: (optionId) =>
            TeamTalkEngine.applyPreMatchDetailed(_controller.data, _controller.state, fixture, optionId),
      );
      if (!mounted) return;
      flow.talkDone = true;
      if (preOption != null) {
        await _controller.commitExternalChange();
        if (!mounted) return;
      }
    }
    // 4. «Подготовка к матчу» — последний экран перед стартовым свистком.
    // Убираем всплывающие сообщения хаба, чтобы они не перекрывали нижнюю
    // панель действий «Начать матч».
    ScaffoldMessenger.of(context).clearSnackBars();
    final initialPlan = flow.planOverride ?? _controller.state.tacticalPlan;
    final result = await showPreMatchAnalysisScreen(
      context,
      data: _controller.data,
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
        data: _controller.data,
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
      data: _controller.data,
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
    if (!outcome.reportShown) {
      await _showReport(report);
      if (!mounted) return;
    }
    final postTalk = TeamTalkEngine.postMatch(_controller.data, _controller.state, report);
    final postOption = await showTeamTalkDialog(
      context,
      talk: postTalk,
      onOptionSelected: (optionId) =>
          TeamTalkEngine.applyPostMatchDetailed(_controller.data, _controller.state, report, optionId),
    );
    if (!mounted) return;
    if (postOption != null) {
      await _controller.commitExternalChange();
      if (!mounted) return;
    }
    if (mounted) setState(() {});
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
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(ArbStrings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(ArbStrings.continueGame)),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _onFinishSeason() async {
    _pauseAutoForInteraction();
    final ok = await _confirm(
      ArbStrings.ui_209,
      ArbStrings.ui_210,
    );
    if (!ok) return;
    final result = await _controller.finishSeason();
    if (!mounted) return;
    if (result == null) {
      _showError();
      return;
    }
    await _showPendingTransferRecaps();
    if (!mounted) return;
    await showSeasonCeremonyDialog(
      context,
      data: _controller.data,
      career: _controller.state,
    );
    if (!mounted) return;
    // Эпоха карьеры попадает в «Зал славы» (альманах вне сейва).
    await AlmanacStore.instance.recordCareer(_controller.state, _controller.data);
    if (!mounted) return;
    _snack(ArbStrings.ui_208);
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
        builder: (_) => loaded.mode == CareerMode.player
            ? PlayerHubScreen(
                data: freshData,
                baseData: widget.baseData,
                initialCareer: loaded,
                repository: widget.repository,
              )
            : HubScreen(
                data: freshData,
                baseData: widget.baseData,
                initialCareer: loaded,
                repository: widget.repository,
              ),
      ),
    );
  }

  Future<void> _openWorld() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorldScreen(
          data: _controller.data,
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
          data: _controller.data,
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

  Future<void> _openClub(String clubId, {String? initialTab}) async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: _controller.data,
          career: _controller.state,
          clubId: clubId,
          onChanged: _controller.commitExternalChange,
          initialTab: initialTab,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _onStartNextSeason() async {
    _pauseAutoForInteraction();
    if (_controller.state.careerOver) return;
    final ok = await _confirm(
      ArbStrings.ui_211,
      ArbStrings.ui_964,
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
            ArbStrings.ui_212,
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
              child: const Text(ArbStrings.ui_213),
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
    // Архив сезона уже обновлён — фиксируем эпоху в альманахе.
    await AlmanacStore.instance.recordCareer(_controller.state, _controller.data);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(ArbStrings.ui_965((result.newSeason)), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Text(
            result.message,
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.35),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(ArbStrings.continueGame),
          ),
        ],
      ),
    );
  }

  Future<void> _acceptOffer(JobOffer offer, {required bool confirm}) async {
    _pauseAutoForInteraction();
    final club = _controller.data.clubById(offer.clubId);
    if (club == null) return;
    final league = _controller.data.leagueById(club.leagueId);
    if (confirm) {
      final current = _controller.club;
      final currentName = current?.name ?? ArbStrings.ui_214;
      final ok = await _confirm(
        ArbStrings.ui_966((club.name)),
        ArbStrings.ui_967((currentName), (club.name), (league?.name ?? '')),
      );
      if (!ok || !mounted) return;
    }
    final success = await _controller.acceptJobOffer(offer.id);
    if (!mounted) return;
    if (!success) {
      _showError();
      return;
    }
    _snack(ArbStrings.ui_968((club.name)));
  }

  Future<void> _declineOffer(JobOffer offer) async {
    _pauseAutoForInteraction();
    await _controller.declineJobOffer(offer.id);
    if (!mounted) return;
    final club = _controller.data.clubById(offer.clubId);
    _snack(ArbStrings.ui_969((club?.name ?? ArbStrings.ui_1223)));
  }

  Future<void> _endCareer() async {
    _pauseAutoForInteraction();
    final ok = await _confirm(
      ArbStrings.ui_215,
      ArbStrings.ui_216,
    );
    if (!ok || !mounted) return;
    await _controller.endCareer();
    if (!mounted) return;
    final state = _controller.state;
    // Эпоха в альманах и прощальный «Фильм карьеры» из хроники.
    await AlmanacStore.instance.recordCareer(state, _controller.data);
    StoryEngine.enqueueCutscene(
      state,
      'career_film',
      params: {'coach': state.coachName, 'title': state.coachName},
      priority: 3,
      source: 'career_end',
      date: state.date,
      onceKey: 'career_film:${state.careerSeed}',
    );
    await _controller.commitExternalChange();
    if (!mounted) return;
    _scheduleMomentDrain();
  }

  Widget _buildCareerOverScreen(BuildContext context, CareerState state) {
    final reason = state.careerOverReason.isNotEmpty
        ? state.careerOverReason
        : ArbStrings.ui_217;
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
                    ArbStrings.ui_218,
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
                    ArbStrings.ui_970((state.coachName), (state.coachReputation)),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textDim),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.center,
                    child: FilledButton.icon(
                      onPressed: _returnToMainMenu,
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: const Text(ArbStrings.ui_219),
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
                        const Text(ArbStrings.ui_212, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          ArbStrings.ui_971((state.coachName), (state.coachReputation), (state.season)),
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
                    label: const Text(ArbStrings.ui_220, style: TextStyle(fontSize: 11.5)),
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
                      const SectionTitle(ArbStrings.ui_221, icon: Icons.work_outline_rounded),
                      const SizedBox(height: 6),
                      Expanded(
                        child: state.jobOffers.isEmpty
                            ? Center(
                                child: Text(
                                  ArbStrings.ui_222,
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
                                  final club = _controller.data.clubById(offer.clubId);
                                  if (club == null) return const SizedBox.shrink();
                                  final league = _controller.data.leagueById(club.leagueId);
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
                                                ArbStrings.ui_972((league?.name ?? ''), (club.reputation)),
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
                                            label: const Text(ArbStrings.ui_223, style: TextStyle(fontSize: 11.5)),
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

  Future<void> _openCoachProfile() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CoachProfileScreen(data: _controller.data, career: _controller.state),
      ),
    );
  }

  Future<void> _openInbox() async {
    _pauseAutoForInteraction();
    _controller.markAllInboxRead();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _InboxDialog(
        items: List<InboxMessage>.of(_controller.state.inbox),
        onReadAll: () => _controller.markAllInboxRead(),
        onAction: (message) async {
          Navigator.of(dialogContext).pop();
          if (mounted) await _handleInboxAction(message);
        },
      ),
    );
  }

  Future<void> _handleInboxAction(InboxMessage message) async {
    _pauseAutoForInteraction();
    final type = message.actionType ?? '';
    final target = message.targetId ?? '';
    if (type == transferOfferInboxAction) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TransfersScreen(
            data: _controller.data,
            career: _controller.state,
            initialTab: 2,
            onChanged: _controller.commitExternalChange,
          ),
        ),
      );
    } else if ((type == 'player' ||
            type == 'squad' ||
            type == 'contract' ||
            type == 'injury' ||
            type == 'transfer') &&
        target.isNotEmpty &&
        _controller.state.players.containsKey(target)) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerScreen(
            data: _controller.data,
            career: _controller.state,
            playerId: target,
          ),
        ),
      );
    } else if (type == 'finance') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                child: FinanceScreen(
                  data: _controller.data,
                  career: _controller.state,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      );
    } else if (type == 'board') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                child: BoardScreen(
                  data: _controller.data,
                  career: _controller.state,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      );
    } else if (type == 'club') {
      if (target.isNotEmpty && _controller.data.clubById(target) != null) {
        await _openClub(target);
      } else {
        await _openClub(_controller.state.clubId);
      }
    } else if (type == 'event') {
      await _handleClubEvent(target);
    } else {
      await _openClub(_controller.state.clubId, initialTab: 'squad');
    }
    if (mounted) await _controller.commitExternalChange();
  }

  Future<void> _openJournal() async {
    _pauseAutoForInteraction();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChronicleScreen(data: _controller.data, career: _controller.state),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _handleClubEvent(String eventId) async {
    // Решение может быть как активным, так и ожидающим в очереди.
    final active = _controller.state.clubEvents.eventById(eventId);
    if (active == null) return;
    final selected = await showChoiceReactionDialog(
      context,
      title: active.title,
      subtitle: _controller.club?.name ?? '',
      body: active.body,
      options: [
        for (final choice in active.choices)
          ChoiceReactionOption(
            id: choice.id,
            label: choice.label,
            description: choice.description,
          ),
      ],
      sectionTitle: ArbStrings.clubEventChoiceTitle,
      reactionsTitle: '',
      effectsTitle: ArbStrings.teamTalkEffectsTitle,
      continueLabel: ArbStrings.continueGame,
      keyPrefix: 'club-event',
      icon: Icons.event_available_outlined,
      onOptionSelected: (choiceId) {
        final outcome = ClubEventEngine.resolve(
          _controller.data,
          _controller.state,
          eventId,
          choiceId,
        );
        return ChoiceReactionResult(
          message: outcome.message,
          effects: outcome.effects,
        );
      },
    );
    if (!mounted) return;
    if (selected != null) {
      await _controller.commitExternalChange();
      if (!mounted) return;
      setState(() {});
    }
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
    if (_controller.state.isPlayerCareer) {
      return PlayerHubScreen(
        data: _controller.data,
        baseData: widget.baseData,
        initialCareer: _controller.state,
        repository: widget.repository,
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final state = _controller.state;
        _scheduleTransferRecap();
        _scheduleMomentDrain();
        _scheduleInboxDrain();
        final club = _controller.club;
        final phone = usePhoneLayout(context);
        if (club == null) {
          if (state.careerOver) {
            return _buildCareerOverScreen(context, state);
          }
          if (state.clubId.isEmpty || state.jobOffers.isNotEmpty) {
            return _buildUnemployedScreen(context, state);
          }
          return const Scaffold(
            body: Center(child: Text(ArbStrings.ui_224)),
          );
        }
        return ClubIdentityScope(
          identity: ClubIdentity.fromClub(club),
          child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _confirmExitHub();
          },
          child: Scaffold(
            body: AtmosphereScene(
              kind: _atmosphereKind(state),
              child: SafeArea(
                child: Stack(
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: kAppMaxContentWidth),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            phone ? 8 : 12,
                            phone ? 4 : 8,
                            phone ? 8 : 12,
                            phone ? 5 : 10,
                          ),
                          child: Column(
                            children: [
                              _buildHeader(context, state, club),
                              SizedBox(height: phone ? 5 : 8),
                              Expanded(
                                child: AdaptiveRow(
                                  breakpoint: 760,
                                  children: [
                                    Expanded(flex: 5, child: _buildOverview(context, state, club)),
                                    SizedBox(width: phone ? 6 : 10),
                                    Expanded(flex: 6, child: _buildStandings(context, state, club)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_controller.busy && !_controller.autoRunning)
                      Positioned.fill(
                        child: AbsorbPointer(
                          absorbing: !_controller.simulatingSeason,
                          child: ColoredBox(
                            color: const Color(0x99000000),
                            child: Center(
                              child: Panel(
                                key: const ValueKey('season-progress'),
                                variant: PanelVariant.hero,
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_controller.simulatingSeason) ...[
                                      const Text(
                                        ArbStrings.seasonSimulating,
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                                      ),
                                      const SizedBox(height: 10),
                                      LinearProgressIndicator(
                                        value: _controller.simulationProgress,
                                        minHeight: 7,
                                        backgroundColor: AppColors.surfaceHigher,
                                        color: AppColors.accent,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${(_controller.simulationProgress * 100).round()}% · '
                                        '${_controller.simulationDaysDone} / 400',
                                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                      ),
                                      const SizedBox(height: 8),
                                      OutlinedButton(
                                        key: const ValueKey('season-cancel'),
                                        onPressed: _controller.cancelSeasonSimulation,
                                        child: const Text(ArbStrings.cancelSimulation),
                                      ),
                                    ] else ...[
                                      const SizedBox(
                                        width: 30,
                                        height: 30,
                                        child: CircularProgressIndicator(strokeWidth: 2.5),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        ArbStrings.ui_225,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        );
      },
    );
  }

  /// Мини-церемония награждения в хабе после завершения сезона: кубок на
  /// подиуме и заголовок церемонии.
  Widget _buildSeasonCeremony() {
    Widget podium(int place, double height, Color color) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$place',
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: color),
          ),
          const SizedBox(height: 1),
          Container(
            width: 22,
            height: height,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withValues(alpha: 0.75), color.withValues(alpha: 0.25)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
              border: Border.all(color: color.withValues(alpha: 0.6)),
            ),
          ),
        ],
      );
    }

    return Row(
      key: const ValueKey('season-ceremony'),
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppColors.gold.withValues(alpha: 0.35),
                Color.lerp(AppColors.surface, AppColors.gold, 0.15)!,
              ],
            ),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.8), width: 1.6),
            boxShadow: AppShadows.glow(AppColors.gold, 0.28),
          ),
          child: Icon(Icons.emoji_events_rounded, size: 26, color: AppColors.gold),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ArbStrings.seasonCeremonyTitle,
                style: AppTypography.title(size: 13.5, color: AppColors.gold),
              ),
              Text(
                ArbStrings.seasonCeremonySubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption(size: 9.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            podium(2, 14, AppColors.info),
            const SizedBox(width: 3),
            podium(1, 20, AppColors.gold),
            const SizedBox(width: 3),
            podium(3, 10, AppColors.teal),
          ],
        ),
      ],
    );
  }

  AtmosphereKind _atmosphereKind(CareerState state) {
    if (_controller.seasonFinished) return AtmosphereKind.trophyHall;
    final next = _controller.nextFixture;
    if (next != null) {
      final cup = CupEngine.competitionForFixture(next);
      final euro = EuropeanCupEngine.competitionForFixture(next);
      if (cup != null || euro != null) return AtmosphereKind.cupNight;
      if (next.date == isoDate(state.date)) return AtmosphereKind.eveningStadium;
    }
    return AtmosphereKind.dayStadium;
  }

  Widget _buildHeader(BuildContext context, CareerState state, Club club) {
    final league = _controller.data.leagueById(club.leagueId);
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    final identity = ClubIdentity.fromClub(club);
    Widget frame(Widget child) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: AppGradients.club(primary, secondary),
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: primary.withValues(alpha: 0.42)),
            boxShadow: AppShadows.card,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: KitPatternOverlay(
                  identity: identity,
                  opacity: 0.13,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                ),
              ),
              Positioned(
                right: -8,
                top: -10,
                child: CrestWatermark(
                  asset: club.badgeAsset,
                  size: 88,
                  opacity: 0.10,
                  alignment: Alignment.topRight,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: child,
              ),
            ],
          ),
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 1500;
        final narrow = constraints.maxWidth < 560;
        final gap = compact ? 2.0 : 6.0;
        final backButton = IconButton(
          key: const ValueKey('hub-exit-back'),
          onPressed: _confirmExitHub,
          tooltip: ArbStrings.ui_226,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceHigh,
            side: BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            minimumSize: Size.square(narrow ? 44 : 38),
            maximumSize: Size.square(narrow ? 44 : 38),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
        );
        final badge = Hero(
          tag: 'club-badge-${club.id}',
          child: ClubBadge(
            asset: club.badgeAsset,
            name: club.name,
            primary: primary,
            secondary: secondary,
            size: narrow ? 36 : 40,
            ring: true,
          ),
        );
        final title = InkWell(
          key: const ValueKey('hub-open-profile'),
          borderRadius: BorderRadius.circular(8),
          onTap: _openCoachProfile,
          child: Tooltip(
            message: ArbStrings.ui_227,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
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
          ),
        );
        final dateChip = Container(
          padding: EdgeInsets.symmetric(horizontal: narrow ? 5 : (compact ? 6 : 8), vertical: 6),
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
                narrow || compact ? formatShortDate(state.date) : formatDateLongRu(state.date),
                style: TextStyle(fontSize: narrow ? 10 : (compact ? 10.5 : 11.5), fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );
        final actions = [
          _HeaderAction(
            icon: Icons.shield_outlined,
            label: ArbStrings.ui_177,
            compact: narrow ? true : compact,
            touchFriendly: narrow,
            onTap: () => _openClub(state.clubId),
          ),
          _HeaderAction(
            icon: Icons.public_rounded,
            label: ArbStrings.ui_228,
            compact: narrow ? true : compact,
            touchFriendly: narrow,
            onTap: _openWorld,
          ),
          _HeaderAction(
            icon: Icons.save_outlined,
            label: ArbStrings.savesTitle,
            compact: narrow ? true : compact,
            touchFriendly: narrow,
            onTap: _openSaves,
          ),
          _HeaderAction(
            icon: Icons.mail_outline_rounded,
            label: ArbStrings.ui_229,
            compact: narrow ? true : compact,
            touchFriendly: narrow,
            badge: state.unreadInboxCount,
            onTap: _openInbox,
          ),
          _HeaderAction(
            icon: Icons.menu_book_rounded,
            label: ArbStrings.journalTitle,
            compact: narrow ? true : compact,
            touchFriendly: narrow,
            onTap: _openJournal,
          ),
        ];
        if (narrow) {
          return frame(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    backButton,
                    const SizedBox(width: 6),
                    badge,
                    const SizedBox(width: 7),
                    Expanded(child: title),
                    const SizedBox(width: 5),
                    dateChip,
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(child: Center(child: actions[i])),
                    ],
                  ],
                ),
              ],
            ),
          );
        }
        return frame(
          Row(
            children: [
              backButton,
              const SizedBox(width: 8),
              badge,
              const SizedBox(width: 9),
              Expanded(child: title),
              const SizedBox(width: 6),
              dateChip,
              SizedBox(width: gap),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                actions[i],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildOverview(BuildContext context, CareerState state, Club club) {
    final autoStatus = _buildAutoAdvanceStatus(state);
    final league = _controller.league;
    final next = _controller.nextFixture;
    final seasonFinished = _controller.seasonFinished;
    final fixtures = league == null ? const <Fixture>[] : _controller.data.fixturesOfLeague(league.id);
    final played = fixtures.where((fixture) => state.results.containsKey(fixture.id)).length;
    final topScorer = _topScorer(state, club.id);
    final visibleNews = state.visibleNews(_controller.data);
    final mainArticle = NewsEngine.frontPageArticle(visibleNews);
    final newsSliderItems = mainArticle == null
        ? visibleNews.take(8).toList(growable: false)
        : [
            mainArticle,
            ...visibleNews.where((article) => article.id != mainArticle.id).take(7),
          ];
    final compact = usePhoneLayout(context) || useShortLayout(context);
    final lastReport = state.lastMatchReport;
    final postPressPending = lastReport != null &&
        !_hasPressRecord(lastReport.fixtureId, preMatch: false);
    // Кнопки прессы и симуляции показываем только перед самым матчем
    // (день матча или канун), когда основной кнопкой уже является «К матчу».
    final nearMatch = next != null &&
        !seasonFinished &&
        !state.careerOver &&
        _controller.matchBlocksAutoAdvance;
    final prePressPending = nearMatch && !_hasPressRecord(next.id, preMatch: true);
    final showPressButton = !state.careerOver && !seasonFinished && (postPressPending || prePressPending);
    final flowForNext = next != null && _matchDayFlow?.fixtureId == next.id
        ? _matchDayFlow
        : null;
    final matchDaySteps = next == null
        ? const <MatchDayStep>[]
        : MatchDayStepsEngine.build(
            _controller.data,
            state,
            next,
            talkDone: flowForNext?.talkDone ?? false,
            analysisDone: flowForNext?.analysisDone ?? false,
          );
    final actionsBlocked = _controller.busy || _controller.autoRunning;

    return Panel(
      padding: EdgeInsets.fromLTRB(compact ? 8 : 12, compact ? 7 : 10, compact ? 8 : 12, compact ? 7 : 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle(ArbStrings.ui_230, icon: Icons.event_rounded),
            SizedBox(height: compact ? 4 : 6),
            if (state.jobOffers.isNotEmpty) ...[
              _buildJobOffersCard(state),
              SizedBox(height: compact ? 5 : 8),
            ],
            if (next != null)
              _NextMatchCard(
                data: _controller.data,
                club: club,
                league: league,
                fixture: next,
                steps: matchDaySteps,
                postPressPending: postPressPending,
                compact: compact,
              )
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
                    if (seasonFinished && !state.careerOver) ...[
                      _buildSeasonCeremony(),
                      const SizedBox(height: 8),
                    ],
                    Text(
                      state.careerOver
                          ? ArbStrings.ui_218
                          : (seasonFinished ? ArbStrings.ui_231 : ArbStrings.ui_232),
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
                              : ArbStrings.ui_233)
                          : (seasonFinished
                              ? ArbStrings.ui_973((state.season))
                              : ArbStrings.ui_234),
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            SizedBox(height: compact ? 5 : 8),
            if (autoStatus != null) ...[
              autoStatus,
              SizedBox(height: compact ? 4 : 6),
            ],
            Wrap(
              spacing: compact ? 4 : 7,
              runSpacing: compact ? 4 : 7,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!seasonFinished && next != null) ...[
                  if (_controller.autoRunning)
                    FilledButton.icon(
                      key: const ValueKey('auto-stop'),
                      onPressed: _controller.stopAutoAdvance,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: compact ? 5 : 9),
                        minimumSize: Size(0, compact ? 32 : 38),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.pause_rounded, size: compact ? 14 : 16),
                      label: Text(ArbStrings.ui_235, style: TextStyle(fontSize: compact ? 10 : 12)),
                    )
                  else if (_controller.matchBlocksAutoAdvance)
                    FilledButton.icon(
                      key: const ValueKey('go-match'),
                      onPressed: _controller.busy ? null : _playNextMatch,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: compact ? 5 : 9),
                        minimumSize: Size(0, compact ? 32 : 38),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.sports_soccer_rounded, size: compact ? 14 : 16),
                      label: Text(ArbStrings.ui_236, style: TextStyle(fontSize: compact ? 10 : 12)),
                    )
                  else
                    FilledButton.icon(
                      key: const ValueKey('auto-play'),
                      onPressed: _controller.busy ? null : _controller.startAutoAdvance,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: compact ? 5 : 9),
                        minimumSize: Size(0, compact ? 32 : 38),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.play_arrow_rounded, size: compact ? 15 : 17),
                      label: Text(ArbStrings.ui_237, style: TextStyle(fontSize: compact ? 10 : 12)),
                    ),
                ],
                if (showPressButton)
                  Semantics(
                    button: true,
                    label: postPressPending
                        ? ArbStrings.hubPressAfter
                        : ArbStrings.hubPressBefore,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        TextButton.icon(
                          key: const ValueKey('hub-press-conference'),
                          onPressed: actionsBlocked
                              ? null
                              : () => postPressPending ? _runPostMatchPress() : _runPreMatchPress(),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.onAccent,
                            backgroundColor: AppColors.teal,
                            disabledForegroundColor: AppColors.onAccent.withValues(alpha: 0.55),
                            disabledBackgroundColor: AppColors.teal.withValues(alpha: 0.45),
                            side: BorderSide(color: AppColors.teal),
                            elevation: 1,
                            shadowColor: AppColors.teal.withValues(alpha: 0.45),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            minimumSize: Size(0, compact ? 32 : 38),
                            padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: Icon(Icons.mic_none_rounded, size: compact ? 15 : 17),
                          label: Text(
                            postPressPending
                                ? ArbStrings.hubPressPostButton
                                : ArbStrings.hubPressPreButton,
                            style: TextStyle(fontSize: compact ? 10 : 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                        Positioned(
                          right: -3,
                          top: -5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.danger,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              ArbStrings.pressLiveBadge,
                              style: const TextStyle(
                                fontSize: 6.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                                color: Colors.white,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (nearMatch)
                  Semantics(
                    button: true,
                    label: ArbStrings.hubSimulateHint,
                    child: IconButton(
                      key: const ValueKey('hub-simulate-match'),
                      tooltip: ArbStrings.hubSimulateHint,
                      onPressed: actionsBlocked ? null : _simulateNextMatch,
                      style: IconButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        backgroundColor: AppColors.surfaceHigh,
                        side: BorderSide(color: AppColors.accent.withValues(alpha: 0.45)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        minimumSize: Size.square(compact ? 32 : 38),
                        maximumSize: Size.square(compact ? 32 : 38),
                        padding: EdgeInsets.zero,
                      ),
                      icon: Icon(Icons.fast_forward_rounded, size: compact ? 17 : 19),
                    ),
                  ),
                if (!seasonFinished && next == null)
                  FilledButton.icon(
                    onPressed: _controller.busy ? null : _onFinishSeason,
                    icon: const Icon(Icons.fast_forward_rounded, size: 17),
                    label: const Text(ArbStrings.ui_238),
                  ),
                if (seasonFinished && state.careerOver)
                  FilledButton.icon(
                    onPressed: _returnToMainMenu,
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text(ArbStrings.ui_219),
                  ),
                if (seasonFinished && !state.careerOver)
                  FilledButton.icon(
                    onPressed: _controller.busy ? null : _onStartNextSeason,
                    icon: const Icon(Icons.emoji_events_outlined, size: 17),
                    label: const Text(ArbStrings.ui_239),
                  ),
              ],
            ),
            if (nearMatch && !compact) ...[
              const SizedBox(height: 4),
              Text(
                ArbStrings.hubSimulateHint,
                key: const ValueKey('hub-simulate-hint'),
                style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
              ),
            ],
            SizedBox(height: compact ? 4 : 6),
            // Главная новость сразу под кнопками матча, чтобы быть видимой
            // на первом экране хаба (включая ландшафтный телефон).
            SectionTitle(
              ArbStrings.ui_241,
              icon: Icons.newspaper_rounded,
              trailing: TextButton(
                onPressed: () => _openNews(),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6, vertical: 0),
                  minimumSize: Size(0, compact ? 18 : 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  ArbStrings.ui_242,
                  style: TextStyle(fontSize: compact ? 10 : 10.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            SizedBox(height: compact ? 2 : 4),
            if (mainArticle == null)
              Text(ArbStrings.ui_243, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted))
            else
              _NewsSlider(
                articles: newsSliderItems,
                compact: compact,
                onOpen: (article) => _openNews(articleId: article.id),
              ),
            SizedBox(height: compact ? 5 : 8),
            _buildSaveStatus(),
            SizedBox(height: compact ? 5 : 8),
            _buildBoardMiniCard(state),
            if (state.story.activeArcs.isNotEmpty) ...[
              SizedBox(height: compact ? 5 : 8),
              _buildStoryCard(state),
            ],
            if (state.story.worldFeed.isNotEmpty) ...[
              SizedBox(height: compact ? 5 : 8),
              _buildWorldFeedCard(state),
            ],
            SizedBox(height: compact ? 5 : 8),
            _buildPromisesCard(state),
            SizedBox(height: compact ? 5 : 8),
            _buildStaffCard(state),
            SizedBox(height: compact ? 5 : 8),
            _buildTrophyCard(state),
            if (_matchDayFlow?.planOverride != null) ...[
              const SizedBox(height: 6),
              Text(
                ArbStrings.ui_240,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.accent),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              ArbStrings.ui_974((league?.shortName ?? ''), (played), (fixtures.length)),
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
                          ArbStrings.ui_975((topScorer.$1), (topScorer.$2)),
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
                onTap: () => _showReport(state.lastMatchReport!, closeLabel: ArbStrings.close),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Активные сюжеты карьеры: арки Режиссёра историй с прогрессом стадий.
  Widget _buildStoryCard(CareerState state) {
    final arcs = state.story.activeArcs.take(3).toList(growable: false);
    return Container(
      key: const ValueKey('hub-story-card'),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_rounded, size: 15, color: AppColors.accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  ArbStrings.hubStoryCardTitle,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                '${state.story.activeArcs.length}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.accent),
              ),
            ],
          ),
          for (final arc in arcs) ...[
            const SizedBox(height: 5),
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    StoryArcLibrary.progressLabel(arc),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// «Лента мира»: события других клубов и тренеров (ИИ-мир живёт сам).
  Widget _buildWorldFeedCard(CareerState state) {
    final items = state.story.worldFeed.take(3).toList(growable: false);
    IconData iconFor(String kind) => switch (kind) {
          'manager' => Icons.swap_horiz_rounded,
          'pressure' => Icons.local_fire_department_rounded,
          'takeover' => Icons.handshake_rounded,
          'transfer' => Icons.euro_rounded,
          'wonderkid' => Icons.auto_awesome_rounded,
          'leader' => Icons.emoji_events_outlined,
          'bottom' => Icons.trending_down_rounded,
          _ => Icons.public_rounded,
        };
    return Container(
      key: const ValueKey('hub-world-feed'),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.public_rounded, size: 15, color: AppColors.info),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  ArbStrings.hubWorldFeedTitle,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          for (final item in items) ...[
            const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(iconFor(item.kind), size: 13, color: AppColors.info),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.25,
                      fontWeight: item.importance >= 3 ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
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
                ArbStrings.ui_976((formatDateLongRu(state.date))),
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
        text = ArbStrings.ui_977((state.unreadInboxCount));
        actionLabel = ArbStrings.ui_244;
        action = _openInbox;
        break;
      case AutoAdvanceStopReason.moment:
        color = AppColors.accent;
        icon = Icons.movie_filter_rounded;
        text = ArbStrings.hubMomentPending;
        break;
      case AutoAdvanceStopReason.matchDay:
        color = AppColors.accent;
        icon = Icons.sports_soccer_rounded;
        final next = _controller.nextFixture;
        final matchText = next == null ? ArbStrings.ui_245 : _fixtureOpponentLabel(next);
        text = _controller.matchPendingToday
            ? ArbStrings.ui_978((matchText))
            : ArbStrings.ui_979((matchText));
        break;
      case AutoAdvanceStopReason.manual:
        color = AppColors.textMuted;
        icon = Icons.pause_circle_outline_rounded;
        text = ArbStrings.ui_246;
        break;
      case AutoAdvanceStopReason.seasonFinished:
        color = AppColors.teal;
        icon = Icons.emoji_events_outlined;
        text = ArbStrings.ui_247;
        break;
      case AutoAdvanceStopReason.careerOver:
        color = AppColors.danger;
        icon = Icons.info_outline_rounded;
        text = ArbStrings.ui_248;
        break;
      case AutoAdvanceStopReason.error:
        color = AppColors.danger;
        icon = Icons.error_outline_rounded;
        text = _controller.error ?? ArbStrings.ui_249;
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
    final name = _controller.data.clubById(opponentId)?.name ?? ArbStrings.ui_250;
    return isHome ? ArbStrings.ui_980((name)) : ArbStrings.ui_981((name));
  }

  Widget _buildBoardMiniCard(CareerState state) {
    final confidence = state.boardConfidence;
    final color = confidence >= 70
        ? AppColors.teal
        : (confidence >= 50 ? AppColors.accent : (confidence >= 30 ? AppColors.warning : AppColors.danger));
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openClub(state.clubId, initialTab: 'board'),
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
                    ArbStrings.ui_251,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  ArbStrings.ui_982((confidence)),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              ArbStrings.ui_983((state.objectiveText.toLowerCase()), (state.objectiveTarget)),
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

  Widget _buildSaveStatus() {
    final error = _controller.saveError;
    final savedAt = _controller.lastSavedAt;
    if (error != null) {
      return Container(
        key: const ValueKey('save-error-banner'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 14, color: AppColors.danger),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${ArbStrings.saveStatusError}: $error',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }
    if (savedAt == null && !_controller.saving) return const SizedBox.shrink();
    final time = '${savedAt?.hour.toString().padLeft(2, '0') ?? '--'}:'
        '${savedAt?.minute.toString().padLeft(2, '0') ?? '--'}';
    return Row(
      key: const ValueKey('save-status'),
      children: [
        Icon(Icons.cloud_done_outlined, size: 13, color: AppColors.teal),
        const SizedBox(width: 5),
        Text(
          '${_controller.saving ? ArbStrings.loadingSave : ArbStrings.saveStatusSaved} · $time',
          style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildPromisesCard(CareerState state) {
    final promises = state.pressMemory.promises;
    final pressure = state.mediaMemory.pressure;
    final active = promises.where((p) => p.isActive).toList(growable: false);
    return Container(
      key: const ValueKey('hub-promises-card'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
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
              Icon(Icons.campaign_outlined, size: 14, color: AppColors.warning),
              const SizedBox(width: 5),
              Flexible(
                flex: 2,
                child: Text(
                  ArbStrings.promisesTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                flex: 3,
                child: Text(
                  '${ArbStrings.mediaPressureTitle}: $pressure% '
                  '(${pressure >= 60 ? ArbStrings.mediaPressureHigh : ArbStrings.mediaPressureNormal})',
                  key: const ValueKey('hub-media-pressure'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: pressure >= 60 ? AppColors.danger : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (promises.isEmpty)
            Text(
              '—',
              style: TextStyle(fontSize: 10, color: AppColors.textMuted),
            )
          else
            for (final promise in promises.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  key: ValueKey('hub-promise-${promise.key}'),
                  children: [
                    Expanded(
                      child: Text(
                        promise.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (promise.deadline.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          '${ArbStrings.promiseUntil} ${promise.deadline}',
                          style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                        ),
                      ),
                    const SizedBox(width: 5),
                    Text(
                      promise.status == PressPromise.active
                          ? ArbStrings.promiseStatusActive
                          : (promise.status == PressPromise.fulfilled
                              ? ArbStrings.promiseStatusFulfilled
                              : ArbStrings.promiseStatusBroken),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: promise.status == PressPromise.broken
                            ? AppColors.danger
                            : (promise.status == PressPromise.fulfilled
                                ? AppColors.teal
                                : AppColors.warning),
                      ),
                    ),
                  ],
                ),
              ),
          if (active.isEmpty && promises.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                ArbStrings.promiseStatusActive,
                style: TextStyle(fontSize: 9, color: AppColors.textDim),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(CareerState state) {
    return InkWell(
      key: const ValueKey('hub-staff-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openClub(state.clubId, initialTab: 'staff'),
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
                    ArbStrings.ui_252,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    ArbStrings.ui_253,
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
    final total = clubId.isEmpty ? 0 : TrophyEngine.clubTotalHonours(_controller.data, state, clubId);
    final thisSeason = clubId.isEmpty ? 0 : TrophyEngine.currentSeasonHonours(_controller.data, state, clubId).length;
    return InkWell(
      key: const ValueKey('hub-trophy-room-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openClub(state.clubId, initialTab: 'trophies'),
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
                    ArbStrings.ui_984((total)),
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
                        ? ArbStrings.ui_985((thisSeason))
                        : ArbStrings.ui_254,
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
                  ArbStrings.ui_255,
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
    final club = _controller.data.clubById(offer.clubId);
    if (club == null) return const SizedBox.shrink();
    final league = _controller.data.leagueById(club.leagueId);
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
            message: ArbStrings.ui_986((club.name)),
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
            message: ArbStrings.ui_256,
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
        name = _controller.data.playerById(entry.key)?.shortName;
      }
    }
    if (name == null || goals == 0) return null;
    return (name, goals);
  }

  Widget _buildStandings(BuildContext context, CareerState state, Club club) {
    return LeagueStandingsPanel(
      data: _controller.data,
      league: _controller.league,
      table: _controller.table,
      userClubId: club.id,
      rowKeyPrefix: 'hub-standings-row',
      onClubTap: (clubId) => _openClub(clubId),
      onAllCompetitions: _openWorld,
    );
  }
}


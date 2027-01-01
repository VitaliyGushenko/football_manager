import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/motion_kit.dart';
import '../../services/audio/ui_feedback.dart';
import '../common/widgets.dart';
import 'press_room.dart';

import '../../l10n/arb_consts.dart';

Future<void> showPressConferenceDialog(
  BuildContext context, {
  required CareerState career,
  required PressConference conference,
  GameData? data,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PressDialog(career: career, conference: conference, data: data),
  );
}

class _PressDialog extends StatefulWidget {
  const _PressDialog({required this.career, required this.conference, this.data});

  final CareerState career;
  final PressConference conference;
  final GameData? data;

  @override
  State<_PressDialog> createState() => _PressDialogState();
}

class _PressDialogState extends State<_PressDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _flash;
  final ScrollController _scroll = ScrollController();
  int _index = 0;
  bool _isFollowUp = false;
  bool _nextIsFollowUp = false;
  bool _completed = false;
  bool _showSummary = false;
  bool _skipped = false;
  PressQuestion? _activeFollowUp;
  PressQuestion? _pendingFollowUp;
  PressAnswer? _answer;
  PressOutcome? _outcome;
  String? _reaction;
  final List<PressResponseRecord> _responses = [];

  @override
  void initState() {
    super.initState();
    _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!MotionScope.reduceMotionOf(context)) _flash.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _flash.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Fixture? _fixtureFor(String fixtureId) {
    if (fixtureId.isEmpty) return null;
    final data = widget.data;
    final state = widget.career;
    if (data != null) {
      for (final fixture in data.fixturesOfClub(state.clubId)) {
        if (fixture.id == fixtureId) return fixture;
      }
    }
    for (final fixture in state.fixtures) {
      if (fixture.id == fixtureId) return fixture;
    }
    return null;
  }

  MatchReport? _reportFor(String fixtureId) {
    final report = widget.career.lastMatchReport;
    if (report != null && report.fixtureId == fixtureId) return report;
    return null;
  }

  PressQuestion? get _currentQuestion {
    if (_isFollowUp) return _activeFollowUp;
    final questions = widget.conference.questions;
    if (questions.isEmpty || _index < 0 || _index >= questions.length) return null;
    return questions[_index];
  }

  bool get _isLastMain => _index >= widget.conference.questions.length - 1;

  Club? get _club {
    final data = widget.data;
    if (data == null) return null;
    return data.clubById(widget.career.clubId);
  }

  Color get _clubPrimary {
    final club = _club;
    if (club == null) return AppColors.accent;
    return colorFromHex(club.colors.primary);
  }

  Color get _clubSecondary {
    final club = _club;
    if (club == null) return AppColors.teal;
    return colorFromHex(club.colors.secondary);
  }

  String get _clubMonogram {
    final club = _club;
    if (club == null) return '';
    if (club.shortName.trim().isNotEmpty) return club.shortName.trim();
    return club.name.trim();
  }

  void _scrollToTopSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _answerQuestion(PressQuestion question, PressAnswer answer) {
    if (_answer != null) return;
    final fixtureId = widget.conference.fixtureId;
    final outcome = PressConference.applyOutcome(
      widget.career,
      question,
      answer,
      data: widget.data,
      fixture: _fixtureFor(fixtureId),
      report: widget.conference.preMatch ? null : _reportFor(fixtureId),
      preMatch: widget.conference.preMatch,
      eligiblePlayerIds: widget.conference.eligiblePlayerIds,
    );
    _responses.add(PressResponseRecord.fromAnswer(
      question,
      answer,
      followUp: _isFollowUp,
    ));
    final followUp = question.followUpFor(answer);
    final pending = !_isFollowUp && answer.provokesFollowUp && followUp != null ? followUp : null;
    setState(() {
      _answer = answer;
      _reaction = outcome.reaction;
      _outcome = outcome;
      _pendingFollowUp = pending;
      _nextIsFollowUp = pending != null;
    });
    _scrollToTopSoon();
    _flash.forward(from: 0);
    UiFeedback.instance.confirm();
  }

  void _next() {
    if (_nextIsFollowUp) {
      final followUp = _pendingFollowUp;
      setState(() {
        _activeFollowUp = followUp;
        _isFollowUp = true;
        _nextIsFollowUp = false;
        _pendingFollowUp = null;
        _answer = null;
        _reaction = null;
        _outcome = null;
      });
      _scrollToTopSoon();
      _flash.forward(from: 0);
      UiFeedback.instance.tap();
      return;
    }
    if (_isFollowUp) {
      if (_isLastMain) {
        _finish(skipped: false);
        return;
      }
      setState(() {
        _index++;
        _isFollowUp = false;
        _activeFollowUp = null;
        _answer = null;
        _reaction = null;
        _outcome = null;
        _pendingFollowUp = null;
        _nextIsFollowUp = false;
      });
      _scrollToTopSoon();
      _flash.forward(from: 0);
      UiFeedback.instance.tap();
      return;
    }
    if (_isLastMain) {
      _finish(skipped: false);
      return;
    }
    setState(() {
      _index++;
      _isFollowUp = false;
      _activeFollowUp = null;
      _answer = null;
      _reaction = null;
      _outcome = null;
      _pendingFollowUp = null;
      _nextIsFollowUp = false;
    });
    _scrollToTopSoon();
    _flash.forward(from: 0);
    UiFeedback.instance.tap();
  }

  void _finish({required bool skipped}) {
    if (_completed) return;
    _completed = true;
    _skipped = skipped;
    PressConference.complete(
      widget.career,
      widget.conference,
      List<PressResponseRecord>.of(_responses),
      skipped: skipped,
    );
    setState(() => _showSummary = true);
    _scrollToTopSoon();
  }

  @override
  Widget build(BuildContext context) {
    final conference = widget.conference;
    if (conference.questions.isEmpty) {
      return const SizedBox.shrink();
    }
    final media = MediaQuery.sizeOf(context);
    final maxWidth = media.width >= 900
        ? 960.0
        : (media.width >= 560 ? media.width - 24 : media.width - 16);
    final maxHeight = media.height > 620 ? 620.0 : media.height - 12;
    final split = maxWidth >= 600 && maxWidth > maxHeight * 1.25;
    final height = split ? math.min(maxHeight, 540.0) : maxHeight;
    final short = media.height < 430;
    final narrow = media.width < 420;
    final portraitSceneHeight = narrow ? 158.0 : 176.0;
    final reduce = MotionScope.reduceMotionOf(context);
    final content = _showSummary
        ? _buildSummary(conference, short)
        : _buildQuestion(conference, short);
    final Widget card;
    if (split) {
      final sceneWidth = (maxWidth * 0.37).clamp(210.0, 320.0);
      card = SizedBox(
        width: maxWidth,
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: sceneWidth,
              child: _buildScenePanel(
                conference,
                short: short,
                narrow: false,
                sidePanel: true,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTopBar(conference, short: short),
                  Expanded(child: content),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      card = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildScenePanel(
            conference,
            short: short,
            narrow: narrow,
            sidePanel: false,
            height: portraitSceneHeight,
          ),
          Flexible(child: content),
        ],
      );
    }
    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: EdgeInsets.all(short ? 6 : 8),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: Panel(
            padding: EdgeInsets.zero,
            radius: 20,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  card,
                  if (!reduce)
                    Positioned.fill(
                      child: PressRoomFlash(animation: _flash),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScenePanel(
    PressConference conference, {
    required bool short,
    required bool narrow,
    required bool sidePanel,
    double? height,
  }) {
    final total = conference.questions.length;
    final compactBadge = short || narrow || sidePanel;
    final panel = Stack(
      fit: StackFit.expand,
      children: [
        PressRoomBackdrop(
          primary: _clubPrimary,
          secondary: _clubSecondary,
          monogram: _clubMonogram,
          compact: height != null && height < 100,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: sidePanel ? 0.30 : 0.24),
                Colors.black.withValues(alpha: 0.04),
                Colors.black.withValues(alpha: sidePanel ? 0.84 : 0.78),
              ],
              stops: const [0, 0.48, 1],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            sidePanel ? 12 : (narrow ? 10 : 13),
            short ? 7 : 10,
            sidePanel ? 12 : (short ? 6 : 9),
            short ? 6 : 8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LiveBadge(live: !_showSummary, compact: compactBadge),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      conference.title,
                      maxLines: sidePanel ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.title(
                        size: sidePanel ? 13 : (short ? 12 : (narrow ? 13 : 14.5)),
                        color: Colors.white,
                      ).copyWith(
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.72),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!sidePanel && !_showSummary) ...[
                    const SizedBox(width: 6),
                    _SkipButton(
                      compact: short,
                      onDark: true,
                      onTap: () => _finish(skipped: true),
                    ),
                  ],
                ],
              ),
              const Spacer(),
              if (sidePanel)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.44),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.mic_none_rounded, size: 13, color: Colors.white70),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            ArbStrings.pressStageTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                              color: Colors.white.withValues(alpha: 0.86),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!_showSummary) ...[
                      _ProgressSegments(
                        total: total,
                        current: _index.clamp(0, math.max(0, total - 1)),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          ArbStrings.ui_1019(
                            (_index + 1).clamp(1, total),
                            total,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: short ? 9 : 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ] else
                      Expanded(
                        child: Text(
                          ArbStrings.pressSummaryKicker,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: short ? 8.5 : 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: Colors.white.withValues(alpha: 0.78),
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    _PressurePill(
                      pressure: widget.career.mediaMemory.pressure,
                      delta: _showSummary ? null : _outcome?.mediaPressureDelta,
                      compact: short || narrow,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
    if (height == null) return panel;
    return SizedBox(height: height, child: panel);
  }

  Widget _buildTopBar(PressConference conference, {required bool short}) {
    final total = conference.questions.length;
    return Container(
      padding: EdgeInsets.fromLTRB(12, short ? 6 : 8, 10, short ? 6 : 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (!_showSummary) ...[
            _ProgressSegments(
              total: total,
              current: _index.clamp(0, math.max(0, total - 1)),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                ArbStrings.ui_1019(
                  (_index + 1).clamp(1, total),
                  total,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: short ? 9.5 : 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ),
          ] else
            Expanded(
              child: Text(
                ArbStrings.pressSummaryKicker,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: short ? 8.5 : 9.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          const SizedBox(width: 6),
          _PressurePill(
            pressure: widget.career.mediaMemory.pressure,
            delta: _showSummary ? null : _outcome?.mediaPressureDelta,
            compact: short,
          ),
          if (!_showSummary) ...[
            const SizedBox(width: 6),
            _SkipButton(
              compact: short,
              onDark: false,
              onTap: () => _finish(skipped: true),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestion(PressConference conference, bool short) {
    final question = _currentQuestion;
    if (question == null) return const SizedBox.shrink();
    final outlet = NewsOutlets.resolve(question.outletId);
    final outletName = outlet.name;
    final journalist = question.journalistName.isNotEmpty ? question.journalistName : outletName;
    final outletColor = _outletColor(outlet.kind);
    final relation = widget.career.pressMemory.outletFor(question.outletId);
    final reduce = MotionScope.reduceMotionOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, short ? 6 : 8, 12, short ? 7 : 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _JournalistStrip(
            journalist: journalist,
            outletProfile: question.outletProfile.isNotEmpty ? question.outletProfile : outletName,
            outletColor: outletColor,
            relationLabel: relation?.stanceLabel,
            relationScore: relation?.score,
            newOutletLabel: relation == null ? ArbStrings.pressOutletNew : null,
            compact: short,
          ),
          if (question.reason.isNotEmpty) ...[
            SizedBox(height: short ? 2 : 4),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 12, color: AppColors.textDim),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    question.reason,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: short ? 9 : 9.5, color: AppColors.textDim),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: short ? 4 : 7),
          Flexible(
            child: SingleChildScrollView(
              controller: _scroll,
              child: AnimatedSwitcher(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                switchInCurve: MotionTokens.enter,
                switchOutCurve: MotionTokens.exit,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.025),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(
                    '${question.id}:${_isFollowUp ? 'followup' : 'main'}:${_answer?.id ?? 'ask'}',
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _QuestionBubble(
                        question: question,
                        isFollowUp: _isFollowUp,
                        compact: short,
                      ),
                      SizedBox(height: short ? 5 : 7),
                      if (_answer == null) ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 2, bottom: 4),
                          child: Text(
                            ArbStrings.pressAnswerHint,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        for (var i = 0; i < question.answers.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: ScaleIn(
                              delay: Duration(milliseconds: 28 * math.min(i, 5)),
                              duration: MotionTokens.normal,
                              begin: 0.97,
                              child: _AnswerButton(
                                key: ValueKey('press-answer-$i'),
                                answer: question.answers[i],
                                onTap: () => _answerQuestion(question, question.answers[i]),
                              ),
                            ),
                          ),
                      ] else
                        ..._buildOutcomeContent(short),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_answer != null) ...[
            SizedBox(height: short ? 4 : 7),
            Row(
              children: [
                Expanded(
                  child: _nextIsFollowUp
                      ? Text(
                          ArbStrings.pressFollowUpBadge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: AppColors.warning,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  key: const ValueKey('press-next'),
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    minimumSize: const Size(0, 36),
                  ),
                  child: Text(
                    _nextIsFollowUp
                        ? ArbStrings.ui_436
                        : (_isLastMain ? ArbStrings.ui_437 : ArbStrings.ui_438),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildOutcomeContent(bool short) {
    final answer = _answer!;
    final outcome = _outcome;
    final lines = outcome == null
        ? const <String>[]
        : (outcome.effectLines.isEmpty ? <String>[outcome.effectSummary] : outcome.effectLines);
    final visuals = outcome == null ? const <_EffectVisual>[] : _effectVisuals(outcome);
    return [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.38)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.mic_none_rounded, size: 14, color: AppColors.accent),
                const SizedBox(width: 5),
                Text(
                  ArbStrings.pressYourAnswer,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '«${answer.text}»',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.25),
            ),
            if (answer.toneLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                ArbStrings.ui_1020(answer.toneLabel, answer.effectiveImpression),
                style: TextStyle(fontSize: 10, color: AppColors.textMuted),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.teal.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.teal.withValues(alpha: 0.40)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.forum_outlined, size: 16, color: AppColors.teal),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ArbStrings.pressReactionTitle,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.teal,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _reaction ?? '',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.teal,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (outcome != null) ...[
        const SizedBox(height: 8),
        const SectionTitle(
          ArbStrings.pressConsequencesTitle,
          icon: Icons.trending_up_rounded,
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < lines.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ScaleIn(
              delay: Duration(milliseconds: 28 * math.min(i, 5)),
              duration: MotionTokens.normal,
              begin: 0.97,
              child: _OutcomeEffectChip(
                text: lines[i],
                visual: i < visuals.length
                    ? visuals[i]
                    : _EffectVisual(icon: Icons.info_outline_rounded, color: AppColors.textMuted),
              ),
            ),
          ),
      ],
      if (_nextIsFollowUp) ...[
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.42)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.record_voice_over_outlined, size: 15, color: AppColors.warning),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  ArbStrings.pressFollowUpHint,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warning,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _buildSummary(PressConference conference, bool short) {
    final answered = _responses.length;
    final headline = _skipped
        ? (_responses.isEmpty ? ArbStrings.ui_439 : ArbStrings.ui_440)
        : ArbStrings.ui_441;
    final note = _skipped ? ArbStrings.ui_442 : ArbStrings.ui_443;
    final headlines = PressConference.probableHeadlines(
      widget.career,
      conference,
      _responses,
    );
    final promises = PressConference.activePromiseLines(widget.career);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, short ? 6 : 8, 12, short ? 7 : 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.40)),
                ),
                child: Icon(
                  _skipped ? Icons.mic_off_rounded : Icons.newspaper_rounded,
                  size: 18,
                  color: _skipped ? AppColors.warning : AppColors.accent,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      headline,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, height: 1.15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      note,
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: short ? 5 : 7),
          Flexible(
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      Text(
                        ArbStrings.ui_1021(answered),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        ArbStrings.pressSummaryPressure(widget.career.mediaMemory.pressure),
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (headlines.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const SectionTitle(
                      ArbStrings.pressHeadlinesTitle,
                      icon: Icons.newspaper_rounded,
                    ),
                    const SizedBox(height: 5),
                    for (var i = 0; i < headlines.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: ScaleIn(
                          delay: Duration(milliseconds: 45 * i),
                          duration: MotionTokens.slow,
                          begin: 0.94,
                          child: _NewspaperCard(
                            headline: headlines[i],
                            index: i,
                            accent: _clubPrimary,
                          ),
                        ),
                      ),
                  ],
                  if (_responses.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    for (final response in _responses.take(4))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: _ResponseQuoteCard(response: response),
                      ),
                  ],
                  if (promises.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const SectionTitle(
                      ArbStrings.pressPromisesTitle,
                      icon: Icons.handshake_outlined,
                    ),
                    const SizedBox(height: 4),
                    for (final promise in promises)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '• $promise',
                          style: const TextStyle(fontSize: 10.5, height: 1.25),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: short ? 5 : 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const ValueKey('press-close'),
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                minimumSize: Size(0, short ? 32 : 38),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              ),
              child: const Text(ArbStrings.close),
            ),
          ),
        ],
      ),
    );
  }

  List<_EffectVisual> _effectVisuals(PressOutcome outcome) {
    final visuals = <_EffectVisual>[];
    if (outcome.teamMoraleDelta.abs() >= 0.05) {
      final positive = outcome.teamMoraleDelta > 0;
      visuals.add(_EffectVisual(
        icon: positive ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        color: positive ? AppColors.accent : AppColors.danger,
      ));
    }
    if (outcome.targetPlayerId != null && outcome.targetMoraleDelta.abs() >= 0.05) {
      final positive = outcome.targetMoraleDelta > 0;
      visuals.add(_EffectVisual(
        icon: positive ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        color: positive ? AppColors.teal : AppColors.warning,
      ));
    }
    if (outcome.mediaPressureDelta != 0) {
      visuals.add(_EffectVisual(
        icon: outcome.mediaPressureDelta > 0
            ? Icons.trending_up_rounded
            : Icons.trending_down_rounded,
        color: outcome.mediaPressureDelta > 0 ? AppColors.warning : AppColors.teal,
      ));
    }
    if (outcome.cancelsPromise) {
      visuals.add(_EffectVisual(icon: Icons.link_off, color: AppColors.warning));
    } else if (outcome.promiseKey != null && outcome.promiseKey!.isNotEmpty) {
      visuals.add(_EffectVisual(icon: Icons.handshake_outlined, color: AppColors.gold));
    }
    return visuals;
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.live, required this.compact});

  final bool live;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = live ? const Color(0xFFFF6B6B) : const Color(0xFF5FE0D0);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.78)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.28),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 4),
          Text(
            live ? ArbStrings.pressLiveBadge : ArbStrings.pressSummaryBadge,
            style: TextStyle(
              fontSize: compact ? 7.5 : 8.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
              height: 1.0,
              color: const Color(0xFFFFF5F5),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.compact,
    required this.onTap,
    this.onDark = false,
  });

  final bool compact;
  final VoidCallback onTap;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: const ValueKey('press-skip'),
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: onDark ? Colors.white : AppColors.text,
        backgroundColor: onDark
            ? Colors.black.withValues(alpha: 0.44)
            : AppColors.surface.withValues(alpha: 0.72),
        side: BorderSide(
          color: onDark
              ? Colors.white.withValues(alpha: 0.38)
              : AppColors.border.withValues(alpha: 0.85),
        ),
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: 4),
        minimumSize: Size(0, compact ? 26 : 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        ArbStrings.ui_434,
        style: TextStyle(fontSize: compact ? 10 : 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ProgressSegments extends StatelessWidget {
  const _ProgressSegments({required this.total, required this.current});

  final int total;
  final int current;

  @override
  Widget build(BuildContext context) {
    if (total <= 0) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          Container(
            width: i == current ? 18 : 12,
            height: 4,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              color: i <= current ? AppColors.accent : AppColors.border,
              borderRadius: BorderRadius.circular(2),
              boxShadow: i == current ? AppShadows.glow(AppColors.accent, 0.30) : null,
            ),
          ),
      ],
    );
  }
}

class _PressurePill extends StatelessWidget {
  const _PressurePill({
    required this.pressure,
    required this.compact,
    this.delta,
  });

  final int pressure;
  final int? delta;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final deltaValue = delta ?? 0;
    final deltaColor = deltaValue > 0 ? AppColors.danger : AppColors.teal;
    final tint = pressure >= 60 ? AppColors.danger : AppColors.textMuted;
    return Tooltip(
      message: ArbStrings.mediaPressureTitle,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.9)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.campaign_outlined, size: compact ? 11 : 12, color: tint),
            const SizedBox(width: 3),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: pressure.toDouble()),
              duration: MotionScope.reduceMotionOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: MotionTokens.enter,
              builder: (context, value, _) => Text(
                '${value.round()}%',
                style: TextStyle(
                  fontSize: compact ? 8.5 : 9.5,
                  fontWeight: FontWeight.w900,
                  color: tint,
                  height: 1.0,
                ),
              ),
            ),
            if (deltaValue != 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: deltaColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  deltaValue > 0 ? '+$deltaValue' : '$deltaValue',
                  style: TextStyle(
                    fontSize: compact ? 7.5 : 8.5,
                    fontWeight: FontWeight.w900,
                    color: deltaColor,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _JournalistStrip extends StatelessWidget {
  const _JournalistStrip({
    required this.journalist,
    required this.outletProfile,
    required this.outletColor,
    required this.compact,
    this.relationLabel,
    this.relationScore,
    this.newOutletLabel,
  });

  final String journalist;
  final String outletProfile;
  final Color outletColor;
  final String? relationLabel;
  final int? relationScore;
  final String? newOutletLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final relationText = relationLabel == null
        ? (newOutletLabel ?? '')
        : (relationScore == null ? relationLabel! : '$relationLabel · $relationScore');
    final relationColor = relationLabel == null
        ? AppColors.textMuted
        : (relationScore != null && relationScore! < 40
            ? AppColors.warning
            : (relationScore != null && relationScore! > 60 ? AppColors.teal : AppColors.textMuted));
    return Row(
      children: [
        _JournalistAvatar(name: journalist, color: outletColor, size: compact ? 30 : 36),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                journalist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                outletProfile,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 9.5 : 10, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        if (relationText.isNotEmpty) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: relationColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: relationColor.withValues(alpha: 0.38)),
            ),
            child: Text(
              relationText,
              style: TextStyle(
                fontSize: compact ? 8 : 8.5,
                fontWeight: FontWeight.w800,
                color: relationColor,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _JournalistAvatar extends StatelessWidget {
  const _JournalistAvatar({required this.name, required this.color, required this.size});

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.34),
            Color.lerp(AppColors.surfaceHigh, color, 0.16)!,
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.62), width: 1.4),
        boxShadow: AppShadows.glow(color, 0.16),
      ),
      child: Text(
        _initials(name),
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w900,
          color: AppColors.text,
          height: 1.0,
        ),
      ),
    );
  }
}

class _IntensityMeter extends StatelessWidget {
  const _IntensityMeter({required this.intensity});

  final int intensity;

  @override
  Widget build(BuildContext context) {
    final level = intensity.clamp(1, 3);
    final color = level >= 3
        ? AppColors.danger
        : (level == 2 ? AppColors.warning : AppColors.teal);
    return Tooltip(
      message: '${ArbStrings.pressIntensityLabel}: $level/3',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 4,
              height: 5.0 + i * 3.0,
              margin: const EdgeInsets.only(left: 2),
              decoration: BoxDecoration(
                color: i < level ? color : AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble({
    required this.question,
    required this.isFollowUp,
    required this.compact,
  });

  final PressQuestion question;
  final bool isFollowUp;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tint = isFollowUp ? AppColors.warning : AppColors.accent;
    final label = isFollowUp
        ? ArbStrings.ui_435
        : (question.topicLabel.isNotEmpty ? question.topicLabel : ArbStrings.pressStageTitle);
    return Container(
      padding: EdgeInsets.fromLTRB(11, compact ? 7 : 9, 11, compact ? 7 : 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(AppColors.surfaceHigh, tint, 0.10)!,
            AppColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tint.withValues(alpha: 0.42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: tint.withValues(alpha: 0.34)),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                      color: tint,
                    ),
                  ),
                ),
              ),
              if (isFollowUp) ...[
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    ArbStrings.pressFollowUpBadge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      color: AppColors.warning,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(width: 4),
              _IntensityMeter(intensity: question.intensity),
            ],
          ),
          SizedBox(height: compact ? 4 : 6),
          Text(
            '«${question.text}»',
            style: TextStyle(
              fontSize: compact ? 12.5 : 13.5,
              fontWeight: FontWeight.w800,
              height: 1.28,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    super.key,
    required this.answer,
    required this.onTap,
  });

  final PressAnswer answer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final visual = _toneVisual(answer.tone);
    final chips = _previewChips(answer);
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: visual.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: visual.color.withValues(alpha: 0.42)),
                ),
                child: Icon(visual.icon, size: 16, color: visual.color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      answer.text,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.22,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ArbStrings.ui_1020(answer.toneLabel, answer.effectiveImpression),
                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
                    ),
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 4,
                        runSpacing: 3,
                        children: [for (final chip in chips) _PreviewChipView(chip: chip)],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToneVisual {
  _ToneVisual(this.icon, this.color);

  final IconData icon;
  final Color color;
}

_ToneVisual _toneVisual(String tone) {
  switch (tone) {
    case PressTones.confident:
      return _ToneVisual(Icons.trending_up_rounded, AppColors.accent);
    case PressTones.humble:
      return _ToneVisual(Icons.sentiment_satisfied_alt_outlined, AppColors.teal);
    case PressTones.aggressive:
      return _ToneVisual(Icons.local_fire_department_rounded, AppColors.danger);
    case PressTones.cautious:
      return _ToneVisual(Icons.shield_outlined, AppColors.info);
    case PressTones.praisePlayer:
      return _ToneVisual(Icons.thumb_up_alt_rounded, AppColors.teal);
    case PressTones.blamePlayers:
      return _ToneVisual(Icons.person_off_outlined, AppColors.warning);
    case PressTones.blameRefs:
      return _ToneVisual(Icons.gavel_rounded, AppColors.warning);
    case PressTones.conflict:
      return _ToneVisual(Icons.flash_on_rounded, AppColors.danger);
    case PressTones.evasive:
      return _ToneVisual(Icons.visibility_off_outlined, AppColors.warning);
    case PressTones.accountable:
      return _ToneVisual(Icons.handshake_outlined, AppColors.teal);
    default:
      return _ToneVisual(Icons.chat_bubble_outline_rounded, AppColors.info);
  }
}

class _PreviewChipData {
  _PreviewChipData(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

class _PreviewChipView extends StatelessWidget {
  const _PreviewChipView({required this.chip});

  final _PreviewChipData chip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
      decoration: BoxDecoration(
        color: chip.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: chip.color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(chip.icon, size: 10, color: chip.color),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              chip.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.6,
                fontWeight: FontWeight.w800,
                color: chip.color,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

List<_PreviewChipData> _previewChips(PressAnswer answer) {
  final chips = <_PreviewChipData>[];
  if (answer.cancelsPromise) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewCancelPromise,
      Icons.link_off,
      AppColors.warning,
    ));
  } else if (answer.promise != null && answer.promise!.isNotEmpty) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewPromise(PressPromises.label(answer.promise)),
      Icons.handshake_outlined,
      AppColors.gold,
    ));
  }
  if (answer.teamMoraleDelta > 0) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewMoraleUp,
      Icons.trending_up_rounded,
      AppColors.accent,
    ));
  } else if (answer.teamMoraleDelta < 0) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewMoraleDown,
      Icons.trending_down_rounded,
      AppColors.danger,
    ));
  }
  if (answer.targetMoraleDelta > 0) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewPlayerMoraleUp,
      Icons.trending_up_rounded,
      AppColors.teal,
    ));
  } else if (answer.targetMoraleDelta < 0) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewPlayerMoraleDown,
      Icons.trending_down_rounded,
      AppColors.warning,
    ));
  }
  final pressure = PressTones.pressureDelta(answer.tone) + answer.mediaPressureDelta;
  if (pressure > 0) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewPressureUp,
      Icons.trending_up_rounded,
      AppColors.warning,
    ));
  } else if (pressure < 0) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewPressureDown,
      Icons.trending_down_rounded,
      AppColors.teal,
    ));
  }
  if (answer.provokesFollowUp) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewFollowUp,
      Icons.record_voice_over_outlined,
      AppColors.info,
    ));
  }
  if (chips.isEmpty) {
    chips.add(_PreviewChipData(
      ArbStrings.pressPreviewNeutral,
      Icons.remove_circle_outline_rounded,
      AppColors.textMuted,
    ));
  }
  return chips;
}

class _EffectVisual {
  _EffectVisual({required this.icon, required this.color});

  final IconData icon;
  final Color color;
}

class _OutcomeEffectChip extends StatelessWidget {
  const _OutcomeEffectChip({required this.text, required this.visual});

  final String text;
  final _EffectVisual visual;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: visual.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: visual.color.withValues(alpha: 0.34)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(visual.icon, size: 14, color: visual.color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
                color: visual.color,
                height: 1.22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewspaperCard extends StatelessWidget {
  const _NewspaperCard({
    required this.headline,
    required this.index,
    required this.accent,
  });

  final String headline;
  final int index;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final paper = Color.lerp(AppColors.surfaceHigh, AppColors.surface, AppColors.isLight ? 0.35 : 0.15)!;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 9),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: AppColors.isLight ? 0.10 : 0.26),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 13,
                decoration: BoxDecoration(
                  color: index == 0 ? accent : AppColors.textMuted,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                ArbStrings.pressFrontPage,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: AppColors.textMuted,
                ),
              ),
              const Spacer(),
              Icon(Icons.newspaper_rounded, size: 13, color: AppColors.textDim),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            headline,
            style: AppTypography.title(size: 13, color: AppColors.text),
          ),
        ],
      ),
    );
  }
}

class _ResponseQuoteCard extends StatelessWidget {
  const _ResponseQuoteCard({required this.response});

  final PressResponseRecord response;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  response.topicLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              if (response.followUp)
                Text(
                  ArbStrings.ui_435,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.warning,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '«${response.answerText}»',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.3, fontWeight: FontWeight.w600, height: 1.25),
          ),
        ],
      ),
    );
  }
}

Color _outletColor(NewsOutletKind kind) {
  switch (kind) {
    case NewsOutletKind.broadsheet:
      return AppColors.info;
    case NewsOutletKind.mass:
      return AppColors.warning;
    case NewsOutletKind.tabloid:
      return AppColors.danger;
    case NewsOutletKind.analytical:
      return AppColors.teal;
    case NewsOutletKind.insider:
      return AppColors.gold;
    case NewsOutletKind.fan:
      return AppColors.accent;
    case NewsOutletKind.regional:
      return AppColors.textMuted;
    case NewsOutletKind.live:
      return AppColors.info;
    case NewsOutletKind.arbiter:
      return AppColors.warning;
    case NewsOutletKind.international:
      return AppColors.teal;
  }
}

String _initials(String name) {
  final parts = name
      .replaceAll('«', ' ')
      .replaceAll('»', ' ')
      .replaceAll('"', ' ')
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  final first = parts.first.substring(0, 1);
  final second = parts.length > 1 ? parts[1].substring(0, 1) : '';
  return '$first$second'.toUpperCase();
}

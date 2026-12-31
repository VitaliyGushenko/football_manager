import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../services/audio/ui_feedback.dart';
import '../common/widgets.dart';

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
    _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  }

  @override
  void dispose() {
    _flash.dispose();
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

  bool get _isLastMain =>
      _index >= widget.conference.questions.length - 1;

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
    final pending = !_isFollowUp && answer.provokesFollowUp && followUp != null
        ? followUp
        : null;
    setState(() {
      _answer = answer;
      _reaction = outcome.reaction;
      _outcome = outcome;
      _pendingFollowUp = pending;
      _nextIsFollowUp = pending != null;
    });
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
  }

  @override
  Widget build(BuildContext context) {
    final conference = widget.conference;
    if (conference.questions.isEmpty) {
      return const SizedBox.shrink();
    }
    final media = MediaQuery.sizeOf(context);
    final maxWidth = media.width > 664 ? 640.0 : media.width - 24;
    final maxHeight = media.height > 460 ? media.height - 36 : media.height - 20;
    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                _showSummary ? _buildSummary(conference) : _buildQuestion(conference),
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _flash,
                      builder: (context, _) {
                        if (_flash.value <= 0 || _flash.value >= 1) return const SizedBox.shrink();
                        if (MotionScope.reduceMotionOf(context)) return const SizedBox.shrink();
                        return ColoredBox(
                          color: Colors.white.withValues(alpha: 0.30 * (1 - _flash.value)),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestion(PressConference conference) {
    final question = _currentQuestion;
    if (question == null) return const SizedBox.shrink();
    final outletName = NewsOutlets.resolve(question.outletId).name;
    final journalist = question.journalistName.isNotEmpty
        ? question.journalistName
        : outletName;
    final total = conference.questions.length;
    final isLast = _isLastMain;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.mic_none_rounded, size: 19, color: AppColors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    conference.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, height: 1.15),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '$journalist · ${question.outletProfile.isNotEmpty ? question.outletProfile : outletName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            TextButton(
              key: const ValueKey('press-skip'),
              onPressed: () => _finish(skipped: true),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textMuted,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                ArbStrings.ui_434,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.accent.withValues(alpha: 0.32)),
              ),
              child: Text(
                _isFollowUp ? ArbStrings.ui_435 : ArbStrings.ui_1019((_index + 1), (total)),
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
            ),
            if (question.topicLabel.isNotEmpty) ...[
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  question.topicLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
        if (question.reason.isNotEmpty) ...[
          const SizedBox(height: 3),
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 12, color: AppColors.textDim),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  question.reason,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '«${question.text}»',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.28),
                ),
                const SizedBox(height: 9),
                if (_answer == null)
                  for (var i = 0; i < question.answers.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _AnswerButton(
                        key: ValueKey('press-answer-$i'),
                        text: question.answers[i].text,
                        toneLine: ArbStrings.ui_1020(
                          question.answers[i].toneLabel,
                          question.answers[i].effectiveImpression,
                        ),
                        riskHint: question.answers[i].riskHint,
                        onTap: () => _answerQuestion(question, question.answers[i]),
                      ),
                    )
                else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '«${_answer!.text}»',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.25),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.teal.withValues(alpha: 0.4)),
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
                                _reaction ?? '',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.teal,
                                  height: 1.3,
                                ),
                              ),
                              if (_answer!.toneLabel.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  ArbStrings.ui_1020((_answer!.toneLabel), (_answer!.effectiveImpression)),
                                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_outcome != null) ...[
                    const SizedBox(height: 7),
                    const SectionTitle(
                      ArbStrings.pressConsequencesTitle,
                      icon: Icons.trending_up_rounded,
                    ),
                    const SizedBox(height: 3),
                    for (final line in _outcome!.effectLines.isEmpty
                        ? [_outcome!.effectSummary]
                        : _outcome!.effectLines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '• $line',
                          style: const TextStyle(fontSize: 10.5, height: 1.25),
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
        if (_answer != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const ValueKey('press-next'),
              onPressed: _next,
              child: Text(_nextIsFollowUp ? ArbStrings.ui_436 : (isLast ? ArbStrings.ui_437 : ArbStrings.ui_438)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummary(PressConference conference) {
    final answered = _responses.length;
    final headline = _skipped
        ? (_responses.isEmpty
            ? ArbStrings.ui_439
            : ArbStrings.ui_440)
        : ArbStrings.ui_441;
    final note = _skipped
        ? ArbStrings.ui_442
        : ArbStrings.ui_443;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.forum_rounded, size: 19, color: AppColors.accent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                headline,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, height: 1.2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  note,
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.35),
                ),
                const SizedBox(height: 8),
                Text(
                  ArbStrings.ui_1021((answered)),
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                ),
                if (_responses.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final response in _responses.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              response.topicLabel,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '«${response.answerText}»',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.25),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                if (PressConference.probableHeadlines(
                  widget.career,
                  conference,
                  _responses,
                ).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const SectionTitle(
                    ArbStrings.pressHeadlinesTitle,
                    icon: Icons.newspaper_rounded,
                  ),
                  const SizedBox(height: 3),
                  for (final headline in PressConference.probableHeadlines(
                    widget.career,
                    conference,
                    _responses,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '• $headline',
                        style: const TextStyle(fontSize: 10.5, height: 1.25),
                      ),
                    ),
                ],
                if (PressConference.activePromiseLines(widget.career).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const SectionTitle(
                    ArbStrings.pressPromisesTitle,
                    icon: Icons.handshake_outlined,
                  ),
                  const SizedBox(height: 3),
                  for (final promise in PressConference.activePromiseLines(widget.career))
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
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const ValueKey('press-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(ArbStrings.close),
          ),
        ),
      ],
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    super.key,
    required this.text,
    required this.onTap,
    this.toneLine = '',
    this.riskHint = '',
  });

  final String text;
  final VoidCallback onTap;
  final String toneLine;
  final String riskHint;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2),
                    ),
                    if (toneLine.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        toneLine,
                        style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
                      ),
                    ],
                    if (riskHint.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        riskHint,
                        style: TextStyle(fontSize: 9.5, color: AppColors.warning, height: 1.2),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

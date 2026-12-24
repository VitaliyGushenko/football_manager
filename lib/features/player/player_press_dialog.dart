import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

import '../../l10n/arb_consts.dart';

/// Диалог личной пресс-конференции персонажа. Итог показывает только личные
/// последствия и вероятный заголовок, без блока про совет директоров.
Future<bool?> showPlayerPressConferenceDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required PlayerPressConference conference,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PlayerPressDialog(
      data: data,
      career: career,
      conference: conference,
    ),
  );
}

class _PlayerPressDialog extends StatefulWidget {
  const _PlayerPressDialog({
    required this.data,
    required this.career,
    required this.conference,
  });

  final GameData data;
  final CareerState career;
  final PlayerPressConference conference;

  @override
  State<_PlayerPressDialog> createState() => _PlayerPressDialogState();
}

class _PlayerPressDialogState extends State<_PlayerPressDialog> {
  int _mainIndex = 0;
  late PlayerPressQuestion? _question;
  PlayerPressQuestion? _pendingFollowUp;
  PlayerPressAnswerOption? _selectedAnswer;
  PlayerPressOutcome? _lastOutcome;
  final List<PlayerPressResponseRecord> _responses = <PlayerPressResponseRecord>[];
  final List<PlayerPressOutcome> _outcomes = <PlayerPressOutcome>[];
  bool _skipped = false;
  bool _showSummary = false;
  bool _completing = false;

  @override
  void initState() {
    super.initState();
    final questions = widget.conference.questions;
    _question = questions.isEmpty ? null : questions.first;
    if (questions.isEmpty) {
      _showSummary = true;
      _complete(skipped: true, updateState: false);
    }
  }

  int get _totalQuestions => widget.conference.questions.length;

  String _outletLabel(String outletId) {
    final outlet = NewsOutlets.resolve(outletId);
    return outlet.authors.isNotEmpty
        ? '${outlet.name} · ${outlet.authors.first}'
        : outlet.name;
  }

  void _selectAnswer(PlayerPressAnswerOption answer) {
    final question = _question;
    if (question == null || _selectedAnswer != null) return;
    final outcome = PlayerPressEngine.applyAnswer(
      widget.data,
      widget.career,
      question,
      answer,
    );
    setState(() {
      _selectedAnswer = answer;
      _lastOutcome = outcome;
      _pendingFollowUp = question.followUpFor(answer);
      _outcomes.add(outcome);
      _responses.add(
        PlayerPressResponseRecord(
          questionId: question.id,
          topic: question.topic,
          answerId: answer.id,
          tone: answer.tone,
          text: answer.text,
        ),
      );
    });
  }

  void _next() {
    if (_selectedAnswer == null) return;
    final followUp = _pendingFollowUp;
    if (followUp != null) {
      setState(() {
        _question = followUp;
        _selectedAnswer = null;
        _lastOutcome = null;
        _pendingFollowUp = null;
      });
      return;
    }
    _advanceMain();
  }

  void _advanceMain() {
    final nextIndex = _mainIndex + 1;
    if (nextIndex >= widget.conference.questions.length) {
      _complete(skipped: false);
      return;
    }
    setState(() {
      _mainIndex = nextIndex;
      _question = widget.conference.questions[nextIndex];
      _selectedAnswer = null;
      _lastOutcome = null;
      _pendingFollowUp = null;
    });
  }

  void _skip() {
    if (_completing) return;
    _skipped = true;
    _complete(skipped: true);
  }

  String _summaryHeadline() {
    if (_skipped && _outcomes.isEmpty) return '';
    for (final outcome in _outcomes.reversed) {
      if (outcome.probableHeadline.isNotEmpty) return outcome.probableHeadline;
    }
    return '';
  }

  void _complete({required bool skipped, bool updateState = true}) {
    if (_completing) return;
    _completing = true;
    final headline = skipped ? '' : _summaryHeadline();
    PlayerPressEngine.complete(
      widget.data,
      widget.career,
      widget.conference,
      responses: List<PlayerPressResponseRecord>.of(_responses),
      headline: headline,
      skipped: skipped,
    );
    if (!updateState) return;
    setState(() {
      _skipped = skipped || _skipped;
      _showSummary = true;
    });
  }

  int _sumTrust() => _outcomes.fold<int>(0, (s, o) => s + o.coachTrustDelta);
  int _sumFans() => _outcomes.fold<int>(0, (s, o) => s + o.fanAffinityDelta);
  int _sumMedia() => _outcomes.fold<int>(0, (s, o) => s + o.mediaReputationDelta);
  double _sumMorale() => _outcomes.fold<double>(0, (s, o) => s + o.moraleDelta);

  String _signed(int value) => value > 0 ? '+$value' : '$value';

  @override
  Widget build(BuildContext context) {
    final question = _question;
    final selected = _selectedAnswer;
    final hasNext =
        _pendingFollowUp != null ||
        _mainIndex + 1 < widget.conference.questions.length;
    return PopScope(
      canPop: _showSummary,
      child: Dialog(
      key: const ValueKey('player-press-dialog'),
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _showSummary
              ? _buildSummary()
              : question == null
                  ? const Center(child: Text(ArbStrings.playerPressNoQuestions))
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ArbStrings.playerPressTitle,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                                ),
                              ),
                              Text(
                                ArbStrings.playerPressQuestionCount(
                                  (_mainIndex + 1).clamp(1, _totalQuestions),
                                  _totalQuestions,
                                ),
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _outletLabel(question.outletId),
                            style: TextStyle(fontSize: 11, color: AppColors.accent, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            key: const ValueKey('player-press-question'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              question.prompt
                                  .replaceAll('{quote}', selected?.text ?? ''),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.3),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (selected == null)
                            for (final answer in question.answers)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: OutlinedButton(
                                  key: ValueKey('player-press-answer-${answer.id}'),
                                  onPressed: () => _selectAnswer(answer),
                                  style: OutlinedButton.styleFrom(
                                    alignment: Alignment.centerLeft,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    foregroundColor: AppColors.text,
                                    side: BorderSide(color: AppColors.border),
                                  ),
                                  child: Text(
                                    answer.text,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                          if (selected != null && _lastOutcome != null) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '«${selected.text}»',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    _lastOutcome!.reaction,
                                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            FilledButton(
                              key: const ValueKey('player-press-next'),
                              onPressed: _next,
                              child: Text(
                                hasNext
                                    ? ArbStrings.onboardingNext
                                    : ArbStrings.playerPressFinish,
                              ),
                            ),
                          ],
                          if (selected == null) ...[
                            const SizedBox(height: 2),
                            TextButton(
                              key: const ValueKey('player-press-skip'),
                              onPressed: _skip,
                              child: const Text(ArbStrings.playerPressSkip),
                            ),
                          ],
                        ],
                      ),
                    ),
        ),
      ),
      ),
    );
  }

  Widget _buildSummary() {
    final headline = _summaryHeadline();
    return SingleChildScrollView(
      key: const ValueKey('player-press-outcome'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ArbStrings.playerPressOutcomeTitle,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          if (_skipped && _outcomes.isEmpty)
            Text(
              ArbStrings.playerPressSkipped,
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            )
          else ...[
            if (headline.isNotEmpty) ...[
              Text(
                ArbStrings.playerPressHeadline,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 2),
              Text(
                headline,
                key: const ValueKey('player-press-headline'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
            ],
            _deltaRow(
              ArbStrings.playerPressTrustDelta(_signed(_sumTrust())),
              _sumTrust(),
            ),
            _deltaRow(
              ArbStrings.playerPressFansDelta(_signed(_sumFans())),
              _sumFans(),
            ),
            _deltaRow(
              ArbStrings.playerPressMediaDelta(_signed(_sumMedia())),
              _sumMedia(),
            ),
            _deltaRow(
              ArbStrings.playerPressMoraleDelta(
                _sumMorale() >= 0 ? '+${_sumMorale().toStringAsFixed(1)}' : _sumMorale().toStringAsFixed(1),
              ),
              _sumMorale() >= 0 ? 1 : -1,
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('player-press-finish'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(ArbStrings.playerPressFinish),
          ),
        ],
      ),
    );
  }

  Widget _deltaRow(String text, num value) {
    final color = value > 0
        ? AppColors.accent
        : (value < 0 ? AppColors.danger : AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

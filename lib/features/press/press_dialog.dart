import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

Future<void> showPressConferenceDialog(
  BuildContext context, {
  required CareerState career,
  required PressConference conference,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PressDialog(career: career, conference: conference),
  );
}

class _PressDialog extends StatefulWidget {
  const _PressDialog({required this.career, required this.conference});

  final CareerState career;
  final PressConference conference;

  @override
  State<_PressDialog> createState() => _PressDialogState();
}

class _PressDialogState extends State<_PressDialog> {
  int _index = 0;
  bool _isFollowUp = false;
  bool _nextIsFollowUp = false;
  bool _completed = false;
  bool _showSummary = false;
  bool _skipped = false;
  PressQuestion? _activeFollowUp;
  PressAnswer? _answer;
  String? _reaction;
  final List<PressResponseRecord> _responses = [];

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
    final reaction = PressConference.apply(widget.career, question, answer);
    _responses.add(PressResponseRecord.fromAnswer(
      question,
      answer,
      followUp: _isFollowUp,
    ));
    final followUp = question.followUp;
    setState(() {
      _answer = answer;
      _reaction = reaction;
      _nextIsFollowUp =
          !_isFollowUp && answer.provokesFollowUp && followUp != null;
    });
  }

  void _next() {
    if (_nextIsFollowUp) {
      final followUp = _currentQuestion?.followUp;
      setState(() {
        _activeFollowUp = followUp;
        _isFollowUp = true;
        _nextIsFollowUp = false;
        _answer = null;
        _reaction = null;
      });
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
        _nextIsFollowUp = false;
      });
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
      _nextIsFollowUp = false;
    });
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
            child: _showSummary ? _buildSummary(conference) : _buildQuestion(conference),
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
            const Icon(Icons.mic_none_rounded, size: 19, color: AppColors.accent),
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
                    '$journalist · $outletName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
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
                'Пропустить',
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
                _isFollowUp ? 'Уточняющий вопрос' : 'Вопрос ${_index + 1} из $total',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
            ),
            if (question.topicLabel.isNotEmpty) ...[
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  question.topicLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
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
                        const Icon(Icons.forum_outlined, size: 16, color: AppColors.teal),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _reaction ?? '',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.teal,
                                  height: 1.3,
                                ),
                              ),
                              if (_answer!.toneLabel.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Тон: ${_answer!.toneLabel} · ${_answer!.effectiveImpression}',
                                  style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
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
              child: Text(_nextIsFollowUp ? 'Уточнить' : (isLast ? 'Готово' : 'Далее')),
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
            ? 'Пресс-конференция пропущена'
            : 'Вы досрочно завершили общение с прессой')
        : 'Пресс-конференция завершена';
    final note = _skipped
        ? 'Пресса обязательно отметит, что тренер не стал отвечать на все вопросы.'
        : 'Пресса отреагирует на это завтра: в ленте появятся заметки и разные взгляды на ваши слова.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(Icons.forum_rounded, size: 19, color: AppColors.accent),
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
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.35),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ответов дано: $answered',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w700),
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
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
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
            child: const Text('Закрыть'),
          ),
        ),
      ],
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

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
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

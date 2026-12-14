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
    barrierDismissible: true,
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
  String? _reaction;

  void _answer(PressQuestion question, PressAnswer answer) {
    final reaction = PressConference.apply(widget.career, question, answer);
    setState(() => _reaction = reaction);
  }

  void _next() {
    if (_index >= widget.conference.questions.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _reaction = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final conference = widget.conference;
    if (conference.questions.isEmpty) {
      return const SizedBox.shrink();
    }
    final question = conference.questions[_index];
    final isLast = _index >= conference.questions.length - 1;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 420),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.mic_none_rounded, size: 18, color: AppColors.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      conference.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, height: 1.15),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textMuted,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Пропустить', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Вопрос ${_index + 1} из ${conference.questions.length}',
                style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 4),
              Text(
                question.text,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.25),
              ),
              const SizedBox(height: 8),
              if (_reaction == null)
                for (final answer in question.answers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _AnswerButton(
                      text: answer.text,
                      onTap: () => _answer(question, answer),
                    ),
                  )
              else ...[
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
                        child: Text(
                          _reaction!,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.teal, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(isLast ? 'Готово' : 'Далее'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({required this.text, required this.onTap});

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

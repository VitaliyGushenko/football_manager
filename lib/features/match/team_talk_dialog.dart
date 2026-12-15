import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

Future<String?> showTeamTalkDialog(BuildContext context, {required TeamTalk talk}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _TeamTalkDialog(talk: talk),
  );
}

class _TeamTalkDialog extends StatelessWidget {
  const _TeamTalkDialog({required this.talk});

  final TeamTalk talk;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 430),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          color: AppColors.surface,
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                    ),
                    child: const Icon(Icons.campaign_outlined, size: 20, color: AppColors.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          talk.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
                        ),
                        Text(
                          talk.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const SectionTitle('Что скажете команде?', icon: Icons.record_voice_over_outlined),
              const SizedBox(height: 5),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: talk.options.length,
                  itemBuilder: (context, index) {
                    final option = talk.options[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Material(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(11),
                        child: InkWell(
                          key: ValueKey('team-talk-${option.id}'),
                          borderRadius: BorderRadius.circular(11),
                          onTap: () => Navigator.of(context).pop(option.id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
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
                                        option.label,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        option.description,
                                        style: const TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Выбор повлияет на мораль и форму игроков команды.',
                style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

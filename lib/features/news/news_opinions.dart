import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';

String newsVerdictLabel(String verdict) {
  switch (verdict) {
    case 'strengthen':
      return ArbStrings.newsVerdictStrengthen;
    case 'doubt':
      return ArbStrings.newsVerdictDoubt;
    case 'need':
      return ArbStrings.newsVerdictNeed;
    default:
      return ArbStrings.newsVerdictUnclear;
  }
}

Color newsVerdictColor(String verdict) {
  switch (verdict) {
    case 'strengthen':
      return AppColors.teal;
    case 'doubt':
      return AppColors.danger;
    case 'need':
      return AppColors.accent;
    default:
      return AppColors.warning;
  }
}

/// Карточка живого экспертного мнения внутри трансферной новости.
class NewsOpinionCard extends StatelessWidget {
  const NewsOpinionCard({super.key, required this.opinion});

  final NewsOpinion opinion;

  @override
  Widget build(BuildContext context) {
    final color = newsVerdictColor(opinion.verdict);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      opinion.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.text,
                      ),
                    ),
                    if (opinion.role.isNotEmpty)
                      Text(
                        opinion.role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Text(
                  newsVerdictLabel(opinion.verdict),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (opinion.quote.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '«${opinion.quote}»',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: AppColors.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

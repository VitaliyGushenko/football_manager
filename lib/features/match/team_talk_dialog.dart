import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/choice_reaction_dialog.dart';

import '../../l10n/arb_consts.dart';

IconData _toneIcon(String tone) {
  switch (tone) {
    case TeamTalkTones.confident:
      return Icons.trending_up_rounded;
    case TeamTalkTones.demanding:
      return Icons.local_fire_department_rounded;
    case TeamTalkTones.defiant:
      return Icons.bolt_rounded;
    case TeamTalkTones.proud:
      return Icons.military_tech_rounded;
    case TeamTalkTones.supportive:
      return Icons.favorite_rounded;
    case TeamTalkTones.focused:
      return Icons.center_focus_strong_rounded;
    case TeamTalkTones.tactical:
      return Icons.schema_rounded;
    case TeamTalkTones.critical:
      return Icons.warning_amber_rounded;
    case TeamTalkTones.none:
      return Icons.block_rounded;
    default:
      return Icons.self_improvement_rounded;
  }
}

Color _toneColor(String tone) {
  switch (tone) {
    case TeamTalkTones.confident:
    case TeamTalkTones.focused:
      return AppColors.accent;
    case TeamTalkTones.demanding:
      return AppColors.warning;
    case TeamTalkTones.tactical:
      return AppColors.info;
    case TeamTalkTones.defiant:
    case TeamTalkTones.critical:
      return AppColors.danger;
    case TeamTalkTones.proud:
      return AppColors.gold;
    case TeamTalkTones.supportive:
      return AppColors.teal;
    case TeamTalkTones.none:
      return AppColors.textMuted;
    default:
      return AppColors.teal;
  }
}

double _toneCharge(String tone) {
  switch (tone) {
    case TeamTalkTones.confident:
      return 0.85;
    case TeamTalkTones.demanding:
      return 0.90;
    case TeamTalkTones.defiant:
      return 0.88;
    case TeamTalkTones.proud:
      return 0.80;
    case TeamTalkTones.supportive:
      return 0.75;
    case TeamTalkTones.focused:
      return 0.78;
    case TeamTalkTones.tactical:
      return 0.68;
    case TeamTalkTones.calm:
      return 0.62;
    case TeamTalkTones.critical:
      return 0.45;
    case TeamTalkTones.none:
      return 0.50;
    default:
      return 0.65;
  }
}

/// Диалог командной установки: выбор варианта → экран реакции команды.
/// Использует общий диалог «ситуация → выбор → реакция».
Future<String?> showTeamTalkDialog(
  BuildContext context, {
  required TeamTalk talk,
  TeamTalkOutcome Function(String optionId)? onOptionSelected,
}) {
  return showChoiceReactionDialog(
    context,
    title: talk.title,
    subtitle: talk.subtitle,
    contextLines: talk.contextLines,
    options: [
      for (final option in talk.options)
        ChoiceReactionOption(
          id: option.id,
          label: option.label,
          description: option.description,
          icon: _toneIcon(option.tone),
          color: _toneColor(option.tone),
        ),
    ],
    sectionTitle: ArbStrings.ui_400,
    footer: ArbStrings.ui_401,
    keyPrefix: 'team-talk',
    icon: Icons.campaign_outlined,
    lockerRoom: true,
    reactionsTitle: ArbStrings.teamTalkReactionsTitle,
    effectsTitle: ArbStrings.teamTalkEffectsTitle,
    continueLabel: ArbStrings.continueGame,
    onOptionSelected: onOptionSelected == null
        ? null
        : (optionId) {
            final outcome = onOptionSelected(optionId);
            return ChoiceReactionResult(
              message: outcome.message,
              lines: [
                for (final reaction in outcome.reactions)
                  ChoiceReactionLine(
                    title: reaction.playerName,
                    text: reaction.text,
                    sentiment: reaction.sentiment,
                  ),
              ],
              effects: outcome.effects,
              charge: _toneCharge(outcome.tone),
            );
          },
  );
}

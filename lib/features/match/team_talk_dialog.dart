import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../common/choice_reaction_dialog.dart';

import '../../l10n/arb_consts.dart';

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
        ),
    ],
    sectionTitle: ArbStrings.ui_400,
    footer: ArbStrings.ui_401,
    keyPrefix: 'team-talk',
    icon: Icons.campaign_outlined,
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
            );
          },
  );
}

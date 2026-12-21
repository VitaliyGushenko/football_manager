import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

/// Вариант выбора в общем диалоге «ситуация → выбор → реакция».
class ChoiceReactionOption {
  const ChoiceReactionOption({
    required this.id,
    required this.label,
    required this.description,
  });

  final String id;
  final String label;
  final String description;
}

/// Реплика/строка реакции игрока или клуба на выбранный вариант.
class ChoiceReactionLine {
  const ChoiceReactionLine({
    this.title = '',
    required this.text,
    this.sentiment = 'neutral',
  });

  final String title;
  final String text;

  /// positive / negative / neutral.
  final String sentiment;
}

/// Результат выбора: сообщение, реплики и компактная сводка последствий.
class ChoiceReactionResult {
  const ChoiceReactionResult({
    required this.message,
    this.lines = const [],
    this.effects = const [],
  });

  final String message;
  final List<ChoiceReactionLine> lines;
  final List<String> effects;
}

/// Общий двухшаговый диалог: выбор варианта → экран реакции и последствий.
/// Используется командной установкой и событиями клубной жизни.
Future<String?> showChoiceReactionDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<ChoiceReactionOption> options,
  required String sectionTitle,
  required String reactionsTitle,
  required String effectsTitle,
  required String continueLabel,
  ChoiceReactionResult Function(String optionId)? onOptionSelected,
  String body = '',
  String footer = '',
  List<String> contextLines = const [],
  String keyPrefix = 'choice',
  IconData icon = Icons.campaign_outlined,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ChoiceReactionDialog(
      title: title,
      subtitle: subtitle,
      body: body,
      footer: footer,
      contextLines: contextLines,
      options: options,
      sectionTitle: sectionTitle,
      reactionsTitle: reactionsTitle,
      effectsTitle: effectsTitle,
      continueLabel: continueLabel,
      keyPrefix: keyPrefix,
      icon: icon,
      onOptionSelected: onOptionSelected,
    ),
  );
}

class _ChoiceReactionDialog extends StatefulWidget {
  const _ChoiceReactionDialog({
    required this.title,
    required this.subtitle,
    required this.body,
    required this.footer,
    required this.contextLines,
    required this.options,
    required this.sectionTitle,
    required this.reactionsTitle,
    required this.effectsTitle,
    required this.continueLabel,
    required this.keyPrefix,
    required this.icon,
    this.onOptionSelected,
  });

  final String title;
  final String subtitle;
  final String body;
  final String footer;
  final List<String> contextLines;
  final List<ChoiceReactionOption> options;
  final String sectionTitle;
  final String reactionsTitle;
  final String effectsTitle;
  final String continueLabel;
  final String keyPrefix;
  final IconData icon;
  final ChoiceReactionResult Function(String optionId)? onOptionSelected;

  @override
  State<_ChoiceReactionDialog> createState() => _ChoiceReactionDialogState();
}

class _ChoiceReactionDialogState extends State<_ChoiceReactionDialog> {
  ChoiceReactionOption? _selected;
  ChoiceReactionResult? _result;

  void _select(ChoiceReactionOption option) {
    final callback = widget.onOptionSelected;
    if (callback == null) {
      Navigator.of(context).pop(option.id);
      return;
    }
    final result = callback(option.id);
    setState(() {
      _selected = option;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 540),
        child: Semantics(
          namesRoute: true,
          label: widget.title,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            color: AppColors.surface,
            radius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _header(),
                if (widget.contextLines.isNotEmpty && result == null) ...[
                  const SizedBox(height: 7),
                  _contextChips(widget.contextLines),
                ],
                const SizedBox(height: 8),
                if (result == null) ..._buildChoice() else ..._buildReaction(result),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
          ),
          child: Icon(widget.icon, size: 20, color: AppColors.accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
              ),
              if (widget.subtitle.isNotEmpty)
                Text(
                  widget.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _contextChips(List<String> lines) {
    return Wrap(
      spacing: 5,
      runSpacing: 4,
      children: [
        for (final line in lines)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.15),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildChoice() {
    return [
      if (widget.body.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            widget.body,
            style: const TextStyle(fontSize: 11.5, height: 1.3),
          ),
        ),
        const SizedBox(height: 8),
      ],
      if (widget.sectionTitle.isNotEmpty) ...[
        SectionTitle(widget.sectionTitle, icon: Icons.record_voice_over_outlined),
        const SizedBox(height: 5),
      ],
      Flexible(
        child: ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: widget.options.length,
          itemBuilder: (context, index) {
            final option = widget.options[index];
            final isNeutral = option.id == 'none' || option.id == 'ignore';
            return Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Semantics(
                button: true,
                label: option.label,
                child: Material(
                  color: isNeutral ? AppColors.surface : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    key: ValueKey('${widget.keyPrefix}-${option.id}'),
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => _select(option),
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
                                  style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      if (widget.footer.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(
          widget.footer,
          style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
        ),
      ],
    ];
  }

  List<Widget> _buildReaction(ChoiceReactionResult result) {
    final lines = result.lines;
    final effects = result.effects;
    return [
      Flexible(
        child: SingleChildScrollView(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (result.message.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    result.message,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.25),
                  ),
                ),
              if (lines.isNotEmpty && widget.reactionsTitle.isNotEmpty) ...[
                const SizedBox(height: 8),
                SectionTitle(widget.reactionsTitle, icon: Icons.forum_outlined),
                const SizedBox(height: 4),
                for (var i = 0; i < lines.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Container(
                      key: ValueKey('${widget.keyPrefix}-reaction-$i'),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            lines[i].sentiment == 'positive'
                                ? Icons.sentiment_satisfied_alt_outlined
                                : (lines[i].sentiment == 'negative'
                                    ? Icons.sentiment_dissatisfied_outlined
                                    : Icons.person_outline),
                            size: 16,
                            color: lines[i].sentiment == 'positive'
                                ? AppColors.accent
                                : (lines[i].sentiment == 'negative'
                                    ? AppColors.warning
                                    : AppColors.textMuted),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (lines[i].title.isNotEmpty)
                                  Text(
                                    lines[i].title,
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                if (lines[i].title.isNotEmpty) const SizedBox(height: 1),
                                Text(
                                  lines[i].text,
                                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (effects.isNotEmpty && widget.effectsTitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                SectionTitle(widget.effectsTitle, icon: Icons.trending_up_rounded),
                const SizedBox(height: 4),
                for (final effect in effects)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '• $effect',
                      style: const TextStyle(fontSize: 10.5, height: 1.25),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 38,
        child: FilledButton(
          key: ValueKey('${widget.keyPrefix}-continue'),
          onPressed: () => Navigator.of(context).pop(_selected?.id),
          child: Text(widget.continueLabel),
        ),
      ),
    ];
  }
}

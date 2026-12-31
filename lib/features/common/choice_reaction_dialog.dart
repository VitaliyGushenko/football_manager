import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../../l10n/arb_consts.dart';
import '../../services/audio/ui_feedback.dart';
import '../common/widgets.dart';

/// Вариант выбора в общем диалоге «ситуация → выбор → реакция».
class ChoiceReactionOption {
  const ChoiceReactionOption({
    required this.id,
    required this.label,
    required this.description,
    this.icon,
    this.color,
  });

  final String id;
  final String label;
  final String description;

  /// Иконка тональности/типа выбора (например, для установки на матч).
  final IconData? icon;
  final Color? color;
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
    this.charge,
  });

  final String message;
  final List<ChoiceReactionLine> lines;
  final List<String> effects;

  /// Уровень заряда/мотивации команды (0..1) для сцены раздевалки.
  final double? charge;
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
  bool lockerRoom = false,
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
      lockerRoom: lockerRoom,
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
    this.lockerRoom = false,
    this.onOptionSelected,
  });

  final bool lockerRoom;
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
    UiFeedback.instance.confirm();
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
            padding: EdgeInsets.zero,
            color: AppColors.surface,
            radius: 18,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  if (widget.lockerRoom)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _LockerRoomPainter(
                          isLight: AppColors.isLight,
                          accent: AppColors.accent,
                          warning: AppColors.warning,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                ],
              ),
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
                          if (option.icon != null) ...[
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: (option.color ?? AppColors.accent).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: (option.color ?? AppColors.accent).withValues(alpha: 0.4),
                                ),
                              ),
                              child: Icon(option.icon, size: 16, color: option.color ?? AppColors.accent),
                            ),
                            const SizedBox(width: 8),
                          ],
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
              if (widget.lockerRoom && result.charge != null) ...[
                Row(
                  children: [
                    RingGauge(
                      value: result.charge!.clamp(0.0, 1.0),
                      size: 46,
                      strokeWidth: 5,
                      color: result.charge! >= 0.65 ? AppColors.accent : AppColors.warning,
                      center: Icon(
                        Icons.bolt_rounded,
                        size: 18,
                        color: result.charge! >= 0.65 ? AppColors.accent : AppColors.warning,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            ArbStrings.teamTalkCharge,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: result.charge!.clamp(0.0, 1.0),
                              minHeight: 6,
                              backgroundColor: AppColors.surfaceHigher,
                              color: result.charge! >= 0.65 ? AppColors.accent : AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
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

/// Задник раздевалки для командной установки: шкафчики, висящие футболки,
/// лавка и световой конус под потолком. Статичная отрисовка без blur.
class _LockerRoomPainter extends CustomPainter {
  const _LockerRoomPainter({
    required this.isLight,
    required this.accent,
    required this.warning,
  });

  final bool isLight;
  final Color accent;
  final Color warning;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final top = Color.lerp(AppColors.surface, AppColors.surfaceHigh, 0.65)!;
    final bottom = Color.lerp(AppColors.surface, AppColors.bg, 0.35)!;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(Offset.zero & size),
    );

    // Световой конус сверху.
    final light = Path()
      ..moveTo(w * 0.42, 0)
      ..lineTo(w * 0.58, 0)
      ..lineTo(w * 0.78, h * 0.62)
      ..lineTo(w * 0.22, h * 0.62)
      ..close();
    canvas.drawPath(
      light,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            warning.withValues(alpha: isLight ? 0.10 : 0.14),
            warning.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h * 0.62)),
    );

    // Шкафчики слева и справа.
    final locker = Paint()
      ..color = (isLight ? Colors.black : Colors.white).withValues(alpha: isLight ? 0.035 : 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final doorW = w * 0.10;
    for (var i = 0; i < 3; i++) {
      final topY = h * (0.12 + i * 0.015);
      final hRect = h * 0.52;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.02 + i * (doorW + 4), topY, doorW, hRect), const Radius.circular(4)),
        locker,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.98 - doorW - i * (doorW + 4), topY, doorW, hRect),
          const Radius.circular(4),
        ),
        locker,
      );
    }

    // Висящие футболки.
    final shirt = Paint()..color = accent.withValues(alpha: isLight ? 0.10 : 0.14);
    for (var i = 0; i < 3; i++) {
      final cx = w * (0.33 + i * 0.17);
      final cy = h * 0.26;
      final shirtW = w * 0.085;
      final shirtH = h * 0.20;
      final path = Path()
        ..moveTo(cx - shirtW * 0.28, cy)
        ..lineTo(cx - shirtW * 0.5, cy + shirtH * 0.22)
        ..lineTo(cx - shirtW * 0.36, cy + shirtH * 0.36)
        ..lineTo(cx - shirtW * 0.26, cy + shirtH * 0.24)
        ..lineTo(cx - shirtW * 0.24, cy + shirtH)
        ..lineTo(cx + shirtW * 0.24, cy + shirtH)
        ..lineTo(cx + shirtW * 0.26, cy + shirtH * 0.24)
        ..lineTo(cx + shirtW * 0.36, cy + shirtH * 0.36)
        ..lineTo(cx + shirtW * 0.5, cy + shirtH * 0.22)
        ..lineTo(cx + shirtW * 0.28, cy)
        ..close();
      canvas.drawPath(path, shirt);
    }

    // Лавка внизу.
    final bench = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.80, w * 0.76, h * 0.10),
      const Radius.circular(8),
    );
    canvas.drawRRect(bench, Paint()..color = warning.withValues(alpha: isLight ? 0.10 : 0.14));
  }

  @override
  bool shouldRepaint(covariant _LockerRoomPainter old) =>
      old.isLight != isLight || old.accent != accent || old.warning != warning;
}

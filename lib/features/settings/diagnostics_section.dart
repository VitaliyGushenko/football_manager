import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../services/diagnostics/crash_log_service.dart';

/// Секция настроек «Журнал ошибок»: просмотр, копирование и очистка
/// локального журнала необработанных исключений.
class DiagnosticsSection extends StatelessWidget {
  const DiagnosticsSection({super.key});

  Future<void> _openLog(BuildContext context) async {
    final log = await CrashLogService.read();
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final l10n = dialogContext.l10n;
        return AlertDialog(
          backgroundColor: Theme.of(dialogContext).colorScheme.surface,
          title: Text(
            l10n.diagnosticsTitle,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: SelectableText(
                log.trim().isEmpty ? l10n.diagnosticsEmpty : log,
                key: const ValueKey('diagnostics-log-text'),
                style: const TextStyle(fontSize: 11, height: 1.3),
              ),
            ),
          ),
          actions: [
            if (log.trim().isNotEmpty)
              TextButton(
                key: const ValueKey('diagnostics-clear'),
                onPressed: () async {
                  await CrashLogService.clear();
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  messenger.showSnackBar(SnackBar(content: Text(l10n.diagnosticsCleared)));
                },
                child: Text(l10n.diagnosticsClear),
              ),
            if (log.trim().isNotEmpty)
              FilledButton(
                key: const ValueKey('diagnostics-copy'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: log));
                  messenger.showSnackBar(SnackBar(content: Text(l10n.diagnosticsCopied)));
                },
                child: Text(l10n.diagnosticsCopy),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.close),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.diagnosticsTitle,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: scheme.onSurface),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.diagnosticsHint,
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant, height: 1.25),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          key: const ValueKey('diagnostics-open'),
          onPressed: () => _openLog(context),
          icon: const Icon(Icons.bug_report_outlined, size: 16),
          label: Text(l10n.diagnosticsOpen),
        ),
      ],
    );
  }
}

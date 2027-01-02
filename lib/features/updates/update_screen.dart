import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';
import '../../l10n/l10n.dart';
import '../common/widgets.dart';
import 'updates_settings_section.dart';

/// Отдельный экран обновлений, открываемый из главного меню и настроек.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({
    super.key,
    this.datasetVersion,
    this.season,
  });

  final String? datasetVersion;
  final String? season;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      key: const ValueKey('update-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('update-back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: l10n.back,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      minimumSize: const Size(38, 38),
                      maximumSize: const Size(38, 38),
                      padding: EdgeInsets.zero,
                    ),
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      size: 18,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Icon(
                      Icons.system_update_alt_rounded,
                      size: 20,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ArbStrings.ui_806,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        height: 1.05,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: UpdatesSettingsSection(
                      datasetVersion: datasetVersion,
                      season: season,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

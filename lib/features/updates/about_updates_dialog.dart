import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../services/update/update_models.dart';
import '../../services/update/update_service.dart';
import '../common/widgets.dart';

Future<void> showAboutUpdatesDialog(
  BuildContext context, {
  required String datasetVersion,
  required String season,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AboutUpdatesDialog(datasetVersion: datasetVersion, season: season),
  );
}

class _AboutUpdatesDialog extends StatefulWidget {
  const _AboutUpdatesDialog({required this.datasetVersion, required this.season});

  final String datasetVersion;
  final String season;

  @override
  State<_AboutUpdatesDialog> createState() => _AboutUpdatesDialogState();
}

class _AboutUpdatesDialogState extends State<_AboutUpdatesDialog> {
  final UpdateService _service = UpdateService();
  AppVersion? _current;
  UpdateCheckResult? _check;
  bool _checking = false;
  bool _installing = false;
  double _progress = 0;
  String? _message;
  bool _messageGood = true;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final version = await _service.currentVersion();
    if (mounted) setState(() => _current = version);
  }

  Future<void> _checkUpdates() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _message = null;
      _check = null;
    });
    final result = await _service.check(force: true);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _check = result;
      if (result.status == UpdateCheckStatus.error) {
        _message = result.message ?? 'Не удалось проверить обновления.';
        _messageGood = false;
      }
    });
  }

  Future<void> _downloadAndInstall(UpdateInfo update) async {
    if (_installing) return;
    setState(() {
      _installing = true;
      _progress = 0;
      _message = null;
    });
    try {
      final file = await _service.download(
        update,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      setState(() {
        _progress = 1;
        _message = 'Загрузка завершена. Запускаю установщик…';
        _messageGood = true;
      });
      await _service.install(file);
      if (!mounted) return;
      setState(() {
        _installing = false;
        _message = 'Подтвердите установку в системном окне Android.';
        _messageGood = true;
      });
    } on UpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _installing = false;
        _message = error.message;
        _messageGood = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _installing = false;
        _message = 'Ошибка обновления: $error';
        _messageGood = false;
      });
    }
  }

  String _formatSize(int bytes) {
    if (bytes >= 1048576) return '${(bytes / 1048576).toStringAsFixed(1)} МБ';
    if (bytes >= 1024) return '${(bytes / 1024).round()} КБ';
    return '$bytes Б';
  }

  @override
  Widget build(BuildContext context) {
    final update = _check?.status == UpdateCheckStatus.available ? _check!.update : null;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 440),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                      ),
                      child: Icon(Icons.sports_soccer, color: AppColors.accent, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Coach Career', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                          Text(
                            'Версия ${_current?.name ?? '…'} · датасет ${widget.datasetVersion} · сезон ${widget.season}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (update != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Доступно обновление ${update.versionName}',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${update.isBeta ? 'Бета-канал' : 'Стабильный релиз'} · ${_formatSize(update.sizeBytes)}',
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                        if (update.changelog.trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            update.changelog.trim(),
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: AppColors.text, height: 1.3),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_installing) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: _progress > 0 ? _progress : null,
                        minHeight: 7,
                        backgroundColor: AppColors.surfaceHigher,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _progress > 0 && _progress < 1
                          ? 'Загрузка APK… ${(_progress * 100).round()}%'
                          : 'Подготовка обновления…',
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 7),
                    _MessageBox(message: _message!, good: _messageGood),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        onPressed: _installing ? null : () => _downloadAndInstall(update),
                        icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                        label: Text(_installing ? 'Загрузка…' : 'Скачать и установить'),
                      ),
                      if (!update.force)
                        OutlinedButton(
                          onPressed: _installing ? null : () => Navigator.of(context).pop(),
                          child: const Text('Позже'),
                        ),
                    ],
                  ),
                ] else ...[
                  Text(
                    'Проверьте наличие новой версии на GitHub Releases. APK загружается с проверкой размера и SHA-256.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 7),
                    _MessageBox(message: _message!, good: _messageGood),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        onPressed: _checking ? null : _checkUpdates,
                        icon: Icon(_checking ? Icons.hourglass_top_rounded : Icons.refresh_rounded, size: 16),
                        label: Text(_checking ? 'Проверка…' : 'Проверить обновления'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _service.openReleasesPage,
                        icon: const Icon(Icons.open_in_new_rounded, size: 15),
                        label: const Text('GitHub Releases'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Coach Career — неофициальный фанатский проект. Не связан с EA Sports, клубами и лигами. '
                  'Данные: FC 26 (CC BY 4.0), календарь openfootball (CC0), эмблемы — товарные знаки клубов. '
                  'Изображения трофеев: Images by Woopicx.com.',
                  style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message, required this.good});

  final String message;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final color = good ? AppColors.teal : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color, height: 1.25),
      ),
    );
  }
}

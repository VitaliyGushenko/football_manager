import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/l10n.dart';
import '../../services/update/update_models.dart';
import '../../services/update/update_service.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
/// Секция «Обновления и приложение» на экране настроек: версия, проверка
/// обновлений через GitHub Releases, загрузка и установка APK.
class UpdatesSettingsSection extends StatefulWidget {
  const UpdatesSettingsSection({
    super.key,
    required this.datasetVersion,
    required this.season,
    this.service,
  });

  final String? datasetVersion;
  final String? season;

  /// Для тестов: внедряемый сервис обновлений. В приложении создаётся сам.
  final UpdateService? service;

  @override
  State<UpdatesSettingsSection> createState() => _UpdatesSettingsSectionState();
}

class _UpdatesSettingsSectionState extends State<UpdatesSettingsSection> {
  late final UpdateService _service;
  late final bool _ownsService;
  AppVersion? _current;
  UpdateCheckResult? _check;
  bool _checking = false;
  bool _requestInFlight = false;
  bool _installing = false;
  double _progress = 0;
  bool _cancelRequested = false;
  String? _message;
  bool _messageGood = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? UpdateService();
    _ownsService = widget.service == null;
    _loadVersion();
    // Открытие раздела обновлений сразу проверяет свежий релиз, чтобы не
    // зависеть от ручного нажатия и суточного кэша прошлой проверки.
    _checkUpdates(silent: true);
  }

  @override
  void dispose() {
    _cancelRequested = true;
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final version = await _service.currentVersion();
    if (mounted) setState(() => _current = version);
  }

  Future<void> _checkUpdates({bool silent = false}) async {
    if (_requestInFlight) return;
    _requestInFlight = true;
    if (!silent) {
      setState(() {
        _checking = true;
        _message = null;
        _check = null;
      });
    }
    try {
      final result = await _service.check(force: true);
      if (!mounted) return;
      setState(() {
        _checking = false;
        _check = result;
        if (result.status == UpdateCheckStatus.upToDate) {
          _message = ArbStrings.ui_800;
          _messageGood = true;
        } else if (result.status == UpdateCheckStatus.error) {
          _message = result.message ?? ArbStrings.ui_801;
          _messageGood = false;
        }
      });
    } finally {
      _requestInFlight = false;
    }
  }

  Future<bool> _confirmDownload(UpdateInfo update) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(ArbStrings.ui_802, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(
          ArbStrings.ui_1155((update.versionName), (_formatSize(update.sizeBytes))),
          style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3),
        ),
        actions: [
          TextButton(
            key: const ValueKey('update-confirm-cancel'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            key: const ValueKey('update-confirm-download'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.downloadUpdate),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _downloadAndInstall(UpdateInfo update) async {
    if (_installing) return;
    final confirmed = await _confirmDownload(update);
    if (!mounted || !confirmed) return;
    setState(() {
      _installing = true;
      _cancelRequested = false;
      _progress = 0;
      _message = null;
    });
    try {
      final file = await _service.download(
        update,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        isCancelled: () => _cancelRequested,
      );
      if (!mounted) return;
      setState(() {
        _progress = 1;
        _message = ArbStrings.ui_803;
        _messageGood = true;
      });
      await _service.install(file);
      if (!mounted) return;
      setState(() {
        _installing = false;
        _message = ArbStrings.ui_804;
        _messageGood = true;
      });
    } on UpdateCancelled {
      if (!mounted) return;
      setState(() {
        _installing = false;
        _message = ArbStrings.ui_805;
        _messageGood = false;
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
        _message = ArbStrings.ui_1156((error));
        _messageGood = false;
      });
    }
  }

  String _formatSize(int bytes) {
    if (bytes >= 1048576) return ArbStrings.ui_1157(((bytes / 1048576).toStringAsFixed(1)));
    if (bytes >= 1024) return ArbStrings.ui_1158(((bytes / 1024).round()));
    return ArbStrings.ui_1159((bytes));
  }

  @override
  Widget build(BuildContext context) {
    final update = _check?.status == UpdateCheckStatus.available
        ? _check!.update
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          ArbStrings.ui_806,
          icon: Icons.system_update_alt_rounded,
        ),
        const SizedBox(height: 4),
        Text(
          ArbStrings.ui_1160((_current?.name ?? '…'), (widget.datasetVersion == null ? '' : ArbStrings.ui_1245((widget.datasetVersion))), (widget.season == null ? '' : ArbStrings.ui_1246((widget.season)))),
          style: TextStyle(
            fontSize: 10.5,
            color: AppColors.textMuted,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 6),
        if (update != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.updateAvailable(update.versionName),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ArbStrings.ui_1263(
                    (update.isBeta ? ArbStrings.ui_1253 : ArbStrings.ui_1254),
                    (_formatSize(update.sizeBytes)),
                  ),
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
                if (update.changelog.trim().isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    update.changelog.trim(),
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.text,
                      height: 1.3,
                    ),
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    _progress > 0 && _progress < 1
                        ? ArbStrings.ui_1161(((_progress * 100).round()))
                        : ArbStrings.ui_807,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                ),
                TextButton(
                  key: const ValueKey('settings-cancel-update'),
                  onPressed: () => setState(() => _cancelRequested = true),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    context.l10n.cancelDownload,
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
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
                key: const ValueKey('settings-download-update'),
                onPressed: _installing
                    ? null
                    : () => _downloadAndInstall(update),
                icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                label: Text(_installing ? context.l10n.downloading : context.l10n.downloadUpdate),
              ),
              if (!update.isForcedFor(_current ?? const AppVersion(name: '0.0.0', code: 0)))
                OutlinedButton(
                  key: const ValueKey('settings-update-later'),
                  onPressed: _installing
                      ? null
                      : () => setState(() => _check = null),
                  child: Text(context.l10n.later),
                ),
            ],
          ),
          if (update.isForcedFor(_current ?? const AppVersion(name: '0.0.0', code: 0))) ...[
            const SizedBox(height: 6),
            Text(
              ArbStrings.forcedUpdateBody,
              key: const ValueKey('update-forced-block'),
              style: TextStyle(fontSize: 10.5, color: AppColors.warning, height: 1.25),
            ),
          ],
        ] else ...[
          Text(
            ArbStrings.ui_808,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.textMuted,
              height: 1.3,
            ),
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
                key: const ValueKey('settings-check-updates'),
                onPressed: _checking ? null : _checkUpdates,
                icon: Icon(
                  _checking
                      ? Icons.hourglass_top_rounded
                      : Icons.refresh_rounded,
                  size: 16,
                ),
                label: Text(_checking ? ArbStrings.ui_809 : context.l10n.checkUpdates),
              ),
              OutlinedButton.icon(
                key: const ValueKey('settings-github-releases'),
                onPressed: _service.openReleasesPage,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('GitHub Releases'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          ArbStrings.ui_1162,
          style: TextStyle(
            fontSize: 9.5,
            color: AppColors.textDim,
            height: 1.3,
          ),
        ),
      ],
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
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
          height: 1.25,
        ),
      ),
    );
  }
}

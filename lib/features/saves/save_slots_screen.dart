import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/l10n.dart';
import '../../services/audio/audio_service.dart';
import '../../services/cloud/cloud_save_service.dart';
import '../../services/save/save_repository.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
enum SaveSlotsMode { load, save }

/// Экран слотов сохранения: автосейв + 3 ручных слота.
/// В режиме load возвращает выбранный [CareerState] через Navigator.pop.
class SaveSlotsScreen extends StatefulWidget {
  const SaveSlotsScreen({
    super.key,
    required this.repository,
    this.mode = SaveSlotsMode.load,
    this.currentState,
    this.cloudService,
    this.cloudConfig,
  });

  final SaveRepository repository;
  final SaveSlotsMode mode;
  final CareerState? currentState;
  final CloudSaveService? cloudService;
  final CloudSaveConfig? cloudConfig;

  @override
  State<SaveSlotsScreen> createState() => _SaveSlotsScreenState();
}

class _SaveSlotsScreenState extends State<SaveSlotsScreen> {
  List<SaveSlotInfo?>? _slots;
  bool _busy = false;
  late final CloudSaveService _cloudService;
  CloudSaveConfig? _cloudConfig;

  @override
  void initState() {
    super.initState();
    _cloudService = widget.cloudService ?? CloudSaveService();
    _cloudConfig = widget.cloudConfig;
    if (widget.cloudConfig == null) _loadCloudConfig();
    _reload();
  }

  Future<void> _loadCloudConfig() async {
    final config = await _cloudService.loadConfig();
    if (mounted) setState(() => _cloudConfig = config);
  }

  Future<void> _reload() async {
    setState(() => _busy = true);
    final slots = await widget.repository.listSlots();
    if (!mounted) return;
    setState(() {
      _slots = slots;
      _busy = false;
    });
  }

  Future<bool> _confirm(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(message, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.l10n.confirm)),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _save(int slot, SaveSlotInfo? existing) async {
    final state = widget.currentState;
    if (state == null || _busy) return;
    if (existing != null) {
      final ok = await _confirm(
        context.l10n.saveOverwriteTitle(slot),
        context.l10n.saveOverwriteBody(existing.clubName, formatDateRu(existing.date)),
      );
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      await widget.repository.save(slot, state);
      AudioService.instance.playSave();
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.saveSaved(slot))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.saveFailed('$error'))),
      );
    }
  }

  Future<void> _load(int slot) async {
    if (_busy) return;
    setState(() => _busy = true);
    final state = await widget.repository.load(slot);
    if (!mounted) return;
    if (state == null) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.repository.lastError ?? context.l10n.loadFailed)),
      );
      return;
    }
    Navigator.of(context).pop(state);
  }

  Future<void> _delete(int slot) async {
    if (_busy) return;
    final ok = await _confirm(
      context.l10n.deleteSlotTitle(slot),
      context.l10n.deleteSlotBody,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await widget.repository.delete(slot);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.saveFailed('$error'))),
      );
      return;
    }
    await _reload();
  }

  Future<void> _export(int slot) async {
    if (_busy) return;
    final code = await widget.repository.exportSlot(slot);
    if (!mounted) return;
    if (code == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.repository.lastError ?? context.l10n.exportFailed)),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.exportSuccess)),
    );
  }

  Future<void> _openImportDialog() async {
    if (_busy) return;
    final controller = TextEditingController();
    var targetSlot = 1;
    final result = await showDialog<({int slot, String code})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(context.l10n.importSaveTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.l10n.importSaveHint,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.25),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(context.l10n.slotLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    DropdownButton<int>(
                      value: targetSlot,
                      dropdownColor: AppColors.surfaceHigh,
                      items: [
                        for (var slot = 1; slot <= SaveRepository.manualSlots; slot++)
                          DropdownMenuItem(value: slot, child: Text(context.l10n.slotName(slot))),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => targetSlot = value);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('save-import-code'),
                  controller: controller,
                  maxLines: 4,
                  minLines: 2,
                  style: const TextStyle(fontSize: 11),
                  decoration: const InputDecoration(hintText: 'CCSAVE1:...'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel)),
            FilledButton(
              key: const ValueKey('save-import-confirm'),
              onPressed: () => Navigator.pop(context, (slot: targetSlot, code: controller.text)),
              child: Text(context.l10n.importConfirm),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (!mounted || result == null) return;
    final slots = _slots;
    final existing = slots != null && result.slot < slots.length ? slots[result.slot] : null;
    if (existing != null) {
      final overwrite = await _confirm(
        context.l10n.saveOverwriteTitle(result.slot),
        context.l10n.saveOverwriteBody(existing.clubName, formatDateRu(existing.date)),
      );
      if (!overwrite || !mounted) return;
    }
    setState(() => _busy = true);
    final ok = await widget.repository.importSlot(result.slot, result.code);
    if (!mounted) return;
    await _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? context.l10n.importSuccess(result.slot)
              : (widget.repository.lastError ?? context.l10n.importFailed),
        ),
      ),
    );
  }

  Future<void> _cloudUpload(int slot) async {
    if (_busy) return;
    final config = _cloudConfig;
    if (config == null || !config.isConfigured) return;
    setState(() => _busy = true);
    try {
      final code = await widget.repository.exportSlot(slot);
      if (code == null) {
        throw CloudSaveException(widget.repository.lastError ?? ArbStrings.ui_491);
      }
      await _cloudService.upload(config: config, slot: slot, code: code);
      if (!mounted) return;
      setState(() => _busy = false);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.cloudUploaded(slot))),
      );
    } on CloudSaveException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.cloudUploadFailed(error.message))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.cloudUploadFailed('$error'))),
      );
    }
  }

  Future<void> _cloudDownload(int slot) async {
    if (_busy) return;
    final config = _cloudConfig;
    if (config == null || !config.isConfigured) return;
    final ok = await _confirm(
      context.l10n.cloudConfirmTitle(slot),
      context.l10n.cloudConfirmBody,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final code = await _cloudService.download(config: config, slot: slot);
      if (!mounted) return;
      if (code == null) {
        setState(() => _busy = false);
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(content: Text(context.l10n.cloudEmpty)),
        );
        return;
      }
      final imported = await widget.repository.importSlot(slot, code);
      await _reload();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            imported
                ? context.l10n.cloudDownloaded(slot)
                : (widget.repository.lastError ?? context.l10n.importFailed),
          ),
        ),
      );
    } on CloudSaveException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.cloudDownloadFailed(error.message))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.cloudDownloadFailed('$error'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaveMode = widget.mode == SaveSlotsMode.save;
    final cloudReady = _cloudConfig?.isConfigured ?? false;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: context.l10n.back,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      minimumSize: const Size(38, 38),
                      maximumSize: const Size(38, 38),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(context.l10n.savesTitle, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        Text(
                          isSaveMode ? context.l10n.savesSaveSubtitle : context.l10n.savesLoadSubtitle,
                          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('saves-import-button'),
                    onPressed: _busy ? null : _openImportDialog,
                    tooltip: context.l10n.importSave,
                    icon: Icon(Icons.upload_file_rounded, size: 18, color: AppColors.accent),
                  ),
                  IconButton(
                    onPressed: _busy ? null : _reload,
                    tooltip: context.l10n.refresh,
                    icon: Icon(Icons.refresh_rounded, size: 18, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _slots == null
                    ? Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent))
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: SaveRepository.slots.length,
                        separatorBuilder: (_, index) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final slot = SaveRepository.slots[index];
                          final info = _slots![index];
                          return _SlotRow(
                            slot: slot,
                            info: info,
                            mode: widget.mode,
                            busy: _busy,
                            onSave: widget.currentState == null ? null : () => _save(slot, info),
                            onLoad: info == null ? null : () => _load(slot),
                            onDelete: info == null ? null : () => _delete(slot),
                            onExport: info == null ? null : () => _export(slot),
                            onCloudUpload: cloudReady && info != null ? () => _cloudUpload(slot) : null,
                            onCloudDownload: cloudReady ? () => _cloudDownload(slot) : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlotRow extends StatelessWidget {
  const _SlotRow({
    required this.slot,
    required this.info,
    required this.mode,
    required this.busy,
    required this.onSave,
    required this.onLoad,
    required this.onDelete,
    this.onExport,
    this.onCloudUpload,
    this.onCloudDownload,
  });

  final int slot;
  final SaveSlotInfo? info;
  final SaveSlotsMode mode;
  final bool busy;
  final VoidCallback? onSave;
  final VoidCallback? onLoad;
  final VoidCallback? onDelete;
  final VoidCallback? onExport;
  final VoidCallback? onCloudUpload;
  final VoidCallback? onCloudDownload;

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    final isAuto = slot == SaveRepository.autosaveSlot;
    final isSaveMode = mode == SaveSlotsMode.save;
    final canSaveHere = isSaveMode && !isAuto && onSave != null;
    final title = isAuto ? context.l10n.autosave : context.l10n.slotName(slot);
    final accent = isAuto ? AppColors.teal : AppColors.accent;
    final iconBox = Container(
      width: phone ? 36 : 42,
      height: phone ? 36 : 42,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Icon(
        isAuto ? Icons.autorenew_rounded : Icons.save_outlined,
        color: accent,
        size: phone ? 18 : 20,
      ),
    );
    final infoBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 2,
          children: [
            Text(title, style: TextStyle(fontSize: phone ? 13 : 13.5, fontWeight: FontWeight.w800, color: accent)),
            if (isAuto)
              Text(
                context.l10n.autoUpdated,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: AppColors.textDim),
              ),
          ],
        ),
        const SizedBox(height: 2),
        if (info == null)
          Text(context.l10n.emptySlot, style: TextStyle(fontSize: 12, color: AppColors.textMuted))
        else ...[
          Text(
            info!.mode == CareerMode.player
                ? '${info!.clubName} · ${info!.coachName} (${ArbStrings.playerModeShort})'
                : '${info!.clubName} · ${info!.coachName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 1),
          Text(
            context.l10n.seasonSaved(
              info!.season,
              formatDateRu(info!.date),
              formatDateTimeShort(info!.savedAt),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
        ],
      ],
    );
    final saveAction = canSaveHere
        ? SizedBox(
            height: 34,
            child: FilledButton.icon(
              onPressed: busy ? null : onSave,
              icon: const Icon(Icons.save_rounded, size: 16),
              label: Text(info == null ? context.l10n.saveButton : context.l10n.overwriteButton),
            ),
          )
        : null;
    final loadAction = !isSaveMode && onLoad != null
        ? SizedBox(
            height: 34,
            child: FilledButton.icon(
              onPressed: busy ? null : onLoad,
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: Text(context.l10n.loadGame),
            ),
          )
        : null;
    final actions = <Widget>[
      ?saveAction,
      ?loadAction,
      if (isSaveMode && onLoad != null)
        IconButton(
          onPressed: busy ? null : onLoad,
          tooltip: context.l10n.loadSaveTooltip,
          icon: Icon(Icons.play_circle_outline_rounded, size: 20, color: AppColors.accent),
        ),
      if (onCloudUpload != null)
        IconButton(
          key: ValueKey('save-cloud-upload-$slot'),
          onPressed: busy ? null : onCloudUpload,
          tooltip: context.l10n.cloudUploadTooltip,
          icon: Icon(Icons.cloud_upload_outlined, size: 18, color: AppColors.info),
        ),
      if (onCloudDownload != null)
        IconButton(
          key: ValueKey('save-cloud-download-$slot'),
          onPressed: busy ? null : onCloudDownload,
          tooltip: context.l10n.cloudDownloadTooltip,
          icon: Icon(Icons.cloud_download_outlined, size: 18, color: AppColors.info),
        ),
      if (onExport != null)
        IconButton(
          key: ValueKey('save-export-$slot'),
          onPressed: busy ? null : onExport,
          tooltip: context.l10n.exportSave,
          icon: Icon(Icons.ios_share_rounded, size: 18, color: AppColors.teal),
        ),
      if (onDelete != null)
        IconButton(
          onPressed: busy ? null : onDelete,
          tooltip: context.l10n.deleteSaveTooltip,
          icon: Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.danger),
        ),
    ];
    if (phone) {
      return Panel(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                iconBox,
                const SizedBox(width: 10),
                Expanded(child: infoBlock),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: actions,
              ),
            ],
          ],
        ),
      );
    }
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          iconBox,
          const SizedBox(width: 12),
          Expanded(child: infoBlock),
          const SizedBox(width: 8),
          for (final action in actions) ...[action, const SizedBox(width: 4)],
        ],
      ),
    );
  }
}

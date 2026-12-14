import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../services/save/save_repository.dart';
import '../common/format.dart';
import '../common/widgets.dart';

enum SaveSlotsMode { load, save }

/// Экран слотов сохранения: автосейв + 3 ручных слота.
/// В режиме load возвращает выбранный [CareerState] через Navigator.pop.
class SaveSlotsScreen extends StatefulWidget {
  const SaveSlotsScreen({
    super.key,
    required this.repository,
    this.mode = SaveSlotsMode.load,
    this.currentState,
  });

  final SaveRepository repository;
  final SaveSlotsMode mode;
  final CareerState? currentState;

  @override
  State<SaveSlotsScreen> createState() => _SaveSlotsScreenState();
}

class _SaveSlotsScreenState extends State<SaveSlotsScreen> {
  List<SaveSlotInfo?>? _slots;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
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
        content: Text(message, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Подтвердить')),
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
        'Перезаписать слот $slot?',
        'Текущее сохранение (${existing.clubName}, ${formatDateRu(existing.date)}) будет заменено.',
      );
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      await widget.repository.save(slot, state);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Карьера сохранена в слот $slot')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить: $error')),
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
        SnackBar(content: Text(widget.repository.lastError ?? 'Не удалось загрузить сохранение')),
      );
      return;
    }
    Navigator.of(context).pop(state);
  }

  Future<void> _delete(int slot) async {
    if (_busy) return;
    final ok = await _confirm('Удалить слот $slot?', 'Сохранение будет удалено без возможности восстановления.');
    if (!ok) return;
    setState(() => _busy = true);
    await widget.repository.delete(slot);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final isSaveMode = widget.mode == SaveSlotsMode.save;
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
                    tooltip: 'Назад',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: const BorderSide(color: AppColors.border),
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
                        const Text('Сохранения', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        Text(
                          isSaveMode
                              ? 'Выберите слот для сохранения текущей карьеры'
                              : 'Выберите карьеру для продолжения',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _busy ? null : _reload,
                    tooltip: 'Обновить',
                    icon: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _slots == null
                    ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent))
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
  });

  final int slot;
  final SaveSlotInfo? info;
  final SaveSlotsMode mode;
  final bool busy;
  final VoidCallback? onSave;
  final VoidCallback? onLoad;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final isAuto = slot == SaveRepository.autosaveSlot;
    final isSaveMode = mode == SaveSlotsMode.save;
    final canSaveHere = isSaveMode && !isAuto && onSave != null;
    final title = isAuto ? 'Автосохранение' : 'Слот $slot';
    final accent = isAuto ? AppColors.teal : AppColors.accent;

    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Icon(
              isAuto ? Icons.autorenew_rounded : Icons.save_outlined,
              color: accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: accent)),
                    if (isAuto) ...[
                      const SizedBox(width: 8),
                      const Text('обновляется автоматически', style: TextStyle(fontSize: 10, color: AppColors.textDim)),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                if (info == null)
                  const Text('Пусто', style: TextStyle(fontSize: 12, color: AppColors.textMuted))
                else ...[
                  Text(
                    '${info!.clubName} · ${info!.coachName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Сезон ${info!.season} · ${formatDateRu(info!.date)} · сохранено ${formatDateTimeShort(info!.savedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (canSaveHere) ...[
            SizedBox(
              height: 34,
              child: FilledButton.icon(
                onPressed: busy ? null : onSave,
                icon: const Icon(Icons.save_rounded, size: 16),
                label: Text(info == null ? 'Сохранить' : 'Перезаписать'),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (!isSaveMode && onLoad != null) ...[
            SizedBox(
              height: 34,
              child: FilledButton.icon(
                onPressed: busy ? null : onLoad,
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: const Text('Загрузить'),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (isSaveMode && onLoad != null)
            IconButton(
              onPressed: busy ? null : onLoad,
              tooltip: 'Загрузить сохранение',
              icon: const Icon(Icons.play_circle_outline_rounded, size: 20, color: AppColors.accent),
            ),
          if (onDelete != null)
            IconButton(
              onPressed: busy ? null : onDelete,
              tooltip: 'Удалить сохранение',
              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.danger),
            ),
        ],
      ),
    );
  }
}

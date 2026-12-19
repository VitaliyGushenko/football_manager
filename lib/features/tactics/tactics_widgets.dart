part of 'tactics_screen.dart';

extension _TacticsBoardBuilders on _TacticsScreenState {
  Widget _iconButton({required IconData icon, required String tooltip, required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.text),
        ),
      ),
    );
  }

  Widget _layerChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: active ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.2,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildPitchPanel() {
    final benchCount = _bench.whereType<String>().length;
    final held = _playerById(_heldPlayerId);
    final board = TacticalBoardData.buildFromLineup(
      data: widget.data,
      state: _career,
      plan: _draftPlan(),
      lineup: _lineup,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // На узких экранах колонка запаса компактнее, на широких — шире,
        // чтобы имена читались, а поле получало максимум высоты.
        final railWidth = constraints.maxWidth < 360 ? 72.0 : 92.0;
        const boardGap = 5.0;
        const fieldAspect = 68 / 105;
        final innerWidth = math.max(1.0, constraints.maxWidth - 10);
        final boardAreaHeight = math.max(1.0, constraints.maxHeight - 6 - 20);
        final maxFieldWidth = math.max(1.0, innerWidth - railWidth - boardGap - 4);
        final fieldHeight = math.min(
          math.max(1.0, boardAreaHeight - 4),
          maxFieldWidth / fieldAspect,
        );
        final fieldWidth = fieldHeight * fieldAspect;
        return Container(
          padding: const EdgeInsets.fromLTRB(5, 3, 5, 3),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 18,
                child: Row(
                  children: [
                    Text(
                      ArbStrings.ui_336,
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _layerChip(ArbStrings.ui_337, _showArrows, () => _rebuild(() => _showArrows = !_showArrows)),
                    const SizedBox(width: 4),
                    _layerChip(ArbStrings.ui_338, _showLinks, () => _rebuild(() => _showLinks = !_showLinks)),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        ArbStrings.ui_1003(((board.averageCohesion * 100).round())),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.teal),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: fieldWidth + 4,
                      height: fieldHeight + 4,
                      child: TacticalBoardPitch(
                        data: board,
                        onSlotTap: _onSlotTap,
                        onDropOnSlot: _onDropSlot,
                        heldPlayerId: _heldPlayerId,
                        showArrows: _showArrows,
                        showLinks: _showLinks,
                      ),
                    ),
                    const SizedBox(width: boardGap),
                    SizedBox(
                      width: railWidth,
                      height: boardAreaHeight,
                      child: _buildBenchRail(benchCount, held),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBenchRail(int benchCount, Player? held) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ArbStrings.ui_1083((benchCount)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 7.8, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.textMuted),
        ),
        const SizedBox(height: 1),
        SizedBox(
          height: 11,
          child: Text(
            held != null ? ArbStrings.ui_1084((held.shortName)) : ArbStrings.ui_663,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 7.2,
              fontWeight: held != null ? FontWeight.w800 : FontWeight.w400,
              color: held != null ? AppColors.accent : AppColors.textDim,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: Column(
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(height: 2),
                Expanded(child: _benchSlot(i)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _benchSlot(int index) {
    final id = _bench[index];
    final player = _playerById(id);
    final held = player != null && _heldPlayerId == player.id;
    final label = player == null ? '+' : _shortName(player.shortName);

    Widget content = Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: held
            ? AppColors.accent.withValues(alpha: 0.18)
            : (player == null ? AppColors.surfaceHigh.withValues(alpha: 0.5) : AppColors.surfaceHigh),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: held ? AppColors.accent.withValues(alpha: 0.8) : AppColors.border,
          width: held ? 1.4 : 1,
        ),
      ),
      child: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: player == null ? 11 : 8.2,
          height: 1.05,
          fontWeight: player == null ? FontWeight.w500 : FontWeight.w700,
          color: player == null ? AppColors.textDim : (held ? AppColors.accent : AppColors.text),
        ),
      ),
    );

    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => _onDropBench(index, details.data),
      builder: (context, candidate, rejected) {
        final hovered = candidate.isNotEmpty;
        final child = player == null
            ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _onBenchTap(index), child: content)
            : Draggable<String>(
                data: player.id,
                feedback: Material(color: Colors.transparent, child: _benchDragFeedback(player.shortName)),
                childWhenDragging: Opacity(opacity: 0.3, child: content),
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _onBenchTap(index), child: content),
              );
        return AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            boxShadow: hovered
                ? [BoxShadow(color: AppColors.accent.withValues(alpha: 0.5), blurRadius: 8, spreadRadius: 1)]
                : null,
          ),
          child: child,
        );
      },
    );
  }

  Widget _benchDragFeedback(String name) {
    return Container(
      width: 56,
      height: 30,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)],
      ),
      child: Text(
        _shortName(name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.onAccent),
      ),
    );
  }
}

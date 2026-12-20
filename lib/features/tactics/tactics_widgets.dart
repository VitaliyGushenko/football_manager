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

  Widget _layerChip(String label, bool active, VoidCallback onTap, {bool large = false}) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: large ? 8 : 6, vertical: large ? 4 : 2),
        decoration: BoxDecoration(
          color: active ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: large ? 10 : 8.2,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildPitchPanel() {
    final phone = _phone;
    final landscapePhone = _phoneLandscape;
    final benchCount = _bench.whereType<String>().length;
    final held = _playerById(_heldPlayerId);
    final board = TacticalBoardData.buildFromLineup(
      data: widget.data,
      state: _career,
      plan: _draftPlan(),
      lineup: _lineup,
    );
    final compareIndex = _compareFirstId == null ? -1 : _lineup.indexOf(_compareFirstId!);
    Widget pitch({required double width, required double height}) => TacticalBoardPitch(
          data: board,
          onSlotTap: _onSlotTap,
          onDropOnSlot: _onDropSlot,
          heldPlayerId: _heldPlayerId,
          selectedSlotIndex: compareIndex >= 0 ? compareIndex : null,
          showArrows: _showArrows,
          showLinks: _showLinks,
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final largeHeader = phone && !landscapePhone;
        final compareFirst = _playerById(_compareFirstId);
        final header = SizedBox(
          height: largeHeader ? 24 : (landscapePhone ? 20 : 18),
          child: compareFirst != null
              ? _compareModeHeader(compareFirst, largeHeader)
              : (held != null
                  ? _selectedPlayerHeader(held, largeHeader)
                  : Row(
                      children: [
                        Text(
                          landscapePhone ? ArbStrings.ui_1276 : ArbStrings.ui_336,
                          style: TextStyle(
                            fontSize: largeHeader ? 10.5 : 8.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: AppColors.accent,
                          ),
                        ),
                        SizedBox(width: largeHeader ? 8 : 6),
                        _layerChip(
                          ArbStrings.ui_337,
                          _showArrows,
                          () => _rebuild(() => _showArrows = !_showArrows),
                          large: largeHeader,
                        ),
                        SizedBox(width: largeHeader ? 6 : 4),
                        _layerChip(
                          ArbStrings.ui_338,
                          _showLinks,
                          () => _rebuild(() => _showLinks = !_showLinks),
                          large: largeHeader,
                        ),
                        const Spacer(),
                        Flexible(
                          child: Text(
                            ArbStrings.ui_1003(((board.averageCohesion * 100).round())),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: largeHeader ? 10.5 : 8.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.teal,
                            ),
                          ),
                        ),
                      ],
                    )),
        );
        final panelPadding = phone
            ? EdgeInsets.fromLTRB(4, landscapePhone ? 3 : 4, 4, landscapePhone ? 3 : 4)
            : const EdgeInsets.fromLTRB(5, 3, 5, 3);
        final panelDecoration = BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        );
        if (phone && !landscapePhone) {
          // На портретном телефоне поле занимает почти всю доступную высоту на всю ширину,
          // а скамейка выносится в компактную горизонтальную полосу под полем.
          return Container(
            padding: panelPadding,
            decoration: panelDecoration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 2),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, fieldConstraints) {
                      const fieldAspect = 68 / 105;
                      final availWidth = math.max(1.0, fieldConstraints.maxWidth - 4);
                      final availHeight = math.max(1.0, fieldConstraints.maxHeight - 4);
                      final fieldHeight = math.min(availHeight, availWidth / fieldAspect);
                      final fieldWidth = fieldHeight * fieldAspect;
                      return Center(
                        child: SizedBox(
                          width: fieldWidth + 4,
                          height: fieldHeight + 4,
                          child: pitch(width: fieldWidth, height: fieldHeight),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 54,
                  child: _buildBenchStrip(benchCount, held),
                ),
              ],
            ),
          );
        }
        // На узких экранах колонка запаса компактнее, на широких — шире,
        // чтобы имена читались, а поле получало максимум высоты.
        // На ландшафтном телефоне поле рисуется горизонтально (атака вправо):
        // так оно использует всю ширину панели и остаётся крупным.
        final railWidth = phone ? 76.0 : (constraints.maxWidth < 360 ? 72.0 : 92.0);
        const boardGap = 5.0;
        final fieldAspect = landscapePhone ? 105 / 68 : 68 / 105;
        // Учитываем и padding, и рамку контейнера (по 1 px с каждой стороны).
        final innerWidth = math.max(1.0, constraints.maxWidth - (phone ? 10.0 : 12.0));
        final headerHeight = phone ? (landscapePhone ? 20.0 : 24.0) : 18.0;
        final boardAreaHeight = math.max(1.0, constraints.maxHeight - 8.0 - headerHeight - 2.0);
        final maxFieldWidth = math.max(1.0, innerWidth - railWidth - boardGap - 4);
        final fieldHeight = math.min(
          math.max(1.0, boardAreaHeight - 4),
          maxFieldWidth / fieldAspect,
        );
        final fieldWidth = fieldHeight * fieldAspect;
        return Container(
          padding: panelPadding,
          decoration: panelDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const SizedBox(height: 2),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: fieldWidth + 4,
                      height: fieldHeight + 4,
                      child: pitch(width: fieldWidth, height: fieldHeight),
                    ),
                    const SizedBox(width: boardGap),
                    SizedBox(
                      width: railWidth,
                      height: boardAreaHeight,
                      child: _buildBenchRail(benchCount, held, large: landscapePhone),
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

  Widget _compareModeHeader(Player first, bool large) {
    final fontSize = large ? 10.0 : 8.4;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.teal.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.teal.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(Icons.compare_arrows_rounded, size: large ? 13 : 11, color: AppColors.teal),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              ArbStrings.ui_1314((first.shortName)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: AppColors.teal),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            key: const ValueKey('cancel-player-compare'),
            borderRadius: BorderRadius.circular(5),
            onTap: _cancelCompare,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Text(
                ArbStrings.cancel,
                style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectedPlayerHeader(Player held, bool large) {
    final fontSize = large ? 10.0 : 8.2;
    Widget action(String label, Key key, VoidCallback onTap, {Color? color}) {
      return InkWell(
        key: key,
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: large ? 6 : 5, vertical: large ? 3 : 1.5),
          decoration: BoxDecoration(
            color: (color ?? AppColors.accent).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: (color ?? AppColors.accent).withValues(alpha: 0.5)),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: color ?? AppColors.accent),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            held.shortName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: AppColors.accent),
          ),
        ),
        const SizedBox(width: 3),
        action(ArbStrings.ui_1287, const ValueKey('compare-selected-player'), () => _startCompare(held.id)),
        const SizedBox(width: 3),
        action(ArbStrings.ui_1315, const ValueKey('retrain-selected-player'), () => _openRetrainDialog(held.id)),
        const SizedBox(width: 3),
        action(
          ArbStrings.cancel,
          const ValueKey('clear-selected-player'),
          () => _rebuild(() {
            _heldPlayerId = null;
            _message = null;
          }),
          color: AppColors.textMuted,
        ),
      ],
    );
  }

  Widget _buildBenchStrip(int benchCount, Player? held) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 14,
          child: Row(
            children: [
              Text(
                ArbStrings.ui_1083((benchCount)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: held != null
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _rebuild(() {
                          _heldPlayerId = null;
                          _message = null;
                        }),
                        child: Text(
                          '${ArbStrings.ui_1084((held.shortName))} · ${ArbStrings.cancel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.accent,
                          ),
                        ),
                      )
                    : Text(
                        ArbStrings.ui_663,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 9, color: AppColors.textDim),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  SizedBox(width: 58, child: _benchSlot(i, large: true)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBenchRail(int benchCount, Player? held, {bool large = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ArbStrings.ui_1083((benchCount)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: large ? 8.5 : 7.8,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 1),
        SizedBox(
          height: large ? 12 : 11,
          child: Text(
            held != null ? ArbStrings.ui_1084((held.shortName)) : ArbStrings.ui_663,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: large ? 8 : 7.2,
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
                Expanded(child: _benchSlot(i, large: large)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _benchSlot(int index, {bool large = false}) {
    final id = _bench[index];
    final player = _playerById(id);
    final held = player != null && _heldPlayerId == player.id;
    final comparing = player != null && _compareFirstId == player.id;
    final highlight = held || comparing;
    final highlightColor = comparing ? AppColors.teal : AppColors.accent;
    final label = player == null ? '+' : _shortName(player.shortName);

    Widget content = Container(
      key: ValueKey('bench-slot-$index'),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: large ? 4 : 2),
      decoration: BoxDecoration(
        color: highlight
            ? highlightColor.withValues(alpha: 0.18)
            : (player == null ? AppColors.surfaceHigh.withValues(alpha: 0.5) : AppColors.surfaceHigh),
        borderRadius: BorderRadius.circular(large ? 9 : 7),
        border: Border.all(
          color: highlight ? highlightColor.withValues(alpha: 0.8) : AppColors.border,
          width: highlight ? 1.4 : 1,
        ),
      ),
      child: Text(
        label,
        maxLines: large ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: player == null ? (large ? 14 : 11) : (large ? 10.5 : 8.2),
          height: 1.05,
          fontWeight: player == null ? FontWeight.w500 : FontWeight.w700,
          color: player == null ? AppColors.textDim : (highlight ? highlightColor : AppColors.text),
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
            : LongPressDraggable<String>(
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

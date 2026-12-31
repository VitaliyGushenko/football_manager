import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'match_flow_controller.dart';
import '../../l10n/arb_consts.dart';

/// Оверлей ручного управления персонажем: виртуальный джойстик слева и две
/// кнопки справа (Пас/Попросить пас, Удар/Отбор). Поверх рендера, в повторе
/// и мини-повторе не используется.
class PlayerMatchControls extends StatefulWidget {
  const PlayerMatchControls({
    super.key,
    required this.controller,
    this.enabled = true,
    this.disabledMessage,
    this.onSkipToEntry,
    this.onFinishMatch,
    this.onWatch,
  });

  final MatchFlowController controller;
  final bool enabled;
  final String? disabledMessage;
  final VoidCallback? onSkipToEntry;
  final VoidCallback? onFinishMatch;
  final VoidCallback? onWatch;

  @override
  State<PlayerMatchControls> createState() => _PlayerMatchControlsState();
}

class _PlayerMatchControlsState extends State<PlayerMatchControls> {
  int? _joyPointer;
  double _moveX = 0;
  double _moveY = 0;
  Offset _knob = Offset.zero;
  final Set<int> _pressedButtons = <int>{};
  String? _pressedAction;

  @override
  void didUpdateWidget(covariant PlayerMatchControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) {
      _releaseAll(clearSession: true);
    }
  }

  void _releaseAll({bool clearSession = false}) {
    _joyPointer = null;
    _moveX = 0;
    _moveY = 0;
    _knob = Offset.zero;
    _pressedButtons.clear();
    _pressedAction = null;
    if (clearSession) {
      widget.controller.clearManualInput();
    } else {
      widget.controller.setManualInput(const PlayerMatchInput());
    }
  }

  void _updateJoystick(Offset local, Size box) {
    final center = Offset(box.width / 2, box.height / 2);
    final baseRadius = math.min(box.width, box.height) / 2;
    final maxRadius = math.max(1.0, baseRadius * 0.62);
    var delta = local - center;
    final dist = delta.distance;
    if (dist > maxRadius) {
      delta = delta / dist * maxRadius;
    }
    final nx = delta.dx / maxRadius;
    final ny = delta.dy / maxRadius;
    // Мёртвую зону и интенсивность применяет симуляция — не дублируем её тут.
    setState(() {
      _knob = delta;
      _moveX = nx;
      _moveY = ny;
    });
    final shootHeld = _pressedAction == 'shoot';
    widget.controller.setManualInput(
      PlayerMatchInput(
        moveX: nx,
        moveY: ny,
        tackleHold: shootHeld,
        shootHold: shootHeld,
      ),
    );
  }

  void _pressButton(String action, int pointer) {
    if (!widget.enabled) return;
    setState(() {
      _pressedButtons.add(pointer);
      _pressedAction = action;
    });
    final shootHeld = action == 'shoot';
    widget.controller.setManualInput(
      PlayerMatchInput(
        moveX: _moveX,
        moveY: _moveY,
        // Объединённая кнопка: при владении сработает pass, без мяча — callForPass.
        pass: action == 'passCall',
        shoot: shootHeld,
        callForPass: action == 'passCall',
        tackleHold: shootHeld,
        shootHold: shootHeld,
      ),
    );
  }

  void _releaseButton(int pointer) {
    if (!_pressedButtons.remove(pointer)) return;
    setState(() {
      if (_pressedButtons.isEmpty) _pressedAction = null;
    });
    final shootHeld = _pressedAction == 'shoot';
    widget.controller.setManualInput(
      PlayerMatchInput(
        moveX: _moveX,
        moveY: _moveY,
        tackleHold: shootHeld,
        shootHold: shootHeld,
      ),
    );
  }

  String _playerStateMessage(MatchFlowController c) {
    if (c.phase == MatchPhase.finished) return ArbStrings.playerMatchSeasonOver;
    if (!c.manualPlayerOnPitch && c.manualPlayerAppeared) {
      return switch (c.manualPlayerExitReason) {
        'red' => ArbStrings.playerMatchRedCard,
        'injured' => ArbStrings.playerMatchInjured,
        'substituted' => ArbStrings.playerMatchSubbedOff,
        _ => ArbStrings.playerMatchSubbedOff,
      };
    }
    if (!c.manualPlayerOnPitch && c.manualPlayerOnBench) {
      return ArbStrings.playerMatchBenchWaiting;
    }
    if (!c.manualPlayerOnPitch && !c.manualPlayerAppeared) {
      return ArbStrings.playerMatchOutOfSquad;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final snap = c.snapshot;
        final isHome = c.userIsHome;
        final players = isHome ? snap.homePlayers : snap.awayPlayers;
        final playerId = c.career.careerPlayerId;
        MatchPlayerInfo? me;
        for (final p in players) {
          if (p.playerId == playerId) {
            me = p;
            break;
          }
        }
        final onPitch = c.manualPlayerOnPitch;
        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 520 ||
                constraints.maxWidth < 520;
            final base = compact
                ? (constraints.maxWidth < 360 ? 108.0 : 124.0)
                : 146.0;
            final knob = compact ? (base < 124 ? 48.0 : 54.0) : 64.0;
            final joyLeft = compact
                ? (constraints.maxWidth < 360 ? 14.0 : 20.0)
                : 32.0;
            final joyBottom = compact
                ? (constraints.maxWidth < 360 ? 18.0 : 24.0)
                : 36.0;
            final controlsRight = compact ? 6.0 : 12.0;
            final controlsBottom = compact ? 6.0 : 10.0;
            final zoneGap = compact ? 6.0 : 10.0;
            final arcGap = compact ? 12.0 : 18.0;
            final joyCaptureExtent = base * 1.45;
            // Кнопки на общей дуге вокруг нижнего правого угла (ось большого
            // пальца): «Удар/Отбор» ниже-левее, «Пас/Попросить пас» выше-правее.
            const lowerAngle = 32 * math.pi / 180;
            const upperAngle = 66 * math.pi / 180;
            final arcCosLower = math.cos(lowerAngle);
            final arcSinLower = math.sin(lowerAngle);
            final arcCosUpper = math.cos(upperAngle);
            final arcSinUpper = math.sin(upperAngle);
            final arcRadiusK = 1 / (2 * math.sin((upperAngle - lowerAngle) / 2));
            final widthK = arcRadiusK * arcCosLower;
            final heightK = arcRadiusK * arcSinUpper;
            var button = compact ? 76.0 : 86.0;
            final availableWidth = constraints.maxWidth -
                joyLeft -
                joyCaptureExtent -
                controlsRight -
                zoneGap;
            if (availableWidth > 0) {
              final maxByWidth =
                  (availableWidth - arcGap * widthK) / (widthK + 0.5);
              if (button > maxByWidth) {
                button = math.max(48.0, maxByWidth);
              }
            }
            final topSafety = compact ? 6.0 : 8.0;
            final maxByHeight = (constraints.maxHeight -
                    controlsBottom -
                    topSafety -
                    arcGap * heightK) /
                (heightK + 0.5);
            if (button > maxByHeight) {
              button = math.max(48.0, maxByHeight);
            }
            final arcRadius = (button + arcGap) * arcRadiusK;
            final clusterWidth = arcRadius * arcCosLower + button / 2;
            final clusterHeight = arcRadius * arcSinUpper + button / 2;
            final shootRight = arcRadius * arcCosLower - button / 2;
            final shootBottom = arcRadius * arcSinLower - button / 2;
            final passRight = arcRadius * arcCosUpper - button / 2;
            final passBottom = arcRadius * arcSinUpper - button / 2;
            final active = widget.enabled && onPitch;
            final message = widget.disabledMessage ?? _playerStateMessage(c);
            final owner = c.manualPlayerIsOwner;
            final callCooldown = c.manualCallCooldownRemaining;
            final callOnCooldown = callCooldown > 0.05;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (message.isNotEmpty)
                  Positioned(
                    left: 8,
                    right: 8,
                    top: compact ? 42 : 48,
                    child: Center(
                      child: Container(
                        key: const ValueKey('player-match-state-banner'),
                        constraints: const BoxConstraints(maxWidth: 360),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              message,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            if (!onPitch &&
                                c.manualPlayerOnBench &&
                                c.phase != MatchPhase.finished &&
                                widget.onSkipToEntry != null) ...[
                              const SizedBox(height: 6),
                              OutlinedButton(
                                key: const ValueKey('player-match-skip-to-entry'),
                                onPressed: widget.onSkipToEntry,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white38),
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  minimumSize: const Size(0, 30),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text(
                                  ArbStrings.playerMatchSkipToEntry,
                                  style: TextStyle(fontSize: 10.5),
                                ),
                              ),
                            ],
                            if (!onPitch &&
                                !c.manualPlayerOnBench &&
                                c.phase != MatchPhase.finished) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (widget.onWatch != null)
                                    OutlinedButton(
                                      key: const ValueKey('player-match-watch'),
                                      onPressed: widget.onWatch,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(color: Colors.white38),
                                        padding: const EdgeInsets.symmetric(horizontal: 10),
                                        minimumSize: const Size(0, 30),
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      child: const Text(
                                        ArbStrings.playerMatchWatch,
                                        style: TextStyle(fontSize: 10.5),
                                      ),
                                    ),
                                  if (widget.onFinishMatch != null)
                                    FilledButton(
                                      key: const ValueKey('player-match-finish'),
                                      onPressed: widget.onFinishMatch,
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10),
                                        minimumSize: const Size(0, 30),
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      child: const Text(
                                        ArbStrings.playerMatchFinish,
                                        style: TextStyle(fontSize: 10.5),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 8,
                  child: IgnorePointer(
                    child: Center(
                    child: Container(
                      key: const ValueKey('player-match-hud'),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            me == null
                                ? ''
                                : '${me.squadNumber ?? '—'} · ${me.shortName} · ${positionLabel(me.slot)}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          if (me != null) ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 46,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: (me.energy / 100).clamp(0.0, 1.0),
                                  minHeight: 5,
                                  backgroundColor: Colors.white24,
                                  color: me.energy >= 60
                                      ? AppColors.accent
                                      : (me.energy >= 30 ? AppColors.warning : AppColors.danger),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ),
                  ),
                ),
                // Джойстик.
                if (onPitch)
                  Positioned(
                    left: joyLeft,
                    bottom: joyBottom,
                    child: Opacity(
                      opacity: active ? 1.0 : 0.45,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final capture = Size(joyCaptureExtent, joyCaptureExtent);
                          return Listener(
                            key: const ValueKey('player-control-joystick'),
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (event) {
                              if (!active || _joyPointer != null) return;
                              setState(() => _joyPointer = event.pointer);
                              _updateJoystick(event.localPosition, capture);
                            },
                            onPointerMove: (event) {
                              if (!active || _joyPointer != event.pointer) return;
                              _updateJoystick(event.localPosition, capture);
                            },
                            onPointerUp: (event) {
                              if (_joyPointer != event.pointer) return;
                              setState(() {
                                _joyPointer = null;
                                _knob = Offset.zero;
                                _moveX = 0;
                                _moveY = 0;
                              });
                              final shootHeld = _pressedAction == 'shoot';
                              widget.controller.setManualInput(
                                PlayerMatchInput(
                                  tackleHold: shootHeld,
                                  shootHold: shootHeld,
                                ),
                              );
                            },
                            onPointerCancel: (event) {
                              if (_joyPointer != event.pointer) return;
                              setState(() {
                                _joyPointer = null;
                                _knob = Offset.zero;
                                _moveX = 0;
                                _moveY = 0;
                              });
                              final shootHeld = _pressedAction == 'shoot';
                              widget.controller.setManualInput(
                                PlayerMatchInput(
                                  tackleHold: shootHeld,
                                  shootHold: shootHeld,
                                ),
                              );
                            },
                            child: SizedBox(
                              width: capture.width,
                              height: capture.height,
                              child: Center(
                                child: SizedBox(
                                  width: base,
                                  height: base,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.black.withValues(alpha: 0.32),
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.45),
                                            width: 1.6,
                                          ),
                                        ),
                                      ),
                                      Transform.translate(
                                        offset: Offset(
                                          _knob.dx.clamp(-base * 0.31, base * 0.31),
                                          _knob.dy.clamp(-base * 0.31, base * 0.31),
                                        ),
                                        child: Container(
                                          width: knob,
                                          height: knob,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: active
                                                ? AppColors.accent.withValues(alpha: 0.88)
                                                : Colors.white.withValues(alpha: 0.5),
                                            border: Border.all(color: Colors.white70, width: 1.4),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                // Кнопки действий.
                if (onPitch)
                  Positioned(
                    right: controlsRight,
                    bottom: controlsBottom,
                    child: Opacity(
                      opacity: active ? 1.0 : 0.45,
                      child: SizedBox(
                        width: clusterWidth,
                        height: clusterHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              right: shootRight,
                              bottom: shootBottom,
                              child: ValueListenableBuilder<ManualShotAim?>(
                                valueListenable:
                                    widget.controller.manualShotAimListenable,
                                builder: (context, aim, _) {
                                  return _ActionButton(
                                    key: const ValueKey('player-control-shoot'),
                                    label: owner
                                        ? ArbStrings.playerMatchControlShoot
                                        : ArbStrings.playerMatchControlTackle,
                                    icon: owner
                                        ? Icons.sports_soccer_rounded
                                        : Icons.front_hand_rounded,
                                    size: button,
                                    pressed: _pressedAction == 'shoot',
                                    enabled: active,
                                    highlight: owner || aim != null,
                                    charge: aim != null && aim.charging
                                        ? aim.power
                                        : null,
                                    onDown: (pointer) =>
                                        _pressButton('shoot', pointer),
                                    onUp: _releaseButton,
                                  );
                                },
                              ),
                            ),
                            Positioned(
                              right: passRight,
                              bottom: passBottom,
                              child: _ActionButton(
                                key: const ValueKey('player-control-pass'),
                                label: owner
                                    ? ArbStrings.playerMatchControlPass
                                    : (callOnCooldown
                                          ? callCooldown.toStringAsFixed(1)
                                          : ArbStrings.playerMatchControlCall),
                                icon: owner
                                    ? Icons.swap_horiz_rounded
                                    : Icons.campaign_rounded,
                                size: button,
                                pressed: _pressedAction == 'passCall',
                                enabled: active && (owner || !callOnCooldown),
                                onDown: (pointer) => _pressButton('passCall', pointer),
                                onUp: _releaseButton,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.size,
    required this.pressed,
    required this.enabled,
    required this.onDown,
    required this.onUp,
    this.highlight = false,
    this.charge,
  });

  final String label;
  final IconData icon;
  final double size;
  final bool pressed;
  final bool enabled;
  final bool highlight;

  /// Заряд силы 0..1 во время удержания второго нажатия удара.
  final double? charge;
  final void Function(int pointer) onDown;
  final void Function(int pointer) onUp;

  @override
  Widget build(BuildContext context) {
    final bg = pressed
        ? AppColors.accent
        : (highlight
            ? AppColors.accent.withValues(alpha: 0.30)
            : Colors.black.withValues(alpha: 0.46));
    return ClipOval(
      child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (!enabled) return;
        onDown(event.pointer);
      },
      onPointerUp: (event) => onUp(event.pointer),
      onPointerCancel: (event) => onUp(event.pointer),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bg,
                border: Border.all(
                  color: enabled
                      ? Colors.white.withValues(alpha: 0.62)
                      : Colors.white.withValues(alpha: 0.22),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: size * 0.36,
                    color: Colors.white.withValues(alpha: enabled ? 1.0 : 0.5),
                  ),
                  const SizedBox(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: size < 60 ? 8.0 : 9.5,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                        color: Colors.white.withValues(alpha: enabled ? 1.0 : 0.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (charge != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: CircularProgressIndicator(
                      value: charge!.clamp(0.0, 1.0).toDouble(),
                      strokeWidth: 4,
                      backgroundColor: Colors.white24,
                      color: AppColors.accent,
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

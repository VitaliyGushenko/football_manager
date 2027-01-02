import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../../services/audio/audio_service.dart';
import '../../../services/haptics.dart';
import '../../theme.dart';
import 'cutscene_script.dart';
import '../../../l10n/arb_consts.dart';

/// Показывает кат-сцену поверх текущего экрана и ждёт, пока она завершится
/// (или будет пропущена). Возвращает `true`, если сцена была показана.
Future<bool> showCutscene(
  BuildContext context, {
  required CutsceneCue cue,
  required CutsceneScript script,
  required bool reduceMotion,
  bool playAudio = true,
}) async {
  if (script.shots.isEmpty) return false;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: script.title,
    barrierColor: Colors.black,
    transitionDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, _, _) => CutsceneHost(
      cue: cue,
      script: script,
      reduceMotion: reduceMotion,
      playAudio: playAudio,
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (reduceMotion) return child;
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    },
  );
  return true;
}

/// Хост кат-сцены: один `AnimationController` на всю сцену, шоты идут по
/// длительностям; тап — следующий шот, «Пропустить» — сразу к закрытию.
/// При `reduceMotion` показывается статичная афиша без таймера.
class CutsceneHost extends StatefulWidget {
  const CutsceneHost({
    super.key,
    required this.cue,
    required this.script,
    required this.reduceMotion,
    this.playAudio = true,
  });

  final CutsceneCue cue;
  final CutsceneScript script;
  final bool reduceMotion;
  final bool playAudio;

  @override
  State<CutsceneHost> createState() => _CutsceneHostState();
}

class _CutsceneHostState extends State<CutsceneHost> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  late List<int> _startsMs;
  late int _totalMs;
  int _shotIndex = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    final script = widget.script;
    _startsMs = [for (var i = 0; i < script.shots.length; i++) script.startMsOf(i)];
    _totalMs = math.max(1, script.totalDuration.inMilliseconds);
    if (widget.reduceMotion) {
      _shotIndex = script.shots.length - 1;
      return;
    }
    _controller = AnimationController(vsync: this, duration: script.totalDuration)
      ..addListener(_onTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _triggerShot(0);
    });
    _controller!.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || _closing) return;
    final elapsed = (controller.value * _totalMs).round();
    var index = 0;
    for (var i = 0; i < _startsMs.length; i++) {
      if (elapsed >= _startsMs[i]) index = i;
    }
    if (index != _shotIndex) {
      setState(() => _shotIndex = index);
      _triggerShot(index);
    } else {
      setState(() {});
    }
  }

  void _triggerShot(int index) {
    if (!widget.playAudio || widget.reduceMotion) return;
    if (index < 0 || index >= widget.script.shots.length) return;
    final shot = widget.script.shots[index];
    final sfx = shot.sfx;
    if (sfx != null && sfx.isNotEmpty) {
      AudioService.instance.playSfx(sfx);
    }
    switch (shot.haptic) {
      case 'selection':
        HapticsService.instance.selection();
      case 'light':
        HapticsService.instance.light();
      case 'medium':
        HapticsService.instance.medium();
      case 'heavy':
        HapticsService.instance.heavy();
    }
  }

  void _next() {
    final controller = _controller;
    if (controller == null || widget.reduceMotion) {
      _finish();
      return;
    }
    final next = _shotIndex + 1;
    if (next >= widget.script.shots.length) {
      _finish();
      return;
    }
    controller.value = _startsMs[next] / _totalMs;
  }

  void _finish() {
    if (_closing) return;
    _closing = true;
    _controller?.stop();
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final script = widget.script;
    final reduce = widget.reduceMotion;
    final index = _shotIndex.clamp(0, script.shots.length - 1);
    final shot = script.shots[index];

    double local;
    if (reduce || _controller == null) {
      local = 1;
    } else {
      final elapsed = _controller!.value * _totalMs;
      final start = _startsMs[index];
      final end = index + 1 < _startsMs.length ? _startsMs[index + 1] : _totalMs;
      local = ((elapsed - start) / math.max(1, end - start)).clamp(0.0, 1.0).toDouble();
    }
    final frame = CutsceneFrame(
      cue: widget.cue,
      local: local,
      shotIndex: index,
      shotCount: script.shots.length,
    );

    return Material(
      color: Colors.black,
      child: Semantics(
        label: script.captionOrTitle(shot),
        child: GestureDetector(
          key: const ValueKey('cutscene-tap-area'),
          behavior: HitTestBehavior.opaque,
          onTap: reduce ? _finish : _next,
          child: Stack(
            fit: StackFit.expand,
            children: [
              KeyedSubtree(
                key: ValueKey('cutscene-shot-${script.sceneId}-$index'),
                child: SizedBox.expand(child: shot.builder(context, frame)),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            script.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                              color: Color(0xCCFFFFFF),
                            ),
                          ),
                        ),
                        if (!reduce && script.skippable)
                          TextButton(
                            key: const ValueKey('cutscene-skip'),
                            onPressed: _finish,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: Colors.black.withValues(alpha: 0.45),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              minimumSize: const Size(44, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                            child: const Text(ArbStrings.cutsceneSkip),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!reduce && script.shots.length > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Row(
                        children: [
                          for (var i = 0; i < script.shots.length; i++)
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                height: 3,
                                decoration: BoxDecoration(
                                  color: i <= index ? Colors.white : Colors.white24,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (reduce)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Center(
                        child: FilledButton.icon(
                          key: const ValueKey('cutscene-continue'),
                          onPressed: _finish,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                            minimumSize: const Size(44, 38),
                          ),
                          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                          label: const Text(ArbStrings.cutsceneContinue),
                        ),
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

extension on CutsceneScript {
  String captionOrTitle(CutsceneShot shot) {
    if (shot.caption.isNotEmpty) return shot.caption;
    return title;
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../features/common/widgets.dart';
import '../features/start/main_menu_screen.dart';
import '../l10n/arb_consts.dart';
import '../l10n/l10n.dart';
import '../services/audio/audio_service.dart';
import '../services/data/dataset_loader.dart';
import '../services/save/save_repository.dart';
import 'accessibility.dart';
import 'theme.dart';
import 'theme_controller.dart';
import 'ui/motion_kit.dart';

typedef DatasetLoaderFn = Future<GameData> Function();

class CoachCareerApp extends StatefulWidget {
  const CoachCareerApp({super.key, this.loader, this.repository});

  /// Для тестов и превью можно подменить загрузчик данных и хранилище сейвов.
  final DatasetLoaderFn? loader;
  final SaveRepository? repository;

  @override
  State<CoachCareerApp> createState() => _CoachCareerAppState();
}

class _CoachCareerAppState extends State<CoachCareerApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppThemeController.instance.addListener(_onThemeChanged);
    MotionController.instance.addListener(_onThemeChanged);
    MotionController.instance.load();
    _applySystemUi();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppThemeController.instance.removeListener(_onThemeChanged);
    MotionController.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _applySystemUi();
      AudioService.instance.resumeMusic();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      AudioService.instance.pauseMusic();
    }
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    AppThemeController.instance.onBrightnessChanged(
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
  }

  void _onThemeChanged() {
    _applySystemUi();
    if (mounted) setState(() {});
  }

  void _applySystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setSystemUIOverlayStyle(buildSystemUiOverlayStyle());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildAppTheme(),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MotionScope(
          controller: MotionController.instance,
          child: MediaQuery(
            data: media.copyWith(
              textScaler: AppAccessibility.wrapTextScaler(media.textScaler),
              disableAnimations: media.disableAnimations || MotionController.instance.reduceMotion,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: DatasetGate(loader: widget.loader, repository: widget.repository),
    );
  }
}

class DatasetGate extends StatefulWidget {
  const DatasetGate({super.key, this.loader, this.repository});

  final DatasetLoaderFn? loader;
  final SaveRepository? repository;

  @override
  State<DatasetGate> createState() => _DatasetGateState();
}

class _DatasetGateState extends State<DatasetGate> {
  late Future<GameData> _future;

  DatasetLoaderFn get _loader => widget.loader ?? DatasetLoader.load;

  @override
  void initState() {
    super.initState();
    _future = _loader();
  }

  void _retry() {
    setState(() {
      _future = _loader();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _LoadingScreen();
        }
        if (snapshot.hasError) {
          return _ErrorScreen(
            message: snapshot.error.toString(),
            onRetry: _retry,
          );
        }
        return MainMenuScreen(data: snapshot.data!, repository: widget.repository);
      },
    );
  }
}

class _LoadingScreen extends StatefulWidget {
  const _LoadingScreen();

  @override
  State<_LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<_LoadingScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _stageTimer;
  int _stage = 0;
  bool _playing = false;

  static const int _stageCount = 3;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: MotionTokens.scene);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_playing) return;
    _playing = true;
    final reduce = MotionScope.reduceMotionOf(context);
    if (reduce) {
      _controller.value = 1;
      _stage = _stageCount;
      return;
    }
    _controller.forward(from: 0);
    _stageTimer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (!mounted) return;
      if (_stage >= _stageCount) {
        _stageTimer?.cancel();
        return;
      }
      setState(() => _stage++);
    });
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        showPitch: false,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 520;
              return Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) => CustomPaint(
                        painter: _BroadcastLoadPainter(
                          progress: _controller.value,
                          accent: AppColors.accent,
                          isLight: AppColors.isLight,
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: _controller,
                              builder: (context, child) {
                                final t = Choreography.slice(
                                  _controller.value,
                                  0.15,
                                  0.55,
                                  curve: MotionTokens.overshoot,
                                );
                                final glow = Choreography.slice(
                                  _controller.value,
                                  0.45,
                                  1.0,
                                  curve: Curves.easeInOut,
                                );
                                return Opacity(
                                  opacity: t.clamp(0.0, 1.0),
                                  child: Transform.scale(
                                    scale: 0.72 + 0.28 * t,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: AppShadows.glow(null, 0.12 + 0.22 * glow),
                                      ),
                                      child: child,
                                    ),
                                  ),
                                );
                              },
                              child: AppLogoMark(size: compact ? 64 : 82),
                            ),
                            SizedBox(height: compact ? 8 : 14),
                            Text(
                              'COACH CAREER',
                              style: AppTypography.display.copyWith(
                                fontSize: compact ? 22 : 28,
                                letterSpacing: 1.6,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: AppColors.danger,
                                    shape: BoxShape.circle,
                                    boxShadow: AppShadows.glow(AppColors.danger, 0.5),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  ArbStrings.liveBroadcast,
                                  style: AppTypography.caption(
                                    size: compact ? 9.5 : 10.5,
                                    color: AppColors.danger,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    context.l10n.loadingSeason,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(size: compact ? 11 : 12, color: AppColors.textMuted),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: compact ? 12 : 18),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                minHeight: 4,
                                backgroundColor: AppColors.surfaceHigher,
                                color: AppColors.accent,
                              ),
                            ),
                            if (!compact) ...[
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _loadStage(0, ArbStrings.loadingStageSquads),
                                  _loadStage(1, ArbStrings.loadingStageCalendar),
                                  _loadStage(2, ArbStrings.loadingStageLeagues),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _loadStage(int index, String label) {
    final done = _stage > index;
    final active = _stage == index;
    final reduce = MotionScope.reduceMotionOf(context);
    final color = done ? AppColors.accent : (active ? AppColors.teal : AppColors.textDim);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: reduce ? Duration.zero : MotionTokens.normal,
            width: 15,
            height: 15,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: done ? 0.22 : 0.10),
              border: Border.all(color: color.withValues(alpha: 0.6)),
            ),
            child: Icon(
              done ? Icons.check_rounded : (active ? Icons.more_horiz_rounded : Icons.circle_outlined),
              size: 10,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTypography.caption(
              size: 9.5,
              color: color,
              weight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Живой задник загрузки: стадион, четыре прожектора по очереди,
/// прорисовка линий поля и детерминированные искры.
class _BroadcastLoadPainter extends CustomPainter {
  const _BroadcastLoadPainter({
    required this.progress,
    required this.accent,
    required this.isLight,
  });

  final double progress;
  final Color accent;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizon = h * 0.62;

    // Силуэт трибун.
    final stand = Paint()..color = (isLight ? Colors.black : Colors.white).withValues(alpha: isLight ? 0.05 : 0.035);
    final standPath = Path()
      ..moveTo(0, horizon)
      ..lineTo(w * 0.12, horizon - h * 0.10)
      ..lineTo(w * 0.88, horizon - h * 0.10)
      ..lineTo(w, horizon)
      ..close();
    canvas.drawPath(standPath, stand);

    // Четыре прожектора загораются по очереди.
    final beamColors = [accent, accent, AppColors.teal, AppColors.info];
    for (var i = 0; i < 4; i++) {
      final order = i * 0.12;
      final t = ((progress - order) / 0.34).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final eased = Curves.easeOut.transform(t);
      final origin = Offset(w * (0.12 + i * 0.25), h * 0.06);
      final spread = w * 0.16;
      final end = horizon + h * 0.10;
      final beam = Path()
        ..moveTo(origin.dx - 2, origin.dy)
        ..lineTo(origin.dx + 2, origin.dy)
        ..lineTo(origin.dx + spread, end)
        ..lineTo(origin.dx - spread * 0.4, end)
        ..close();
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            beamColors[i].withValues(alpha: (isLight ? 0.10 : 0.16) * eased),
            beamColors[i].withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(origin.dx - spread, origin.dy, spread * 2, end - origin.dy));
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.rotate((i - 1.5) * 0.22 * eased);
      canvas.translate(-origin.dx, -origin.dy);
      canvas.drawPath(beam, paint);
      canvas.restore();
      canvas.drawCircle(origin, 3, Paint()..color = beamColors[i].withValues(alpha: 0.6 * eased));
    }

    // Разметка поля прорисовывается через PathMetric.
    final line = Paint()
      ..color = accent.withValues(alpha: isLight ? 0.10 : 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final field = Path()
      ..moveTo(0, horizon)
      ..lineTo(w, horizon)
      ..moveTo(w * 0.5, horizon)
      ..lineTo(w * 0.5, h)
      ..addOval(Rect.fromCircle(center: Offset(w * 0.5, horizon + (h - horizon) * 0.42), radius: w * 0.16))
      ..addRect(Rect.fromLTWH(w * 0.02, horizon + 14, w * 0.22, h * 0.28))
      ..addRect(Rect.fromLTWH(w * 0.76, horizon + 14, w * 0.22, h * 0.28));
    final drawT = Choreography.slice(progress, 0.1, 0.75, curve: MotionTokens.enter);
    for (final metric in field.computeMetrics()) {
      final drawn = metric.extractPath(0, metric.length * drawT);
      canvas.drawPath(drawn, line);
    }

    // Детерминированные пылинки/искры (без случайного мерцания).
    final spark = Paint()..color = accent.withValues(alpha: isLight ? 0.10 : 0.18);
    for (var i = 0; i < 18; i++) {
      final fx = ((i * 37) % 100) / 100 * w;
      final fy = h * 0.18 + ((i * 53) % 70) / 100 * (horizon - h * 0.18);
      final twinkle = (progress * 1.4 - (i % 5) * 0.09).clamp(0.0, 1.0);
      canvas.drawCircle(Offset(fx, fy), 1.0 + (i % 3) * 0.4, spark..color = accent.withValues(alpha: (isLight ? 0.08 : 0.16) * twinkle));
    }
  }

  @override
  bool shouldRepaint(covariant _BroadcastLoadPainter old) =>
      old.progress != progress || old.accent != accent || old.isLight != isLight;
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Panel(
                variant: PanelVariant.hero,
                padding: const EdgeInsets.all(20),
                tint: AppColors.danger,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: EmptyStateIllustration(icon: Icons.error_outline_rounded),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.l10n.loadErrorTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.title(size: 17, color: AppColors.text),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(size: 11.5, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(context.l10n.retry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

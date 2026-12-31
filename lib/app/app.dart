import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../features/common/widgets.dart';
import '../features/start/main_menu_screen.dart';
import '../l10n/l10n.dart';
import '../services/audio/audio_service.dart';
import '../services/data/dataset_loader.dart';
import '../services/save/save_repository.dart';
import 'accessibility.dart';
import 'theme.dart';
import 'theme_controller.dart';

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

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _controller.stop();
      _controller.value = 0.6;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 520;
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StadiumIllustration(height: compact ? 104 : 168, showTrophy: true),
                        SizedBox(height: compact ? 12 : 20),
                        AnimatedBuilder(
                          animation: _controller,
                          builder: (context, child) {
                            final t = Curves.easeInOut.transform(_controller.value);
                            return Transform.scale(
                              scale: 0.97 + t * 0.05,
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: AppShadows.glow(null, 0.18 + t * 0.20),
                                ),
                                child: child,
                              ),
                            );
                          },
                          child: AppLogoMark(size: compact ? 54 : 68),
                        ),
                        SizedBox(height: compact ? 8 : 12),
                        Text(
                          'COACH CAREER',
                          style: AppTypography.display.copyWith(
                            fontSize: compact ? 20 : 26,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          context.l10n.loadingSeason,
                          style: AppTypography.body(size: 12, color: AppColors.textMuted),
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
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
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

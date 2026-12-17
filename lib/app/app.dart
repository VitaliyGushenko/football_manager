import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../features/start/start_screen.dart';
import '../services/data/dataset_loader.dart';
import '../services/save/save_repository.dart';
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

class _CoachCareerAppState extends State<CoachCareerApp> {
  @override
  void initState() {
    super.initState();
    AppThemeController.instance.addListener(_onThemeChanged);
    _applySystemUi();
  }

  @override
  void dispose() {
    AppThemeController.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    _applySystemUi();
    if (mounted) setState(() {});
  }

  void _applySystemUi() {
    final iconBrightness = AppColors.isLight ? Brightness.dark : Brightness.light;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
        statusBarIconBrightness: iconBrightness,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Coach Career',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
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
        return StartScreen(data: snapshot.data!, repository: widget.repository);
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                ),
                child: Icon(Icons.sports_soccer, color: AppColors.accent, size: 30),
              ),
              const SizedBox(height: 14),
              const Text(
                'COACH CAREER',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.6),
              ),
              const SizedBox(height: 6),
              Text(
                'Загрузка данных сезона 2025/26…',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent),
              ),
            ],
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
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 38),
                const SizedBox(height: 10),
                const Text(
                  'Не удалось загрузить данные игры',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Повторить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';
import '../../services/update/update_service.dart';
import '../common/widgets.dart';

/// Справочник и глоссарий: объясняют механики игры без внешней документации.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int _tab = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glossary = _glossaryEntries();
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? glossary
        : glossary
            .where((entry) =>
                entry.$1.toLowerCase().contains(query) ||
                entry.$2.toLowerCase().contains(query))
            .toList(growable: false);
    return Scaffold(
      key: const ValueKey('help-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('help-back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: ArbStrings.back,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          ArbStrings.helpTitle,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          ArbStrings.helpSubtitle,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChoiceChip(
                    key: const ValueKey('help-tab-guide'),
                    label: const Text(ArbStrings.guideTitle),
                    selected: _tab == 0,
                    onSelected: (_) => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    key: const ValueKey('help-tab-glossary'),
                    label: const Text(ArbStrings.glossaryTitle),
                    selected: _tab == 1,
                    onSelected: (_) => setState(() => _tab = 1),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_tab == 1) ...[
                TextField(
                  key: const ValueKey('help-search'),
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    hintText: ArbStrings.helpSearchHint,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Expanded(
                child: SingleChildScrollView(
                  child: _tab == 0
                      ? _buildGuide()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final entry in filtered)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Panel(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.$1,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        entry.$2,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuide() {
    final pages = <(String, String)>[
      (ArbStrings.onboardingPage1Title, ArbStrings.onboardingPage1Body),
      (ArbStrings.onboardingPage2Title, ArbStrings.onboardingPage2Body),
      (ArbStrings.onboardingPage3Title, ArbStrings.onboardingPage3Body),
      (ArbStrings.onboardingPage4Title, ArbStrings.onboardingPage4Body),
      (ArbStrings.onboardingPage5Title, ArbStrings.onboardingPage5Body),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < pages.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${pages[i].$1}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pages[i].$2,
                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.35),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  List<(String, String)> _glossaryEntries() {
    final raw = ArbStrings.helpGlossaryBody.split('. ');
    return [
      for (final item in raw)
        if (item.trim().isNotEmpty)
          () {
            final parts = item.split(' — ');
            if (parts.length >= 2) return (parts.first.trim(), parts.sublist(1).join(' — ').trim());
            return ('Coach Career', item.trim());
          }(),
    ];
  }
}

/// Экран «О игре»: версия, датасет, источники, дисклеймер и лицензии.
class AboutScreen extends StatefulWidget {
  const AboutScreen({
    super.key,
    this.datasetVersion,
    this.season,
    this.leagues = 0,
    this.clubs = 0,
    this.players = 0,
  });

  final String? datasetVersion;
  final String? season;
  final int leagues;
  final int clubs;
  final int players;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final UpdateService _service = UpdateService();
  String _version = '…';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final version = await _service.currentVersion();
    if (mounted) setState(() => _version = version.name);
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('about-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('about-back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: ArbStrings.back,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      ArbStrings.aboutTitle,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Coach Career $_version',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ArbStrings.statSeason}: ${widget.season ?? '—'} · '
                              '${ArbStrings.statLeagues}: ${widget.leagues} · '
                              '${ArbStrings.statClubs}: ${widget.clubs} · '
                              '${ArbStrings.statPlayers}: ${widget.players}',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ArbStrings.aboutDatasetLabel}: ${widget.datasetVersion ?? '—'}',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ArbStrings.aboutBody,
                              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.35),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              key: const ValueKey('about-licenses'),
                              onPressed: () => showLicensePage(
                                context: context,
                                applicationName: 'Coach Career',
                                applicationVersion: _version,
                              ),
                              icon: const Icon(Icons.description_outlined, size: 16),
                              label: const Text(ArbStrings.aboutLicensesButton),
                            ),
                          ],
                        ),
                      ),
                    ],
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

/// Небольшое локальное хранилище флагов (первый запуск и т.п.).
class AppFlags {
  const AppFlags._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  static Future<File> _file(String name) async {
    String? base;
    try {
      base = await _channel.invokeMethod<String>('getFilesDir');
    } catch (_) {
      base = null;
    }
    final dir = Directory(base ?? '${Directory.systemTemp.path}${Platform.pathSeparator}coach_career');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  static Future<bool> isOnboardingSeen() async {
    try {
      return (await _file('onboarding_seen')).existsSync();
    } catch (_) {
      return false;
    }
  }

  static Future<void> markOnboardingSeen() async {
    try {
      final file = await _file('onboarding_seen');
      file.writeAsStringSync('1');
    } catch (_) {
      // Флаг не критичен.
    }
  }
}

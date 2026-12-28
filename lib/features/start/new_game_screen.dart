import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/l10n.dart';
import '../../services/save/save_repository.dart';
import '../common/widgets.dart';
import '../player/player_hub_screen.dart';
import 'coach_profile.dart';
import 'globe_view.dart';
import 'start_screen.dart';

import '../../l10n/arb_consts.dart';

class PlayerSetupProfile {
  const PlayerSetupProfile({
    required this.name,
    required this.nationality,
    required this.age,
    required this.position,
    required this.heightCm,
    required this.weightKg,
    required this.preferredFoot,
    required this.archetype,
    this.preferredNumber,
  });

  final String name;
  final Nationality nationality;
  final int age;
  final String position;
  final int heightCm;
  final int weightKg;
  final String preferredFoot;
  final String archetype;
  final int? preferredNumber;
}

/// Экран создания новой карьеры: выбор режима → форма игрока (для режима
/// игрока) → глобус → страна → лига → выбор клуба или подтверждение
/// случайного слабого клуба.
class NewGameScreen extends StatefulWidget {
  const NewGameScreen({
    super.key,
    required this.data,
    required this.repository,
  });

  final GameData data;
  final SaveRepository repository;

  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends State<NewGameScreen> {
  String? _selectedCountry;
  CareerMode? _mode;
  PlayerSetupProfile? _playerProfile;
  int? _careerSeed;
  String _formError = '';

  final TextEditingController _playerName = TextEditingController();
  final TextEditingController _playerHeight = TextEditingController(text: '178');
  final TextEditingController _playerWeight = TextEditingController(text: '72');
  final TextEditingController _playerNumber = TextEditingController();
  String _playerNationality = ArbStrings.ui_561;
  int _playerAge = 18;
  String _playerPosition = 'CM';
  String _playerFoot = 'right';
  String _playerArchetype = 'universal';

  @override
  void dispose() {
    _playerName.dispose();
    _playerHeight.dispose();
    _playerWeight.dispose();
    _playerNumber.dispose();
    super.dispose();
  }

  String _footLabel(String value) => switch (value) {
        'left' => ArbStrings.playerFootLeft,
        'both' => ArbStrings.playerFootBoth,
        _ => ArbStrings.playerFootRight,
      };

  String _archetypeLabel(String value) => switch (value) {
        'finisher' => ArbStrings.playerArchetypeFinisher,
        'playmaker' => ArbStrings.playerArchetypePlaymaker,
        'winger' => ArbStrings.playerArchetypeWinger,
        'destroyer' => ArbStrings.playerArchetypeDestroyer,
        _ => ArbStrings.playerArchetypeUniversal,
      };

  String _formErrorText(String code) => switch (code) {
        'name' => ArbStrings.playerCreateInvalidName,
        'age' => ArbStrings.playerCreateInvalidAge,
        'height' => ArbStrings.playerCreateInvalidHeight,
        'weight' => ArbStrings.playerCreateInvalidWeight,
        'position' => ArbStrings.playerCreateInvalidPosition,
        'foot' => ArbStrings.playerCreateInvalidFoot,
        'archetype' => ArbStrings.playerCreateInvalidArchetype,
        _ => ArbStrings.playerCreateInvalidName,
      };

  void _submitPlayerForm() {
    final height = int.tryParse(_playerHeight.text.trim()) ?? 0;
    final weight = int.tryParse(_playerWeight.text.trim()) ?? 0;
    final error = PlayerCareerEngine.validateProfile(
      name: _playerName.text,
      age: _playerAge,
      position: _playerPosition,
      heightCm: height,
      weightKg: weight,
      preferredFoot: _playerFoot,
      archetype: _playerArchetype,
    );
    if (error != null) {
      setState(() => _formError = _formErrorText(error));
      return;
    }
    final named = coachNationalityByName(_playerNationality);
    final number = int.tryParse(_playerNumber.text.trim());
    setState(() {
      _formError = '';
      _careerSeed = CareerState.generateCareerSeed();
      _playerProfile = PlayerSetupProfile(
        name: _playerName.text.trim(),
        nationality: Nationality(name: named.nameRu, nameRu: named.nameRu, iso3: named.iso3),
        age: _playerAge,
        position: _playerPosition,
        heightCm: height,
        weightKg: weight,
        preferredFoot: _playerFoot,
        archetype: _playerArchetype,
        preferredNumber: number != null && number >= 1 && number <= 99 ? number : null,
      );
    });
  }

  void _handleBack() {
    if (_mode != null && _playerProfile != null) {
      setState(() => _playerProfile = null);
      return;
    }
    if (_mode != null) {
      setState(() {
        _mode = null;
        _formError = '';
      });
      return;
    }
    Navigator.of(context).maybePop();
  }

  PlayableCountry? get _country {
    final code = _selectedCountry;
    if (code == null) return null;
    for (final country in playableCountries) {
      if (country.code == code) return country;
    }
    return null;
  }

  List<League> _leaguesOf(String code) {
    final leagues = widget.data.leagues
        .where((league) => league.country == code)
        .toList();
    leagues.sort((a, b) => a.tier.compareTo(b.tier));
    return leagues;
  }

  void _selectCountry(String code) {
    setState(() => _selectedCountry = code);
  }

  Future<void> _openLeague(League league) async {
    if (_mode == CareerMode.player) {
      final profile = _playerProfile;
      final seed = _careerSeed;
      if (profile == null || seed == null) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerClubConfirmScreen(
            data: widget.data,
            repository: widget.repository,
            leagueId: league.id,
            seed: seed,
            profile: profile,
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StartScreen(
          data: widget.data,
          repository: widget.repository,
          initialLeagueId: league.id,
          onBack: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == null) return _buildModeSelect(context);
    if (_mode == CareerMode.player && _playerProfile == null) {
      return _buildPlayerForm(context);
    }
    final country = _country;
    return Scaffold(
      key: const ValueKey('new-game-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              const SizedBox(height: 8),
              Expanded(
                child: AdaptiveRow(
                  breakpoint: 760,
                  children: [
                    Expanded(
                      flex: 6,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionTitle(
                              ArbStrings.ui_572,
                              icon: Icons.public_rounded,
                            ),
                            const SizedBox(height: 2),
                            Expanded(
                              child: GlobeView(
                                selectedCountryCode: _selectedCountry,
                                onCountryTap: _selectCountry,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.touch_app_outlined,
                                  size: 13,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    ArbStrings.ui_573,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: country == null
                            ? _buildCountryPrompt()
                            : _buildCountryLeagues(country),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelect(BuildContext context) {
    Widget modeCard({
      required Key key,
      required IconData icon,
      required String title,
      required String body,
      required VoidCallback onTap,
    }) {
      return InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 30, color: AppColors.accent),
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(body, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.3)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      key: const ValueKey('new-game-screen'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('new-game-back'),
                    onPressed: _handleBack,
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    tooltip: ArbStrings.ui_574,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          ArbStrings.playerModeSelectTitle,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          ArbStrings.playerModeSelectSubtitle,
                          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: AdaptiveRow(
                  breakpoint: 700,
                  spacing: 10,
                  children: [
                    Expanded(
                      child: modeCard(
                        key: const ValueKey('new-game-mode-coach'),
                        icon: Icons.sports_rounded,
                        title: ArbStrings.playerModeCoachTitle,
                        body: ArbStrings.playerModeCoachBody,
                        onTap: () => setState(() => _mode = CareerMode.coach),
                      ),
                    ),
                    SizedBox(width: 10, height: 10),
                    Expanded(
                      child: modeCard(
                        key: const ValueKey('new-game-mode-player'),
                        icon: Icons.directions_run_rounded,
                        title: ArbStrings.playerModePlayerTitle,
                        body: ArbStrings.playerModePlayerBody,
                        onTap: () => setState(() => _mode = CareerMode.player),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlayerForm(BuildContext context) {
    InputDecoration decoration(String label) => InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        );
    return Scaffold(
      key: const ValueKey('player-create-screen'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  key: const ValueKey('player-create-back'),
                  onPressed: _handleBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  tooltip: ArbStrings.playerCreateBack,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        ArbStrings.playerCreateTitle,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        ArbStrings.playerCreateSubtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                child: Panel(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: const ValueKey('player-create-name'),
                        controller: _playerName,
                        decoration: decoration(ArbStrings.playerCreateName),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('player-create-nationality'),
                              initialValue: _playerNationality,
                              isExpanded: true,
                              decoration: decoration(ArbStrings.playerCreateNationality),
                              items: [
                                for (final item in coachNationalities)
                                  DropdownMenuItem(
                                    value: item.nameRu,
                                    child: Text(item.nameRu, overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => _playerNationality = value);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 96,
                            child: DropdownButtonFormField<int>(
                              key: const ValueKey('player-create-age'),
                              initialValue: _playerAge,
                              decoration: decoration(ArbStrings.playerCreateAge),
                              items: [
                                for (var age = 16; age <= 21; age++)
                                  DropdownMenuItem(value: age, child: Text('$age')),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => _playerAge = value);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('player-create-position'),
                              initialValue: _playerPosition,
                              isExpanded: true,
                              decoration: decoration(ArbStrings.playerCreatePosition),
                              items: [
                                for (final pos in PlayerCareerEngine.fieldPositions)
                                  DropdownMenuItem(
                                    value: pos,
                                    child: Text('${positionFullLabel(pos)} (${positionLabel(pos)})', overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => _playerPosition = value);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              key: const ValueKey('player-create-height'),
                              controller: _playerHeight,
                              keyboardType: TextInputType.number,
                              decoration: decoration(ArbStrings.playerCreateHeight),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 100,
                            child: TextField(
                              key: const ValueKey('player-create-weight'),
                              controller: _playerWeight,
                              keyboardType: TextInputType.number,
                              decoration: decoration(ArbStrings.playerCreateWeight),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('player-create-foot'),
                              initialValue: _playerFoot,
                              decoration: decoration(ArbStrings.playerCreateFoot),
                              items: [
                                DropdownMenuItem(value: 'right', child: Text(_footLabel('right'))),
                                DropdownMenuItem(value: 'left', child: Text(_footLabel('left'))),
                                DropdownMenuItem(value: 'both', child: Text(_footLabel('both'))),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => _playerFoot = value);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('player-create-archetype'),
                              initialValue: _playerArchetype,
                              isExpanded: true,
                              decoration: decoration(ArbStrings.playerCreateArchetype),
                              items: [
                                for (final arch in PlayerCareerEngine.archetypes)
                                  DropdownMenuItem(
                                    value: arch,
                                    child: Text(_archetypeLabel(arch), overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => _playerArchetype = value);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              key: const ValueKey('player-create-number'),
                              controller: _playerNumber,
                              keyboardType: TextInputType.number,
                              decoration: decoration(ArbStrings.playerCreateNumber),
                            ),
                          ),
                        ],
                      ),
                      if (_formError.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          _formError,
                          key: const ValueKey('player-create-error'),
                          style: TextStyle(fontSize: 11.5, color: AppColors.danger, fontWeight: FontWeight.w700),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        key: const ValueKey('player-create-next'),
                        onPressed: _submitPlayerForm,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: const Text(ArbStrings.playerCreateNext),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        IconButton(
          key: const ValueKey('new-game-back'),
          onPressed: _handleBack,
          tooltip: ArbStrings.ui_574,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceHigh,
            side: BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            minimumSize: const Size(38, 38),
            maximumSize: const Size(38, 38),
            padding: EdgeInsets.zero,
          ),
          icon: Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.text),
        ),
        const SizedBox(width: 8),
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
          ),
          child: Icon(
            Icons.sports_soccer_rounded,
            size: 20,
            color: AppColors.accent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                ArbStrings.newGame,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  height: 1.05,
                ),
              ),
              Text(
                ArbStrings.ui_575,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            ArbStrings.ui_1058((widget.data.leagues.length), (widget.data.clubs.length)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCountryPrompt() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(ArbStrings.ui_576, icon: Icons.flag_outlined),
        const SizedBox(height: 4),
        Text(
          ArbStrings.ui_1059((playableCountries.length)),
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textMuted,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final country in playableCountries)
                  _CountryChip(
                    key: ValueKey('new-game-country-chip-${country.code}'),
                    country: country,
                    selected: _selectedCountry == country.code,
                    onTap: () => _selectCountry(country.code),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCountryLeagues(PlayableCountry country) {
    final leagues = _leaguesOf(country.code);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            FlagIcon(iso3: country.flagIso3, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    country.nameRu,
                    key: const ValueKey('new-game-selected-country'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      height: 1.05,
                    ),
                  ),
                  Text(
                    leagues.length == 1
                        ? ArbStrings.ui_577
                        : ArbStrings.ui_1060((leagues.length)),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _selectedCountry = null),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                ArbStrings.ui_578,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: leagues.isEmpty
              ? Center(
                  child: Text(
                    ArbStrings.ui_579,
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: leagues.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _LeagueCard(
                    key: ValueKey('globe-league-${leagues[index].id}'),
                    data: widget.data,
                    league: leagues[index],
                    onTap: () => _openLeague(leagues[index]),
                  ),
                ),
        ),
      ],
    );
  }
}

class _CountryChip extends StatelessWidget {
  const _CountryChip({
    super.key,
    required this.country,
    required this.selected,
    required this.onTap,
  });

  final PlayableCountry country;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.accent.withValues(alpha: 0.14)
          : AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FlagIcon(iso3: country.flagIso3, size: 18),
              const SizedBox(width: 6),
              Text(
                country.nameRu,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppColors.accent : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeagueCard extends StatelessWidget {
  const _LeagueCard({
    super.key,
    required this.data,
    required this.league,
    required this.onTap,
  });

  final GameData data;
  final League league;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final clubs = [
      for (final id in league.clubIds)
        if (data.clubById(id) != null) data.clubById(id)!,
    ]..sort((a, b) => b.reputation.compareTo(a.reputation));
    final preview = clubs.take(6).toList(growable: false);
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      league.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ArbStrings.ui_1061((league.tier == 1 ? ArbStrings.ui_1231 : ArbStrings.ui_1232), (league.clubIds.length)),
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.textMuted,
                      ),
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final club in preview)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: ClubBadge(
                                asset: club.badgeAsset,
                                name: club.name,
                                primary: colorFromHex(club.colors.primary),
                                secondary: colorFromHex(club.colors.secondary),
                                size: 20,
                              ),
                            ),
                          if (clubs.length > preview.length)
                            Text(
                              '+${clubs.length - preview.length}',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDim,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Подтверждение случайного слабого клуба для карьеры игрока.
class PlayerClubConfirmScreen extends StatefulWidget {
  const PlayerClubConfirmScreen({
    super.key,
    required this.data,
    required this.repository,
    required this.leagueId,
    required this.seed,
    required this.profile,
  });

  final GameData data;
  final SaveRepository repository;
  final String leagueId;
  final int seed;
  final PlayerSetupProfile profile;

  @override
  State<PlayerClubConfirmScreen> createState() => _PlayerClubConfirmScreenState();
}

class _PlayerClubConfirmScreenState extends State<PlayerClubConfirmScreen> {
  bool _starting = false;

  int _previewNumber(Club club) {
    final used = <int>{
      for (final p in widget.data.playersOfClub(club.id))
        if (p.squadNumber != null) p.squadNumber!,
    };
    final preferred = widget.profile.preferredNumber;
    if (preferred != null && preferred >= 1 && preferred <= 99 && !used.contains(preferred)) {
      return preferred;
    }
    for (var n = 1; n <= 99; n++) {
      if (!used.contains(n)) return n;
    }
    return 0;
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (await widget.repository.hasAutosave()) {
        if (!mounted) return;
        final overwrite = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            key: const ValueKey('start-overwrite-dialog'),
            backgroundColor: AppColors.surface,
            title: const Text(
              ArbStrings.newGameOverwriteTitle,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            content: Text(
              ArbStrings.newGameOverwriteBody,
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
            actions: [
              TextButton(
                key: const ValueKey('start-overwrite-cancel'),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(ArbStrings.cancel),
              ),
              FilledButton(
                key: const ValueKey('start-overwrite-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(ArbStrings.newGameOverwriteConfirm),
              ),
            ],
          ),
        );
        if (overwrite != true) {
          if (mounted) setState(() => _starting = false);
          return;
        }
      }
      final careerData = widget.data.cloneForCareer();
      final profile = widget.profile;
      final state = CareerState.createPlayer(
        data: careerData,
        name: profile.name,
        nationality: profile.nationality,
        age: profile.age,
        position: profile.position,
        heightCm: profile.heightCm,
        weightKg: profile.weightKg,
        preferredFoot: profile.preferredFoot,
        archetype: profile.archetype,
        leagueId: widget.leagueId,
        careerSeed: widget.seed,
        preferredNumber: profile.preferredNumber,
      );
      await widget.repository.autosave(state);
      if (!mounted) return;
      setState(() => _starting = false);
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => PlayerHubScreen(
            data: careerData,
            baseData: widget.data,
            initialCareer: state,
            repository: widget.repository,
          ),
        ),
        (route) => route.isFirst,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _starting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.saveFailed('$error'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final club = PlayerCareerEngine.selectWeakClub(widget.data, widget.leagueId, widget.seed);
    final profile = widget.profile;
    final preview = PlayerCareerEngine.generatePlayer(
      data: widget.data,
      club: club,
      id: 'player:career:${widget.seed}',
      name: profile.name,
      nationality: profile.nationality,
      age: profile.age,
      position: profile.position,
      heightCm: profile.heightCm,
      weightKg: profile.weightKg,
      preferredFoot: profile.preferredFoot,
      archetype: profile.archetype,
      seed: widget.seed,
    );
    final league = widget.data.leagueById(widget.leagueId);
    final number = _previewNumber(club);
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        );
    return Scaffold(
      key: const ValueKey('player-club-confirm-screen'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  key: const ValueKey('player-club-confirm-back'),
                  onPressed: _starting ? null : () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  tooltip: ArbStrings.back,
                ),
                Expanded(
                  child: Text(
                    ArbStrings.playerClubConfirmTitle,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                child: Panel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        ArbStrings.playerClubConfirmSubtitle,
                        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        club.name,
                        key: const ValueKey('player-club-confirm-club'),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 10),
                      row(ArbStrings.playerClubConfirmLeague, league?.name ?? widget.leagueId),
                      row(
                        ArbStrings.playerClubConfirmPosition,
                        '${positionFullLabel(profile.position)} (${positionLabel(profile.position)})',
                      ),
                      row(ArbStrings.playerClubConfirmNumber, number > 0 ? '$number' : '—'),
                      row(ArbStrings.playerClubConfirmOverall, '${preview.overall} / ${preview.potential}'),
                      row(ArbStrings.playerClubConfirmContract, preview.contractUntil),
                      const SizedBox(height: 10),
                      Text(
                        '${profile.name} · ${profile.nationality.nameRu} · ${profile.age}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const ValueKey('player-club-confirm-start'),
                        onPressed: _starting ? null : _start,
                        icon: const Icon(Icons.play_arrow_rounded, size: 19),
                        label: const Text(ArbStrings.playerClubConfirmStart),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
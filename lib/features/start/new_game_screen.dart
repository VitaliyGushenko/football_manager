import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../services/save/save_repository.dart';
import '../common/widgets.dart';
import 'globe_view.dart';
import 'start_screen.dart';

import '../../l10n/arb_consts.dart';
/// Экран создания новой карьеры: глобус → страна → лига → выбор клуба.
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

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        IconButton(
          key: const ValueKey('new-game-back'),
          onPressed: () => Navigator.of(context).maybePop(),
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

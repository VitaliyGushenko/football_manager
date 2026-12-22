import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import 'world_helpers.dart';

import '../../l10n/arb_consts.dart';
/// Единая шапка экранов браузера мира: кнопка «Назад», иконка, заголовок и
/// подзаголовок; справа можно передать дополнительные действия.
class WorldHeader extends StatelessWidget {
  const WorldHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.iconColor,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color? iconColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tint = iconColor ?? AppColors.accent;
    final shortScreen = useShortLayout(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 520 || shortScreen;
        final buttonSize = narrow ? 34.0 : 38.0;
        return Row(
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              tooltip: ArbStrings.back,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                side: BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: Size.square(buttonSize),
                maximumSize: Size.square(buttonSize),
                padding: EdgeInsets.zero,
              ),
              icon: Icon(Icons.arrow_back_rounded, size: narrow ? 17 : 18),
            ),
            SizedBox(width: narrow ? 6 : 8),
            Container(
              width: narrow ? 32 : 38,
              height: narrow ? 32 : 38,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tint.withValues(alpha: 0.4)),
              ),
              child: Icon(icon, size: narrow ? 17 : 20, color: tint),
            ),
            SizedBox(width: narrow ? 6 : 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: narrow ? 14.5 : 16, fontWeight: FontWeight.w900, height: 1.05),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: narrow ? 9.5 : 10.5, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              SizedBox(width: narrow ? 6 : 8),
              trailing!,
            ],
          ],
        );
      },
    );
  }
}

/// Горизонтальная панель вкладок экранов мира. Автоматически прокручивает
/// выбранную вкладку в видимую область на узких экранах.
class WorldTabBar extends StatefulWidget {
  const WorldTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    required this.keyPrefix,
  });

  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final String keyPrefix;

  @override
  State<WorldTabBar> createState() => _WorldTabBarState();
}

class _WorldTabBarState extends State<WorldTabBar> {
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _tabKeys = {};

  @override
  void initState() {
    super.initState();
    _scheduleReveal();
  }

  @override
  void didUpdateWidget(covariant WorldTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected || oldWidget.tabs.length != widget.tabs.length) {
      _scheduleReveal();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleReveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _tabKeys[widget.selected]?.currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final compact = usePhoneLayout(context) || useNarrowLayout(context);
    final height = compact ? 38.0 : 44.0;
    return SizedBox(
      height: height,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var index = 0; index < widget.tabs.length; index++) ...[
              if (index > 0) SizedBox(width: compact ? 4 : 6),
              Semantics(
                button: true,
                selected: index == widget.selected,
                child: InkWell(
                  key: ValueKey('${widget.keyPrefix}-tab-$index'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => widget.onSelected(index),
                  child: Container(
                    key: _tabKeys.putIfAbsent(index, GlobalKey.new),
                    constraints: BoxConstraints(minWidth: compact ? 40 : 44, minHeight: height),
                    alignment: Alignment.center,
                    padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
                    decoration: BoxDecoration(
                      color: index == widget.selected
                          ? AppColors.accent.withValues(alpha: 0.16)
                          : AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: index == widget.selected
                            ? AppColors.accent.withValues(alpha: 0.55)
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      widget.tabs[index],
                      style: TextStyle(
                        fontSize: compact ? 11.5 : 11,
                        fontWeight: index == widget.selected ? FontWeight.w800 : FontWeight.w600,
                        color: index == widget.selected ? AppColors.accent : AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Компактная плашка игровой позиции.
class PositionPill extends StatelessWidget {
  const PositionPill({super.key, required this.position, this.width = 34});

  final String position;
  final double width;

  @override
  Widget build(BuildContext context) {
    final color = positionColor(position);
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        positionLabel(position),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// Строка игрока в списках мира (поиск, бомбардиры, состав клуба).
class WorldPlayerTile extends StatelessWidget {
  const WorldPlayerTile({
    super.key,
    required this.player,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.leadingNumber,
    this.showChevron = true,
    this.club,
    this.onClubTap,
  });

  final Player player;
  final VoidCallback onTap;
  final String? subtitle;
  final Widget? trailing;
  final int? leadingNumber;
  final bool showChevron;

  /// Клуб игрока для рейтингов: показывается только эмблема, по нажатию
  /// открывается страница клуба. Название клуба в подписи не дублируется.
  final Club? club;
  final VoidCallback? onClubTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                if (leadingNumber != null)
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$leadingNumber',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                    ),
                  ),
                PositionPill(position: player.primaryPosition),
                if (club != null) ...[
                  const SizedBox(width: 5),
                  Tooltip(
                    message: ArbStrings.ui_1204((club!.name)),
                    child: InkWell(
                      key: ValueKey('player-club-badge-${player.id}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: onClubTap,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: ClubBadge(
                          asset: club!.badgeAsset,
                          name: club!.name,
                          primary: colorFromHex(club!.colors.primary),
                          secondary: colorFromHex(club!.colors.secondary),
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        player.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 6),
                  trailing!,
                ],
                if (showChevron) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textDim),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Строка матча (календарь/результаты): клубы кликабельны, счёт открывает матч-центр.
class WorldFixtureTile extends StatelessWidget {
  const WorldFixtureTile({
    super.key,
    required this.data,
    required this.career,
    required this.fixture,
    required this.onClubTap,
    this.onMatchTap,
    this.showCompetition = false,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;
  final ValueChanged<String> onClubTap;
  final VoidCallback? onMatchTap;
  final bool showCompetition;

  @override
  Widget build(BuildContext context) {
    final result = career.results[fixture.id];
    final played = result != null;
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    final date = DateTime.tryParse(fixture.date);
    final dateLabel = date == null ? fixture.date : formatShortDate(date);
    final decidedOnPenalties = result?.decidedOnPenalties ?? false;
    final scoreLabel = result == null
        ? (fixture.time ?? '—')
        : '${result.homeScore}:${result.awayScore}'
            '${decidedOnPenalties ? ArbStrings.ui_954(result.shootoutHome, result.shootoutAway) : ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: showCompetition ? 96 : 60,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dateLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                ),
                Text(
                  showCompetition
                      ? '${competitionShortName(data, fixture.leagueId)} · ${fixture.roundLabel}'
                      : fixture.roundLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 8.5, color: AppColors.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onClubTap(fixture.homeClubId),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      home?.shortName ?? fixture.homeClubId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (home != null)
                    ClubBadge(
                      asset: home.badgeAsset,
                      name: home.name,
                      primary: colorFromHex(home.colors.primary),
                      secondary: colorFromHex(home.colors.secondary),
                      size: 16,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            key: ValueKey('match-open-${fixture.id}'),
            borderRadius: BorderRadius.circular(6),
            onTap: played ? onMatchTap : null,
            child: Container(
              width: decidedOnPenalties ? 86 : 52,
              padding: const EdgeInsets.symmetric(vertical: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: played ? AppColors.surfaceHigher : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: played ? AppColors.border : Colors.transparent),
              ),
              child: Text(
                scoreLabel,
                key: ValueKey('fixture-score-${fixture.id}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: decidedOnPenalties ? 9.5 : (played ? 11.5 : 9.5),
                  fontWeight: played ? FontWeight.w900 : FontWeight.w600,
                  color: played ? AppColors.text : AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onClubTap(fixture.awayClubId),
              child: Row(
                children: [
                  if (away != null)
                    ClubBadge(
                      asset: away.badgeAsset,
                      name: away.name,
                      primary: colorFromHex(away.colors.primary),
                      secondary: colorFromHex(away.colors.secondary),
                      size: 16,
                    ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      away?.shortName ?? fixture.awayClubId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

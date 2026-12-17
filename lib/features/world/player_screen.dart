import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../squad/player_actions_dialog.dart';
import '../transfers/transfer_offer_dialog.dart';
import 'club_screen.dart';
import 'competition_screen.dart';
import 'match_centre_dialog.dart';
import 'world_helpers.dart';
import 'world_widgets.dart';

/// Страница игрока любой команды: профиль, статистика по турнирам, журнал
/// матчей, атрибуты, трансферная история и доступные действия.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.data,
    required this.career,
    required this.playerId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String playerId;
  final Future<void> Function()? onChanged;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  Future<void> _afterChange() async {
    if (mounted) setState(() {});
    final callback = widget.onChanged;
    if (callback != null) await callback();
    if (mounted) setState(() {});
  }

  Future<void> _openActions(Player player) async {
    await showPlayerActionsDialog(
      context,
      data: widget.data,
      career: widget.career,
      playerId: player.id,
      onChanged: widget.onChanged,
    );
    await _afterChange();
  }

  Future<void> _openBuy(Player player) async {
    await showBuyPlayerDialog(
      context,
      data: widget.data,
      career: widget.career,
      playerId: player.id,
      onChanged: widget.onChanged,
    );
    await _afterChange();
  }

  Future<void> _openLoan(Player player) async {
    await showLoanPlayerDialog(
      context,
      data: widget.data,
      career: widget.career,
      playerId: player.id,
      onChanged: widget.onChanged,
    );
    await _afterChange();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final career = widget.career;
    final player = data.playerById(widget.playerId);
    final ps = career.playerState(widget.playerId);
    return Scaffold(
      key: ValueKey('player-screen-${widget.playerId}'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorldHeader(
                title: player?.shortName ?? 'Игрок',
                subtitle: player == null
                    ? 'Профиль игрока'
                    : '${positionFullLabel(player.primaryPosition)} · ${ageText(player.age)} · ${player.nationality.nameRu}',
                icon: Icons.person_rounded,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: player == null || ps == null
                    ? Center(
                        child: Text(
                          'Игрок не найден в текущей карьере',
                          style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: _buildProfilePanel(player, ps)),
                          const SizedBox(width: 10),
                          Expanded(flex: 4, child: _buildActivityPanel(player, ps)),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfilePanel(Player player, PlayerState ps) {
    final data = widget.data;
    final career = widget.career;
    final clubId = ps.clubId ?? player.clubId;
    final club = clubId == null ? null : data.clubById(clubId);
    final isOwn = ps.clubId == career.clubId;
    final isLoaned = ps.loanParentClubId != null;
    final isFree = ps.clubId == null;
    final primary = colorFromHex(club?.colors.primary ?? '#1B5E20');
    final secondary = colorFromHex(club?.colors.secondary ?? '#FFFFFF');
    final groupTitles = <AttributeGroup, String>{
      AttributeGroup.goalkeeping: 'Вратарские навыки',
      AttributeGroup.technical: 'Техника',
      AttributeGroup.mental: 'Ментальность',
      AttributeGroup.physical: 'Физика',
    };
    final groups = <AttributeGroup>[
      if (player.isGoalkeeper) AttributeGroup.goalkeeping,
      AttributeGroup.technical,
      AttributeGroup.mental,
      AttributeGroup.physical,
    ];
    final avg = ps.ratingCount > 0 ? ps.averageRating.toStringAsFixed(2) : '—';
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlayerAvatar(seed: player.id, primary: primary, secondary: secondary, size: 58),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, height: 1.08),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          FlagIcon(iso3: player.nationality.iso3, size: 15),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${positionFullLabel(player.primaryPosition)} · ${ageText(player.age)} · ${player.nationality.nameRu}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      if (club != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: EntityChip(
                            key: const ValueKey('player-club'),
                            label: club.name,
                            leading: ClubBadge(
                              asset: club.badgeAsset,
                              name: club.name,
                              primary: primary,
                              secondary: secondary,
                              size: 16,
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ClubScreen(
                                    data: data,
                                    career: career,
                                    clubId: club.id,
                                    onChanged: widget.onChanged,
                                  ),
                                ),
                              );
                            },
                          ),
                        )
                      else
                        Text(
                          'Свободный агент',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                MetricPill(label: 'Рейтинг', value: '${player.overall}', valueColor: ratingColor(player.overall)),
                MetricPill(label: 'Потенциал', value: '${player.potential}', valueColor: ratingColor(player.potential)),
                MetricPill(label: 'Стоимость', value: formatEuro(ps.marketValueEur)),
                MetricPill(label: 'Зарплата', value: formatWage(ps.weeklyWageEur)),
                MetricPill(
                  label: 'Контракт',
                  value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—',
                ),
                MetricPill(label: 'Матчи', value: '${ps.appearances}'),
                MetricPill(label: 'Голы', value: '${ps.goals}'),
                MetricPill(label: 'Ассисты', value: '${ps.assists}'),
                MetricPill(label: 'Ср. рейтинг', value: avg),
              ],
            ),
            if (ps.injuryWeeks > 0 || ps.suspensionMatches > 0) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (ps.injuryWeeks > 0) 'Травма: ${ps.injuryWeeks} нед.',
                  if (ps.suspensionMatches > 0) 'Дисквалификация: ${ps.suspensionMatches} матч(а).',
                ].join(' '),
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                if (isOwn)
                  OutlinedButton.icon(
                    key: const ValueKey('player-actions'),
                    onPressed: () => _openActions(player),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                    icon: Icon(Icons.forum_outlined, size: 15, color: AppColors.accent),
                    label: const Text('Действия'),
                  )
                else if (!isLoaned) ...[
                  FilledButton.icon(
                    key: const ValueKey('player-transfer'),
                    onPressed: () => _openBuy(player),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    icon: Icon(isFree ? Icons.person_add_alt_1_rounded : Icons.shopping_cart_checkout_rounded, size: 15),
                    label: Text(isFree ? 'Подписать' : 'Предложить трансфер'),
                  ),
                  if (!isFree)
                    OutlinedButton.icon(
                      key: const ValueKey('player-loan'),
                      onPressed: () => _openLoan(player),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                      label: const Text('Запросить аренду'),
                    ),
                ],
                if (!isOwn)
                  OutlinedButton.icon(
                    key: const ValueKey('player-watchlist'),
                    onPressed: () async {
                      setState(() => widget.career.toggleWatchlist(player.id));
                      final callback = widget.onChanged;
                      if (callback != null) await callback();
                      if (mounted) setState(() {});
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                    icon: Icon(
                      widget.career.isWatched(player.id) ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 15,
                      color: AppColors.gold,
                    ),
                    label: Text(
                      widget.career.isWatched(player.id) ? 'Убрать из наблюдения' : 'В список наблюдения',
                    ),
                  ),
              ],
            ),
            if (isLoaned) ...[
              const SizedBox(height: 5),
              Text(
                'Игрок в аренде у ${data.clubById(ps.loanParentClubId!)?.name ?? 'другого клуба'} до ${ps.loanEndDate ?? 'конца сезона'}.',
                style: TextStyle(fontSize: 10, color: AppColors.info, height: 1.25),
              ),
            ],
            const SizedBox(height: 9),
            StatusBar(label: 'Мораль', value: ps.morale, color: moraleColor(ps.morale), suffix: moraleText(ps.morale)),
            const SizedBox(height: 4),
            StatusBar(label: 'Физика', value: ps.fitness, color: fitnessColor(ps.fitness), suffix: '${ps.fitness.round()}%'),
            const SizedBox(height: 4),
            StatusBar(
              label: 'Форма',
              value: (ps.form + 1) * 50,
              color: formColor(ps.form),
              suffix: formText(ps.form),
            ),
            const SizedBox(height: 10),
            const SectionTitle('Статистика по турнирам', icon: Icons.bar_chart_rounded),
            const SizedBox(height: 4),
            _buildCompetitionStats(ps),
            const SizedBox(height: 10),
            for (final group in groups) ...[
              Builder(
                builder: (context) {
                  final defs = player.displayAttributes.where((def) => def.group == group).toList(growable: false);
                  if (defs.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionTitle(groupTitles[group]!),
                      const SizedBox(height: 3),
                      for (final def in defs)
                        AttributeBar(
                          label: def.label,
                          value: player.attributeValue(def.key) ?? 0,
                          highlight: group == AttributeGroup.goalkeeping,
                        ),
                      const SizedBox(height: 8),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompetitionStats(PlayerState ps) {
    final data = widget.data;
    final rows = ps.competitionStats.entries.toList()
      ..sort((a, b) => competitionShortName(data, a.key).compareTo(competitionShortName(data, b.key)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text(
              'Разбивка по турнирам появится после матчей в этой карьере. Ниже — суммарная статистика.',
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
            ),
          )
        else ...[
          const _StatsHeader(),
          for (final entry in rows)
            _CompStatRow(
              key: ValueKey('player-comp-${entry.key}'),
              name: competitionShortName(data, entry.key),
              apps: entry.value.appearances,
              goals: entry.value.goals,
              assists: entry.value.assists,
              minutes: entry.value.minutes,
              rating: entry.value.averageRating,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CompetitionScreen(
                      data: data,
                      career: widget.career,
                      competitionId: entry.key,
                      onChanged: widget.onChanged,
                    ),
                  ),
                );
              },
            ),
        ],
        Container(height: 1, color: AppColors.border, margin: const EdgeInsets.symmetric(vertical: 3)),
        _CompStatRow(
          key: const ValueKey('player-comp-total'),
          name: 'Итого',
          apps: ps.appearances,
          goals: ps.goals,
          assists: ps.assists,
          minutes: ps.minutesPlayed,
          rating: ps.averageRating,
          bold: true,
        ),
      ],
    );
  }

  Widget _buildActivityPanel(Player player, PlayerState ps) {
    final data = widget.data;
    final career = widget.career;
    final log = StatisticsEngine.playerMatchLog(data, career, player.id, limit: 25);
    final transfers = career.transferHistory.where((record) => record.playerId == player.id).toList().reversed.toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle('Журнал матчей · ${log.length}', icon: Icons.history_rounded),
            const SizedBox(height: 4),
            if (log.isEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                  'Матчей в этом сезоне пока нет.',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              )
            else
              for (final entry in log)
                _MatchLogTile(
                  data: data,
                  entry: entry,
                  onTap: () => showMatchCentreDialog(
                    context,
                    data: data,
                    career: career,
                    fixtureId: entry.fixtureId,
                    onChanged: widget.onChanged,
                  ),
                ),
            const SizedBox(height: 10),
            _buildPartnerSection(player, ps),
            const SizedBox(height: 10),
            SectionTitle('Трансферы игрока · ${transfers.length}', icon: Icons.swap_horiz_rounded),
            const SizedBox(height: 4),
            if (transfers.isEmpty)
              Text(
                'Переходов в этой карьере не было.',
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              )
            else
              for (final record in transfers.take(10))
                Container(
                  margin: const EdgeInsets.only(bottom: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 62,
                        child: Text(
                          formatDateRu(record.date),
                          style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${record.fromClubId == null ? 'Свободный агент' : (data.clubById(record.fromClubId!)?.shortName ?? '—')} → '
                              '${data.clubById(record.toClubId)?.shortName ?? '—'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              record.isLoan
                                  ? 'Аренда · ${record.loanWageSharePct}% зарплаты'
                                  : (record.fromClubId == null ? 'Свободный агент' : '${formatEuro(record.feeEur)} · ${record.years} лет'),
                              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildPartnerSection(Player player, PlayerState ps) {
    final data = widget.data;
    final career = widget.career;
    final clubId = ps.clubId;
    final entries = <({String id, double level, int minutes, int matches})>[];
    if (clubId != null) {
      for (final entry in career.pairCohesion.entries) {
        if (entry.value.clubId != clubId) continue;
        final parts = entry.key.split('|');
        if (parts.length != 2) continue;
        String? otherId;
        if (parts[0] == player.id) {
          otherId = parts[1];
        } else if (parts[1] == player.id) {
          otherId = parts[0];
        }
        if (otherId == null || data.playerById(otherId) == null) continue;
        final level = CohesionEngine.pairLevel(career, player.id, otherId);
        if (level <= 0) continue;
        entries.add((
          id: otherId,
          level: level,
          minutes: entry.value.sharedMinutes,
          matches: entry.value.sharedMatches,
        ));
      }
    }
    entries.sort((a, b) {
      final byLevel = b.level.compareTo(a.level);
      if (byLevel != 0) return byLevel;
      final byMinutes = b.minutes.compareTo(a.minutes);
      if (byMinutes != 0) return byMinutes;
      return a.id.compareTo(b.id);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Связи с партнёрами · ${entries.length}', icon: Icons.handshake_outlined),
        const SizedBox(height: 4),
        if (entries.isEmpty)
          Text(
            'Игрок ещё не накопил совместных минут с партнёрами — сыгранность появится по ходу сезона.',
            style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
          )
        else
          for (final entry in entries.take(5))
            WorldPlayerTile(
              key: ValueKey('player-partner-${entry.id}'),
              player: data.playerById(entry.id)!,
              subtitle: 'Сыграно вместе: ${entry.minutes} мин · ${entry.matches} матчей',
              trailing: Text(
                '${(entry.level * 100).round()}%',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: entry.level >= 0.6
                      ? AppColors.teal
                      : (entry.level >= 0.3 ? AppColors.accent : AppColors.textMuted),
                ),
              ),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PlayerScreen(
                      data: data,
                      career: career,
                      playerId: entry.id,
                      onChanged: widget.onChanged,
                    ),
                  ),
                );
              },
            ),
      ],
    );
  }
}

class _StatsHeader extends StatelessWidget {
  const _StatsHeader();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.textDim);
    return const Padding(
      padding: EdgeInsets.only(bottom: 2, left: 4, right: 4),
      child: Row(
        children: [
          Expanded(child: Text('ТУРНИР', style: style)),
          SizedBox(width: 24, child: Text('И', textAlign: TextAlign.center, style: style)),
          SizedBox(width: 22, child: Text('Г', textAlign: TextAlign.center, style: style)),
          SizedBox(width: 22, child: Text('А', textAlign: TextAlign.center, style: style)),
          SizedBox(width: 34, child: Text('МИН', textAlign: TextAlign.center, style: style)),
          SizedBox(width: 34, child: Text('РЕЙТ', textAlign: TextAlign.center, style: style)),
        ],
      ),
    );
  }
}

class _CompStatRow extends StatelessWidget {
  const _CompStatRow({
    super.key,
    required this.name,
    required this.apps,
    required this.goals,
    required this.assists,
    required this.minutes,
    required this.rating,
    this.onTap,
    this.bold = false,
  });

  final String name;
  final int apps;
  final int goals;
  final int assists;
  final int minutes;
  final double rating;
  final VoidCallback? onTap;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                color: onTap == null ? AppColors.text : AppColors.accent,
              ),
            ),
          ),
          SizedBox(width: 24, child: _num('$apps')),
          SizedBox(width: 22, child: _num('$goals')),
          SizedBox(width: 22, child: _num('$assists')),
          SizedBox(width: 34, child: _num('$minutes')),
          SizedBox(width: 34, child: _num(rating > 0 ? rating.toStringAsFixed(2) : '—')),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(borderRadius: BorderRadius.circular(6), onTap: onTap, child: row);
  }

  Widget _num(String text) => Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, color: AppColors.textMuted, fontWeight: bold ? FontWeight.w800 : FontWeight.w500),
      );
}

class _MatchLogTile extends StatelessWidget {
  const _MatchLogTile({required this.data, required this.entry, required this.onTap});

  final GameData data;
  final PlayerMatchLogEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = data.clubById(entry.homeClubId)?.shortName ?? entry.homeClubId;
    final away = data.clubById(entry.awayClubId)?.shortName ?? entry.awayClubId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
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
                        '$home ${entry.homeScore}:${entry.awayScore} $away',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${formatDateRu(entry.date)} · ${competitionShortName(data, entry.competitionId)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                if (entry.goals > 0) _badge('Г ${entry.goals}', AppColors.accent),
                if (entry.assists > 0) _badge('П ${entry.assists}', AppColors.teal),
                if (entry.yellowCards > 0) _badge('ЖК ${entry.yellowCards}', AppColors.warning),
                if (entry.redCards > 0) _badge('КК ${entry.redCards}', AppColors.danger),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 15, color: AppColors.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(left: 3),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(text, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

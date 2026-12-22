part of 'hub_screen.dart';

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.compact,
    required this.onTap,
    this.badge = 0,
    this.touchFriendly = false,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final VoidCallback onTap;
  final int badge;
  final bool touchFriendly;

  @override
  Widget build(BuildContext context) {
    final content = Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: compact && touchFriendly ? 44 : 36,
          width: compact ? (touchFriendly ? 44 : 26) : null,
          padding: compact ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: compact ? (touchFriendly ? 18 : 15) : 17, color: AppColors.accent),
              if (!compact) ...[
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ],
            ],
          ),
        ),
      ),
    );
    return Tooltip(
      message: label,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          if (badge > 0)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$badge',
                  style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Colors.white, height: 1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NextMatchCard extends StatelessWidget {
  const _NextMatchCard({
    required this.data,
    required this.club,
    required this.league,
    required this.fixture,
    required this.steps,
    this.postPressPending = false,
    this.compact = false,
  });

  final GameData data;
  final Club club;
  final League? league;
  final Fixture fixture;
  final List<MatchDayStep> steps;
  final bool postPressPending;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isHome = fixture.homeClubId == club.id;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final opponent = data.clubById(opponentId);
    final cup = CupEngine.competitionForFixture(fixture);
    final euro = EuropeanCupEngine.competitionForFixture(fixture);
    final competitionName =
        cup?.shortName ?? euro?.shortName ?? data.leagueById(fixture.leagueId)?.name ?? league?.name ?? '';
    return Container(
      padding: EdgeInsets.all(compact ? 6 : 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
        children: [
          if (opponent != null)
            ClubBadge(
              asset: opponent.badgeAsset,
              name: opponent.name,
              primary: colorFromHex(opponent.colors.primary),
              secondary: colorFromHex(opponent.colors.secondary),
              size: compact ? 32 : 42,
            ),
          SizedBox(width: compact ? 7 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (isHome ? AppColors.accent : AppColors.info).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isHome ? ArbStrings.ui_259 : ArbStrings.ui_260,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                          color: isHome ? AppColors.accent : AppColors.info,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        cup != null || euro != null ? fixture.roundLabel : ArbStrings.ui_988((fixture.round)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 2 : 4),
                Text(
                  opponent?.name ?? opponentId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: compact ? 13.5 : 14.5, fontWeight: FontWeight.w900),
                ),
                SizedBox(height: compact ? 1 : 2),
                Text(
                  '${formatDateRu(fixture.date)}${fixture.time != null ? ' · ${fixture.time}' : ''} · $competitionName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: compact ? 10 : 10.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
          ),
          if (steps.isNotEmpty) ...[
            SizedBox(height: compact ? 2 : 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(
                          '·',
                          style: TextStyle(fontSize: 9, color: AppColors.textDim),
                        ),
                      ),
                    _stepChip(steps[i]),
                  ],
                ],
              ),
            ),
          ],
          if (postPressPending) ...[
            SizedBox(height: compact ? 1 : 2),
            Text(
              ArbStrings.hubPostPressPending,
              key: const ValueKey('hub-post-press-pending'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 8.5 : 9.5,
                fontWeight: FontWeight.w700,
                color: AppColors.warning,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stepChip(MatchDayStep step) {
    final color = step.isDone
        ? AppColors.accent
        : (step.isAvailable ? AppColors.teal : AppColors.textDim);
    return Container(
      key: ValueKey('match-step-${step.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        '${step.label}: ${step.statusLabel}',
        style: TextStyle(fontSize: compact ? 8 : 8.5, fontWeight: FontWeight.w700, color: color, height: 1.1),
      ),
    );
  }
}

class _StandingsHeader extends StatelessWidget {
  const _StandingsHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          SizedBox(width: 22, child: _Cell('#', center: true)),
          Expanded(child: _Cell(ArbStrings.ui_177)),
          SizedBox(width: 22, child: _Cell(ArbStrings.ui_178, center: true)),
          SizedBox(width: 20, child: _Cell(ArbStrings.ui_261, center: true)),
          SizedBox(width: 20, child: _Cell(ArbStrings.ui_262, center: true)),
          SizedBox(width: 20, child: _Cell(ArbStrings.ui_263, center: true)),
          SizedBox(width: 28, child: _Cell(ArbStrings.ui_264, center: true)),
          SizedBox(width: 28, child: _Cell(ArbStrings.ui_179, center: true)),
          SizedBox(width: 46, child: _Cell(ArbStrings.ui_265, center: true)),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.center = false});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.left,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: AppColors.textDim,
      ),
    );
  }
}

class _StandingsRow extends StatelessWidget {
  const _StandingsRow({
    super.key,
    required this.position,
    required this.row,
    required this.club,
    required this.isUserClub,
    required this.inTopZone,
    required this.inRelegationZone,
    this.onTap,
  });

  final int position;
  final TableRow row;
  final Club? club;
  final bool isUserClub;
  final bool inTopZone;
  final bool inRelegationZone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final posColor = inRelegationZone
        ? AppColors.danger
        : (inTopZone ? AppColors.accent : AppColors.textMuted);
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: isUserClub ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: isUserClub ? AppColors.accent.withValues(alpha: 0.35) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$position',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: posColor),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                if (club != null)
                  ClubBadge(
                    asset: club!.badgeAsset,
                    name: club!.name,
                    primary: colorFromHex(club!.colors.primary),
                    secondary: colorFromHex(club!.colors.secondary),
                    size: 16,
                  ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    club?.shortName ?? row.clubId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isUserClub ? FontWeight.w800 : FontWeight.w600,
                      color: isUserClub ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 22, child: _NumberCell('${row.played}')),
          SizedBox(width: 20, child: _NumberCell('${row.won}')),
          SizedBox(width: 20, child: _NumberCell('${row.drawn}')),
          SizedBox(width: 20, child: _NumberCell('${row.lost}')),
          SizedBox(width: 28, child: _NumberCell(row.goalDifference > 0 ? '+${row.goalDifference}' : '${row.goalDifference}')),
          SizedBox(
            width: 28,
            child: Text(
              '${row.points}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: AppColors.text),
            ),
          ),
          SizedBox(
            width: 46,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (row.lastFive.isEmpty)
                  Text('—', style: TextStyle(fontSize: 10, color: AppColors.textDim))
                else
                  for (final result in row.lastFive)
                    Container(
                      width: 6.5,
                      height: 6.5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: result == 'W'
                            ? AppColors.accent
                            : (result == 'D' ? AppColors.warning : AppColors.danger),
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
}

class _NumberCell extends StatelessWidget {
  const _NumberCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
    );
  }
}

class _LastMatchCard extends StatelessWidget {
  const _LastMatchCard({required this.report, required this.onTap});

  final MatchReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const ValueKey('last-match-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.sports_soccer_rounded, size: 14, color: AppColors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ArbStrings.ui_266,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${report.homeClubName} ${report.homeScore}:${report.awayScore}${report.decidedOnPenalties ? ArbStrings.ui_954(report.shootoutHome, report.shootoutAway) : ''} ${report.awayClubName}',
                    key: const ValueKey('last-match-score'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              ArbStrings.ui_267,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
}

class _InboxDialog extends StatelessWidget {
  const _InboxDialog({
    required this.items,
    required this.onAction,
    required this.onReadAll,
  });

  final List<InboxMessage> items;
  final Future<void> Function(InboxMessage message) onAction;
  final VoidCallback onReadAll;

  @override
  Widget build(BuildContext context) {
    final unread = items.where((item) => !item.isRead).length;
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 440),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: SectionTitle(ArbStrings.ui_229, icon: Icons.mail_outline_rounded),
                  ),
                  if (unread > 0)
                    TextButton(
                      key: const ValueKey('inbox-read-all'),
                      onPressed: onReadAll,
                      child: const Text(ArbStrings.inboxReadAll),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: ArbStrings.close,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(ArbStrings.ui_268, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: items.length,
                        separatorBuilder: (_, index) => Divider(height: 12, color: AppColors.border),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final hasAction = item.actionType != null &&
                              item.actionType!.isNotEmpty;
                          return InkWell(
                            key: ValueKey('inbox-item-${item.id}'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: hasAction ? () => onAction(item) : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppColors.surfaceHigher,
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          _categoryLabel(item.category),
                                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.teal),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          formatDateRu(item.date),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 10, color: AppColors.textDim),
                                        ),
                                      ),
                                      if (hasAction)
                                        TextButton(
                                          key: ValueKey('inbox-action-${item.id}'),
                                          onPressed: () => onAction(item),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 6),
                                            minimumSize: const Size(0, 28),
                                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                          child: const Text(ArbStrings.inboxAction),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.title,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.body,
                                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.3),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _categoryLabel(String category) {
    switch (category) {
      case 'match':
        return ArbStrings.ui_269;
      case 'club':
        return ArbStrings.ui_270;
      case 'squad':
        return ArbStrings.ui_271;
      case 'injury':
        return ArbStrings.ui_272;
      case 'board':
        return ArbStrings.inboxCategoryBoard;
      case 'transfer':
        return ArbStrings.inboxCategoryTransfer;
      case 'media':
        return ArbStrings.inboxCategoryMedia;
      default:
        return category.toUpperCase();
    }
  }
}

/// Компактное окно главной новости в меню карьеры. Нажатие открывает раздел
/// «Новости» сразу на этой публикации.
class _MainNewsCard extends StatelessWidget {
  const _MainNewsCard({required this.article, required this.onTap, this.compact = false});

  final NewsArticle article;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final outlet = NewsOutlets.resolve(article.outletId);
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(compact ? 9 : 10, compact ? 5 : 8, compact ? 9 : 10, compact ? 5 : 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    categoryLabel(article.category),
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: AppColors.accent),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${outlet.name} · ${formatDateRu(article.date)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                  ),
                ),
                if (!article.isRead)
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(left: 6),
                    decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                  ),
              ],
            ),
            SizedBox(height: compact ? 3 : 4),
            Text(
              article.headline,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 12 : 12.5,
                fontWeight: article.isRead ? FontWeight.w700 : FontWeight.w900,
                height: 1.2,
              ),
            ),
            if (!compact) ...[
              if (article.lead.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  article.lead,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
                ),
              ],
              const SizedBox(height: 3),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  ArbStrings.ui_273,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

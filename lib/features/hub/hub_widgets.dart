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
    final homeClub = data.clubById(fixture.homeClubId);
    final awayClub = data.clubById(fixture.awayClubId);
    final clubPrimary = colorFromHex(club.colors.primary);
    final badgeSize = compact ? 30.0 : 42.0;
    return Container(
      padding: EdgeInsets.all(compact ? 6 : 10),
      decoration: BoxDecoration(
        gradient: AppGradients.club(
          clubPrimary,
          colorFromHex(club.colors.secondary),
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: clubPrimary.withValues(alpha: 0.45)),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
        children: [
          if (homeClub != null)
            ClubBadge(
              asset: homeClub.badgeAsset,
              name: homeClub.name,
              primary: colorFromHex(homeClub.colors.primary),
              secondary: colorFromHex(homeClub.colors.secondary),
              size: badgeSize,
            ),
          SizedBox(width: compact ? 6 : 9),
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
                        color: (isHome ? AppColors.accent : AppColors.info).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isHome ? ArbStrings.ui_259 : ArbStrings.ui_260,
                        style: TextStyle(
                          fontFamily: AppTypography.bodyFamily,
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
                  style: AppTypography.title(size: compact ? 13 : 14.5, color: AppColors.text),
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
          SizedBox(width: compact ? 6 : 9),
          if (awayClub != null)
            ClubBadge(
              asset: awayClub.badgeAsset,
              name: awayClub.name,
              primary: colorFromHex(awayClub.colors.primary),
              secondary: colorFromHex(awayClub.colors.secondary),
              size: badgeSize,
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

/// Горизонтальный слайдер новостей с обложками и точками-индикаторами.
class _NewsSlider extends StatefulWidget {
  const _NewsSlider({required this.articles, required this.compact, required this.onOpen});

  final List<NewsArticle> articles;
  final bool compact;
  final void Function(NewsArticle article) onOpen;

  @override
  State<_NewsSlider> createState() => _NewsSliderState();
}

class _NewsSliderState extends State<_NewsSlider> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.articles.isEmpty) return const SizedBox.shrink();
    final height = widget.compact ? 82.0 : 112.0;
    final reduce = MotionScope.reduceMotionOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: PageView.builder(
            key: const ValueKey('hub-news-slider'),
            controller: _controller,
            itemCount: widget.articles.length,
            onPageChanged: (index) => setState(() => _page = index),
            itemBuilder: (context, index) {
              final article = widget.articles[index];
              return Padding(
                padding: EdgeInsets.only(right: widget.articles.length > 1 ? 6 : 0),
                child: _MainNewsCard(
                  article: article,
                  compact: widget.compact,
                  onTap: () => widget.onOpen(article),
                ),
              );
            },
          ),
        ),
        if (widget.articles.length > 1) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              for (var i = 0; i < widget.articles.length; i++)
                AnimatedContainer(
                  duration: reduce ? Duration.zero : AppMotion.normal,
                  curve: AppMotion.curve,
                  width: i == _page ? 16 : 6,
                  height: 5,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: i == _page ? AppColors.accent : AppColors.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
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
    return PressableScale(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(compact ? 7 : 9, compact ? 5 : 8, compact ? 8 : 10, compact ? 5 : 8),
        decoration: BoxDecoration(
          gradient: AppGradients.card(),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Color.lerp(AppColors.border, AppColors.accent, 0.22)!),
          boxShadow: AppShadows.card,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            NewsCoverIllustration(
              category: article.category,
              width: compact ? 46 : 82,
              height: compact ? 52 : 92,
              compact: compact,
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
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          categoryLabel(article.category),
                          style: TextStyle(
                            fontFamily: AppTypography.bodyFamily,
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '${outlet.name} · ${formatDateRu(article.date)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.bodyFamily,
                            fontSize: compact ? 8.5 : 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      if (!article.isRead)
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.only(left: 5),
                          decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                  SizedBox(height: compact ? 2 : 4),
                  Text(
                    article.headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.bodyFamily,
                      fontSize: compact ? 11.5 : 13,
                      fontWeight: article.isRead ? FontWeight.w700 : FontWeight.w800,
                      height: 1.2,
                      color: AppColors.text,
                    ),
                  ),
                  if (!compact) ...[
                    if (article.lead.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        article.lead,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(size: 10.5, color: AppColors.textMuted),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        ArbStrings.ui_273,
                        style: TextStyle(
                          fontFamily: AppTypography.bodyFamily,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

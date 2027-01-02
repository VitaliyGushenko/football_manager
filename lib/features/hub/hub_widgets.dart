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
            SizedBox(height: compact ? 3 : 5),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0)
                      Container(
                        width: compact ? 5 : 9,
                        height: 2,
                        margin: EdgeInsets.symmetric(horizontal: compact ? 1 : 3),
                        decoration: BoxDecoration(
                          color: (steps[i].isDone || steps[i - 1].isDone)
                              ? AppColors.accent.withValues(alpha: 0.55)
                              : AppColors.border,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    _stepNode(steps[i], compact),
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

  Widget _stepNode(MatchDayStep step, bool compact) {
    final color = step.isDone
        ? AppColors.accent
        : (step.isAvailable ? AppColors.teal : AppColors.textDim);
    final current = step.isAvailable && !step.isDone;
    return Column(
      key: ValueKey('match-step-${step.id}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 14 : 16,
          height: compact ? 14 : 16,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: step.isDone ? 0.24 : 0.12),
            border: Border.all(
              color: color.withValues(alpha: current ? 0.9 : 0.55),
              width: current ? 1.6 : 1,
            ),
            boxShadow: current ? AppShadows.glow(color, 0.25) : null,
          ),
          child: Icon(
            step.isDone ? Icons.check_rounded : (current ? Icons.circle : Icons.circle_outlined),
            size: step.isDone ? (compact ? 9 : 11) : (compact ? 4 : 5),
            color: color,
          ),
        ),
        const SizedBox(height: 1),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? 62 : 84),
          child: Text(
            '${step.label}: ${step.statusLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 7.5 : 8.5,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1.1,
            ),
          ),
        ),
      ],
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

/// Модальное окно одного входящего сообщения: открывается автоматически,
/// когда автопрогон остановился из-за письма, требующего действия.
class _InboxMessageDialog extends StatelessWidget {
  const _InboxMessageDialog({
    required this.message,
    required this.index,
    required this.total,
  });

  final InboxMessage message;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final hasAction =
        message.actionType != null && message.actionType!.isNotEmpty;
    return Dialog(
      key: const ValueKey('inbox-message-dialog'),
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigher,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      _categoryLabel(message.category),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.teal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      formatDateRu(message.date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textDim),
                    ),
                  ),
                  if (total > 1)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        ArbStrings.ui_1339((index), (total)),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  IconButton(
                    key: const ValueKey('inbox-message-close-icon'),
                    onPressed: () => Navigator.of(context).pop(false),
                    tooltip: ArbStrings.close,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                message.title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.2),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    message.body,
                    style: TextStyle(fontSize: 12.5, color: AppColors.text, height: 1.4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (hasAction) ...[
                    FilledButton(
                      key: const ValueKey('inbox-message-action'),
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text(ArbStrings.inboxAction),
                    ),
                    const SizedBox(width: 8),
                  ],
                  OutlinedButton(
                    key: const ValueKey('inbox-message-close'),
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text(ArbStrings.close),
                  ),
                ],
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
                child: _KenBurns(
                  active: index == _page,
                  child: _MainNewsCard(
                    article: article,
                    compact: widget.compact,
                    onTap: () => widget.onOpen(article),
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.articles.length > 1) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              for (var i = 0; i < widget.articles.length; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: AnimatedContainer(
                    duration: reduce ? Duration.zero : AppMotion.normal,
                    curve: AppMotion.curve,
                    height: i == _page ? 5 : 3,
                    decoration: BoxDecoration(
                      color: i == _page ? AppColors.accent : AppColors.border,
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: i == _page ? AppShadows.glow(null, 0.3) : null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Медленный Ken Burns для активной новости: одноразовый конечный зум
/// 1.0 → 1.035, который не мешает `pumpAndSettle` и отключается при
/// `reduceMotion`.
class _KenBurns extends StatefulWidget {
  const _KenBurns({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<_KenBurns> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // Короткий входной зум: длинная анимация продлевала бы pumpAndSettle
    // и могла бы «прокручивать» таймеры автопрогона в тестах.
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _sync();
  }

  @override
  void didUpdateWidget(covariant _KenBurns oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active && !MotionScope.reduceMotionOf(context)) {
      _controller.forward(from: 0);
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || MotionScope.reduceMotionOf(context)) return widget.child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = Curves.easeOut.transform(_controller.value);
          return Transform.scale(
            scale: 1 + 0.035 * t,
            alignment: Alignment.centerLeft,
            child: child,
          );
        },
        child: widget.child,
      ),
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
    final urgent = article.category == 'transfer' || article.category == 'injury';
    final categoryTint = urgent ? AppColors.danger : AppColors.accent;
    return PressableScale(
      borderRadius: BorderRadius.circular(11),
      onTap: () {
        UiFeedback.instance.tap();
        onTap();
      },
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
                          color: categoryTint.withValues(alpha: urgent ? 0.22 : 0.16),
                          borderRadius: BorderRadius.circular(5),
                          border: urgent
                              ? Border.all(color: AppColors.danger.withValues(alpha: 0.45))
                              : null,
                        ),
                        child: Text(
                          urgent ? ArbStrings.hubUrgentBadge : categoryLabel(article.category),
                          style: TextStyle(
                            fontFamily: AppTypography.bodyFamily,
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                            color: categoryTint,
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

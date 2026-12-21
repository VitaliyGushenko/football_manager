import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../controllers/career_controller.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../settings/settings_screen.dart';
import '../world/club_screen.dart';
import '../world/player_screen.dart';
import 'news_opinions.dart';

import '../../l10n/arb_consts.dart';
/// Полноценный раздел «Новости»: главная публикация, фильтры, лента по датам,
/// статья целиком и другие взгляды на тот же сюжет.
class NewsScreen extends StatefulWidget {
  const NewsScreen({
    super.key,
    required this.controller,
    this.initialArticleId,
  });

  final CareerController controller;
  final String? initialArticleId;

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  String _filter = 'all';
  String? _selectedArticleId;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialArticleId;
    if (initial != null) {
      _selectedArticleId = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.markArticleRead(initial);
      });
    }
  }

  void _openArticle(NewsArticle article) {
    setState(() => _selectedArticleId = article.id);
    widget.controller.markArticleRead(article.id);
  }

  void _backToFeed() {
    setState(() => _selectedArticleId = null);
  }

  void _openClub(String clubId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: widget.controller.data,
          career: widget.controller.state,
          clubId: clubId,
          onChanged: widget.controller.commitExternalChange,
        ),
      ),
    );
  }

  void _openPlayer(String playerId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          data: widget.controller.data,
          career: widget.controller.state,
          playerId: playerId,
          onChanged: widget.controller.commitExternalChange,
        ),
      ),
    );
  }

  Future<void> _openNewsSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) {
            final state = widget.controller.state;
            final visibleFeed = state.visibleNews(widget.controller.data);
            final selected = _selectedArticleId == null
                ? null
                : _findArticle(visibleFeed, _selectedArticleId!);
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          if (selected != null) {
                            _backToFeed();
                          } else {
                            Navigator.of(context).maybePop();
                          }
                        },
                        tooltip: selected != null ? ArbStrings.ui_402 : ArbStrings.back,
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceHigh,
                          side: BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          minimumSize: const Size(36, 36),
                          maximumSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: SectionTitle(ArbStrings.ui_403, icon: Icons.newspaper_rounded),
                      ),
                      IconButton(
                        key: const ValueKey('news-settings-button'),
                        onPressed: _openNewsSettings,
                        tooltip: ArbStrings.newsSettingsOpenTooltip,
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceHigh,
                          side: BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          minimumSize: const Size(32, 32),
                          maximumSize: const Size(32, 32),
                          padding: EdgeInsets.zero,
                        ),
                        icon: Icon(Icons.tune_rounded, size: 17, color: AppColors.accent),
                      ),
                      if (state.visibleUnreadNewsCount(widget.controller.data) > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            ArbStrings.ui_1015((state.visibleUnreadNewsCount(widget.controller.data))),
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: selected == null
                        ? _buildFeed(state, visibleFeed)
                        : _buildArticle(state, selected, visibleFeed),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  NewsArticle? _findArticle(List<NewsArticle> feed, String id) {
    for (final article in feed) {
      if (article.id == id) return article;
    }
    return null;
  }

  Widget _buildFeed(CareerState state, List<NewsArticle> feed) {
    if (feed.isEmpty) {
      return Center(
        child: Text(ArbStrings.ui_243, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
      );
    }
    final main = NewsEngine.frontPageArticle(feed);
    final filtered = feed.where((article) => _matchesFilter(article, _filter)).toList(growable: false);
    final storyCounts = <String, int>{};
    for (final article in feed) {
      if (article.storyId.isEmpty) continue;
      storyCounts[article.storyId] = (storyCounts[article.storyId] ?? 0) + 1;
    }
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_filter == 'all' && main != null) ...[
            _HeroArticleCard(article: main, onTap: () => _openArticle(main)),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 30,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              child: Row(
                children: [
                  for (var index = 0; index < _filters.length; index++) ...[
                    if (index > 0) const SizedBox(width: 6),
                    Builder(
                      builder: (context) {
                        final filter = _filters[index];
                        final active = _filter == filter.$1;
                        return InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setState(() => _filter = filter.$1),
                          child: Container(
                            height: 30,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.accent.withValues(alpha: 0.16)
                                  : AppColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: active ? AppColors.accent.withValues(alpha: 0.5) : AppColors.border,
                              ),
                            ),
                            child: Text(
                              filter.$2,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: active ? AppColors.accent : AppColors.textMuted,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  ArbStrings.ui_404,
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ),
            )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              if (i == 0 || filtered[i].date != filtered[i - 1].date)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 4),
                  child: Text(
                    formatDateRu(filtered[i].date),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDim,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              _ArticleRow(
                article: filtered[i],
                storyCount: storyCounts[filtered[i].storyId] ?? 0,
                onTap: () => _openArticle(filtered[i]),
              ),
              const SizedBox(height: 6),
            ],
        ],
      ),
    );
  }

  Widget _buildArticle(CareerState state, NewsArticle article, List<NewsArticle> feed) {
    final outlet = NewsOutlets.resolve(article.outletId);
    final otherAngles = article.storyId.isEmpty
        ? const <NewsArticle>[]
        : feed
            .where((item) => item.storyId == article.storyId && item.id != article.id)
            .toList(growable: false);
    final paragraphs = article.body
        .split(RegExp(r'\n\s*\n'))
        .map((paragraph) => paragraph.trim())
        .where((paragraph) => paragraph.isNotEmpty)
        .toList(growable: false);
    final data = widget.controller.data;
    final relatedClubs = <Club>[
      for (final id in article.relatedClubIds.toSet())
        if (data.clubById(id) != null) data.clubById(id)!,
    ];
    final relatedPlayers = <Player>[
      for (final id in article.relatedPlayerIds.toSet())
        if (data.playerById(id) != null) data.playerById(id)!,
    ];
    final threadRefs = state.mediaMemory
        .threadRefs(article.threadId, excludeArticleId: article.id)
        .take(3)
        .toList(growable: false);
    return SingleChildScrollView(
      key: ValueKey(article.id),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: _backToFeed,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: Alignment.centerLeft,
                  ),
                  icon: const Icon(Icons.list_alt_rounded, size: 15),
                  label: const Text(ArbStrings.ui_242, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ),
              if (article.isRumor)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    article.confidence == null
                        ? ArbStrings.ui_405
                        : ArbStrings.ui_1016(((article.confidence! * 100).round())),
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.warning),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        outlet.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.accent),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatDateRu(article.date),
                      style: TextStyle(fontSize: 10, color: AppColors.textDim),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    outlet.kindLabel,
                    if (article.authorName.isNotEmpty) article.authorName,
                    categoryLabel(article.category),
                  ].join(' · '),
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 8),
                Text(
                  article.headline,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, height: 1.16),
                ),
                if (article.lead.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    article.lead,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(height: 1, color: AppColors.border),
                const SizedBox(height: 10),
                for (final paragraph in paragraphs) ...[
                  Text(
                    paragraph,
                    style: const TextStyle(fontSize: 12.5, height: 1.45),
                  ),
                  const SizedBox(height: 9),
                ],
                if (article.opinions.isNotEmpty) ...[
                  Container(height: 1, color: AppColors.border),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.record_voice_over_outlined, size: 14, color: AppColors.accent),
                      const SizedBox(width: 5),
                      Text(
                        ArbStrings.newsOpinionsTitle,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDim,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (var index = 0; index < article.opinions.length; index++) ...[
                    NewsOpinionCard(
                      key: ValueKey('news-opinion-${article.id}-$index'),
                      opinion: article.opinions[index],
                    ),
                    if (index < article.opinions.length - 1) const SizedBox(height: 6),
                  ],
                  const SizedBox(height: 9),
                ],
                if (relatedClubs.isNotEmpty || relatedPlayers.isNotEmpty) ...[
                  Container(height: 1, color: AppColors.border),
                  const SizedBox(height: 8),
                  Text(
                    ArbStrings.ui_406,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDim,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final club in relatedClubs)
                        EntityChip(
                          key: ValueKey('news-club-${club.id}'),
                          label: club.name,
                          leading: ClubBadge(
                            asset: club.badgeAsset,
                            name: club.name,
                            primary: colorFromHex(club.colors.primary),
                            secondary: colorFromHex(club.colors.secondary),
                            size: 16,
                          ),
                          onTap: () => _openClub(club.id),
                        ),
                      for (final player in relatedPlayers)
                        EntityChip(
                          key: ValueKey('news-player-${player.id}'),
                          label: player.shortName,
                          icon: Icons.person_outline_rounded,
                          onTap: () => _openPlayer(player.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                ],
              ],
            ),
          ),
          if (otherAngles.isNotEmpty) ...[
            const SizedBox(height: 14),
            SectionTitle(
              ArbStrings.ui_1017((otherAngles.length)),
              icon: Icons.compare_arrows_rounded,
            ),
            const SizedBox(height: 6),
            for (final other in otherAngles) ...[
              _AngleCard(article: other, onTap: () => _openArticle(other)),
              const SizedBox(height: 6),
            ],
          ],
          if (threadRefs.isNotEmpty) ...[
            const SizedBox(height: 14),
            const SectionTitle(
              ArbStrings.newsThreadTitle,
              icon: Icons.timeline_rounded,
            ),
            const SizedBox(height: 6),
            for (final ref in threadRefs) ...[
              Builder(
                builder: (context) {
                  NewsArticle? linked;
                  for (final item in feed) {
                    if (item.id == ref.articleId) {
                      linked = item;
                      break;
                    }
                  }
                  return _ThreadRefCard(
                    key: ValueKey('news-thread-${ref.articleId}'),
                    ref: ref,
                    onTap: linked == null ? null : () => _openArticle(linked!),
                  );
                },
              ),
              const SizedBox(height: 6),
            ],
          ],
        ],
      ),
    );
  }

  static const List<(String, String)> _filters = [
    ('all', ArbStrings.ui_407),
    ('match', ArbStrings.ui_408),
    ('tournaments', ArbStrings.ui_228),
    ('leaders', ArbStrings.ui_409),
    ('roundup', ArbStrings.ui_410),
    ('transfer', ArbStrings.ui_201),
    ('cup', ArbStrings.ui_90),
    ('media', ArbStrings.ui_411),
    ('club', ArbStrings.ui_177),
    ('rumor', ArbStrings.ui_412),
  ];

  bool _matchesFilter(NewsArticle article, String filter) {
    switch (filter) {
      case 'all':
        return true;
      case 'match':
        return article.category == 'match';
      case 'tournaments':
        return const {
          'forecast',
          'title_race',
          'overachiever',
          'underachiever',
          'relegation',
          'season_review',
          'league',
          'leaders',
        }.contains(article.category);
      case 'leaders':
        return article.category == 'leaders';
      case 'roundup':
        return article.category == 'roundup';
      case 'transfer':
        return article.category == 'transfer';
      case 'cup':
        return article.category == 'cup';
      case 'media':
        return article.category == 'media';
      case 'club':
        return const {'club', 'contract', 'season', 'training', 'youth', 'media', 'league'}.contains(article.category);
      case 'rumor':
        return article.isRumor;
      default:
        return true;
    }
  }
}

String categoryLabel(String category) {
  switch (category) {
    case 'match':
      return ArbStrings.ui_269;
    case 'forecast':
      return ArbStrings.ui_413;
    case 'title_race':
      return ArbStrings.ui_414;
    case 'leaders':
      return ArbStrings.ui_415;
    case 'overachiever':
      return ArbStrings.ui_416;
    case 'underachiever':
      return ArbStrings.ui_417;
    case 'relegation':
      return ArbStrings.ui_418;
    case 'season_review':
      return ArbStrings.ui_419;
    case 'roundup':
      return ArbStrings.ui_420;
    case 'transfer':
      return ArbStrings.ui_421;
    case 'cup':
      return ArbStrings.ui_422;
    case 'club':
      return ArbStrings.ui_270;
    case 'contract':
      return ArbStrings.ui_423;
    case 'season':
      return ArbStrings.ui_424;
    case 'training':
      return ArbStrings.ui_425;
    case 'youth':
      return ArbStrings.ui_426;
    case 'media':
      return ArbStrings.ui_427;
    case 'league':
      return ArbStrings.ui_428;
    default:
      return category.toUpperCase();
  }
}

class _ThreadRefCard extends StatelessWidget {
  const _ThreadRefCard({super.key, required this.ref, this.onTap});

  final MediaThreadRef ref;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final outletName = NewsOutlets.resolve(ref.outletId).name;
    return Semantics(
      button: onTap != null,
      label: '${ref.headline}, ${formatDateRu(ref.date)}, $outletName',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(
              onTap == null ? Icons.history_rounded : Icons.article_outlined,
              size: 15,
              color: onTap == null ? AppColors.textDim : AppColors.accent,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ref.headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatDateRu(ref.date)} · $outletName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.accent),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _HeroArticleCard extends StatelessWidget {
  const _HeroArticleCard({required this.article, required this.onTap});

  final NewsArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outlet = NewsOutlets.resolve(article.outletId);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    ArbStrings.ui_429,
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: AppColors.onAccent, letterSpacing: 0.3),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${outlet.name} · ${formatDateRu(article.date)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                  ),
                ),
                if (!article.isRead)
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              article.headline,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, height: 1.18),
            ),
            if (article.lead.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                article.lead,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.3),
              ),
            ],
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                ArbStrings.ui_430,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArticleRow extends StatelessWidget {
  const _ArticleRow({
    required this.article,
    required this.storyCount,
    required this.onTap,
  });

  final NewsArticle article;
  final int storyCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outlet = NewsOutlets.resolve(article.outletId);
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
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
                    color: AppColors.surfaceHigher,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    categoryLabel(article.category),
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: AppColors.teal),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${outlet.name}${article.authorName.isEmpty ? '' : ' · ${article.authorName}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                  ),
                ),
                if (article.isRumor)
                  Padding(
                    padding: EdgeInsets.only(left: 5),
                    child: Text(
                      ArbStrings.ui_405,
                      style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: AppColors.warning),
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
            const SizedBox(height: 4),
            Text(
              article.headline,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: article.isRead ? FontWeight.w700 : FontWeight.w900,
                height: 1.2,
              ),
            ),
            if (article.lead.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                article.lead,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
              ),
            ],
            if (storyCount > 1) ...[
              const SizedBox(height: 4),
              Text(
                ArbStrings.ui_1018((storyCount - 1), (_angleWord(storyCount - 1))),
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.accent),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _angleWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return ArbStrings.ui_431;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return ArbStrings.ui_432;
    return ArbStrings.ui_433;
  }
}

class _AngleCard extends StatelessWidget {
  const _AngleCard({required this.article, required this.onTap});

  final NewsArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outlet = NewsOutlets.resolve(article.outletId);
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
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
                Expanded(
                  child: Text(
                    outlet.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.accent),
                  ),
                ),
                Text(
                  categoryLabel(article.category),
                  style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.textDim),
                ),
                if (!article.isRead)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(left: 5),
                    decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              article.headline,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, height: 1.2),
            ),
            if (article.lead.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                article.lead,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../couple/application/partner_invitation_providers.dart';
import '../../household/household_data.dart';
import 'article_cards.dart';

/// Published articles are read from Supabase in the normal build. Pass
/// `--dart-define=ENABLE_RELATIONSHIP_ARTICLES=false` to hide them.
const relationshipArticlesEnabled = bool.fromEnvironment(
  'ENABLE_RELATIONSHIP_ARTICLES',
  defaultValue: true,
);

const _wordsPerMinute = 200;

/// Estimated reading minutes for Markdown [content], or null when empty.
int? readingMinutes(String? content) {
  if (content == null || content.trim().isEmpty) return null;
  final words = content
      .replaceAll(RegExp(r'[#>*_`\[\]()!]'), ' ')
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .length;
  return (words / _wordsPerMinute).ceil().clamp(1, 999);
}

/// Adds `reading_minutes_fr` and `reading_minutes_en` to each row and, for
/// the library, drops the article bodies once they have been measured.
List<Map<String, dynamic>> _withReadingTime(
  List<Map<String, dynamic>> rows, {
  required bool keepContent,
}) => [
  for (final row in rows)
    {
      for (final entry in row.entries)
        if (keepContent || !entry.key.startsWith('content_'))
          entry.key: entry.value,
      'reading_minutes_fr': readingMinutes(row['content_fr'] as String?),
      'reading_minutes_en': readingMinutes(row['content_en'] as String?),
    },
];

final publishedArticlesProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, articleId) async {
      final session = ref.watch(invitationSessionProvider);
      final client = ref.watch(householdClientProvider);
      if (session == null || client?.auth.currentUser?.id != session.uid) {
        return const [];
      }
      if (articleId != null) {
        final rows = await client!
            .from('relationship_articles')
            .select(
              'id,title_fr,title_en,summary_fr,summary_en,content_fr,content_en,category,cover_image_url,published_at',
            )
            .eq('status', 'published')
            .eq('id', articleId)
            .limit(1);
        return _withReadingTime(rows, keepContent: true);
      }
      final articles = <Map<String, dynamic>>[];
      for (var offset = 0; ; offset += 100) {
        final page = await client!
            .from('relationship_articles')
            .select(
              'id,title_fr,title_en,summary_fr,summary_en,content_fr,content_en,category,cover_image_url,published_at',
            )
            .eq('status', 'published')
            .order('published_at', ascending: false)
            .order('id')
            .range(offset, offset + 99);
        articles.addAll(_withReadingTime(page, keepContent: false));
        if (page.length < 100) return articles;
      }
    }, retry: (_, _) => null);

/// Localised article field with the French fallback.
String articleText(Map<String, dynamic> article, String field, String locale) {
  final preferred = locale == 'en' ? 'en' : 'fr';
  final fallback = preferred == 'en' ? 'fr' : 'en';
  final preferredText = article['${field}_$preferred'] as String?;
  if (preferredText != null && preferredText.trim().isNotEmpty) {
    return preferredText;
  }
  return article['${field}_$fallback'] as String? ?? '';
}

/// Reading minutes in the reader's language, falling back like [articleText].
int? articleReadingMinutes(Map<String, dynamic> article, String locale) {
  final preferred = locale == 'en' ? 'en' : 'fr';
  final fallback = preferred == 'en' ? 'fr' : 'en';
  return article['reading_minutes_$preferred'] as int? ??
      article['reading_minutes_$fallback'] as int?;
}

String _readingTime(Map<String, dynamic> article, BuildContext context) {
  final minutes = articleReadingMinutes(article, context.languageCode);
  return minutes == null ? '' : context.strings.articleMinutes(minutes);
}

String _publishedDate(Map<String, dynamic> article, BuildContext context) {
  final value = DateTime.tryParse(article['published_at'] as String? ?? '');
  if (value == null) return '';
  return DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
      .format(value.toLocal());
}

/// Dashboard preview of the newest published article.
class PublishedArticlePreview extends StatelessWidget {
  const PublishedArticlePreview(this.article, {super.key});
  final Map<String, dynamic> article;

  @override
  Widget build(BuildContext context) => FeaturedArticleCard(
    title: articleText(article, 'title', context.languageCode),
    excerpt: articleText(article, 'summary', context.languageCode),
    category: article['category'] as String,
    image: articleCoverImage(article['cover_image_url'] as String?),
    onTap: () => context.push('/articles/${article['id']}'),
  );
}

/// Original "Bibliothèque" article library connected to published articles.
class PublishedArticleLibrary extends ConsumerStatefulWidget {
  const PublishedArticleLibrary({super.key});

  @override
  ConsumerState<PublishedArticleLibrary> createState() =>
      _PublishedArticleLibraryState();
}

class _PublishedArticleLibraryState
    extends ConsumerState<PublishedArticleLibrary> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final state = ref.watch(publishedArticlesProvider(null));
    final articles = state.asData?.value ?? const [];
    final categories = articles
        .map((article) => article['category'] as String)
        .toSet();
    final category = categories.contains(_category) ? _category : null;
    void refresh() => ref.invalidate(publishedArticlesProvider(null));
    return Scaffold(
      body: Column(
        children: [
          ArticleTopBar(
            backLabel: s.back,
            title: s.articles,
            onBack: () => context.canPop() ? context.pop() : context.go('/'),
            action: Tooltip(
              message: s.authRetry,
              child: Pressable(
                onTap: refresh,
                semanticLabel: s.authRetry,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: FaIcon(
                    FontAwesomeIcons.arrowsRotate,
                    size: 14,
                    color: AppColors.gold,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: AppEntrance(
              vertical: true,
              child: RefreshIndicator(
                color: AppColors.gold,
                onRefresh: () async => refresh(),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    24,
                    24,
                    96 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    Text(s.articleLibrary, style: AppTypography.heading(24)),
                    const SizedBox(height: 8),
                    Text(
                      s.articleLibrarySubtitle.toUpperCase(),
                      style: AppTypography.label(AppColors.gray400, 10, 0.2),
                    ),
                    const SizedBox(height: 32),
                    if (categories.length > 1) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _CategoryChip(
                              label: s.householdAll,
                              selected: category == null,
                              onTap: () => setState(() => _category = null),
                            ),
                            for (final option in categories)
                              _CategoryChip(
                                label: option,
                                selected: category == option,
                                onTap: () => setState(() => _category = option),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (state.isLoading) const AppLoadingIndicator(),
                    if (state.hasError)
                      AppButton(s.authRetry, onPressed: refresh),
                    if (state.hasValue && articles.isEmpty)
                      AppEmptyState(
                        message: s.householdNoArticles,
                        faIcon: FontAwesomeIcons.bookOpen,
                      ),
                    for (final (index, article) in articles.indexed)
                      if (category == null || article['category'] == category)
                        ArticleListTile(
                          highlighted: index == 0,
                          title: articleText(
                            article,
                            'title',
                            context.languageCode,
                          ),
                          category: article['category'] as String,
                          meta: _readingTime(article, context),
                          image: articleCoverImage(
                            article['cover_image_url'] as String?,
                          ),
                          onTap: () =>
                              context.push('/articles/${article['id']}'),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: AppMotion.quick,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.navy : AppColors.paper,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.navy : AppColors.goldA(0.2),
              width: 2,
            ),
            boxShadow: selected ? AppShadows.md : null,
          ),
          child: AppLabel(
            label,
            size: 9,
            color: selected ? Colors.white : AppColors.navy,
          ),
        ),
      ),
    ),
  );
}

/// Original reader layout connected to one published article.
class PublishedArticleDetail extends ConsumerWidget {
  const PublishedArticleDetail(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final state = ref.watch(publishedArticlesProvider(id));
    final article = state.asData?.value.firstOrNull;
    void back() => context.canPop() ? context.pop() : context.go('/articles');
    final locale = context.languageCode;
    return Scaffold(
      body: Column(
        children: [
          ArticleTopBar(
            backLabel: s.articleLibrary,
            title: s.articleReading,
            onBack: back,
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                bottom: 96 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (state.isLoading) const AppLoadingIndicator(),
                if (state.hasError)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: AppButton(
                      s.authRetry,
                      onPressed: () =>
                          ref.invalidate(publishedArticlesProvider(id)),
                    ),
                  ),
                if (state.hasValue && article == null)
                  AppEmptyState(
                    message: s.householdEmpty,
                    faIcon: FontAwesomeIcons.bookOpen,
                  ),
                if (article != null)
                  AppEntrance(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ArticleHero(
                          title: articleText(article, 'title', locale),
                          category: article['category'] as String,
                          image: articleCoverImage(
                            article['cover_image_url'] as String?,
                          ),
                        ),
                        const SizedBox(height: 32),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_publishedDate(article, context).isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.only(bottom: 24),
                                  margin: const EdgeInsets.only(bottom: 24),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: AppColors.goldA(0.1),
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      AppLabel(
                                        _readingTime(article, context).isEmpty
                                            ? s.articleReading
                                            : '${_readingTime(article, context)} · ${s.read}',
                                        color: AppColors.gray400,
                                        size: 10,
                                      ),
                                      const SizedBox(width: 16),
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          color: AppColors.gold,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      AppLabel(
                                        _publishedDate(article, context),
                                        color: AppColors.gray400,
                                        size: 10,
                                      ),
                                    ],
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.fromLTRB(24, 4, 0, 4),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color: AppColors.gold,
                                      width: 4,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  articleText(article, 'summary', locale),
                                  style:
                                      AppTypography.heading(
                                        18,
                                        AppColors.navyA(0.7),
                                      ).copyWith(
                                        fontStyle: FontStyle.italic,
                                        fontWeight: FontWeight.w400,
                                        fontVariations: const [
                                          FontVariation.weight(400),
                                        ],
                                        height: 1.6,
                                      ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              MarkdownBody(
                                data: articleText(article, 'content', locale),
                                selectable: true,
                                imageBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                                styleSheet: _readerStyle(context),
                              ),
                              const SizedBox(height: 32),
                              Center(
                                child: AppLabel(
                                  s.articleEnd,
                                  color: AppColors.gray300,
                                  size: 10,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Center(
                                child: AppButton(
                                  s.articleMore,
                                  onPressed: back,
                                ),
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
        ],
      ),
    );
  }

  MarkdownStyleSheet _readerStyle(BuildContext context) {
    final body = AppTypography.body(
      14,
      AppColors.gray500,
    ).copyWith(height: 1.625);
    return MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
      p: body,
      listBullet: body,
      blockSpacing: 16,
      h1: AppTypography.heading(22),
      h2: AppTypography.heading(20),
      h3: AppTypography.heading(18),
      strong: body.copyWith(fontWeight: FontWeight.w700, color: AppColors.navy),
      blockquote: AppTypography.heading(20)
          .copyWith(fontStyle: FontStyle.italic, height: 1.6),
      blockquoteDecoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: AppColors.goldA(0.1)),
        ),
      ),
      blockquotePadding: const EdgeInsets.symmetric(
        vertical: 40,
        horizontal: 16,
      ),
      a: body.copyWith(
        color: AppColors.gold,
        decoration: TextDecoration.underline,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../couple/application/partner_invitation_providers.dart';
import '../../household/household_data.dart';

const relationshipArticlesEnabled = bool.fromEnvironment(
  'ENABLE_RELATIONSHIP_ARTICLES',
);

final publishedArticlesProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, articleId) async {
      final session = ref.watch(invitationSessionProvider);
      final client = ref.watch(householdClientProvider);
      if (session == null || client?.auth.currentUser?.id != session.uid) {
        return const [];
      }
      if (articleId != null) {
        return client!
            .from('relationship_articles')
            .select(
              'id,title_fr,title_en,summary_fr,summary_en,content_fr,content_en,category,cover_image_url',
            )
            .eq('status', 'published')
            .eq('id', articleId)
            .limit(1);
      }
      final articles = <Map<String, dynamic>>[];
      for (var offset = 0; ; offset += 100) {
        final page = await client!
            .from('relationship_articles')
            .select('id,title_fr,title_en,summary_fr,summary_en,category')
            .eq('status', 'published')
            .order('published_at', ascending: false)
            .order('id')
            .range(offset, offset + 99);
        articles.addAll(page);
        if (page.length < 100) return articles;
      }
    }, retry: (_, _) => null);

String _translation(Map<String, dynamic> article, String field, String locale) {
  final english = article['${field}_en'] as String?;
  if (locale == 'en' && english != null && english.trim().isNotEmpty) {
    return english;
  }
  return article['${field}_fr'] as String;
}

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
      body: AppPage(
        children: [
          AppHeader(
            title: s.articles,
            onBack: () => context.go('/'),
            action: IconButton(
              onPressed: refresh,
              icon: const Icon(Icons.refresh),
              tooltip: s.authRetry,
            ),
          ),
          if (categories.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(s.householdAll),
                  selected: category == null,
                  onSelected: (_) => setState(() => _category = null),
                ),
                for (final option in categories)
                  ChoiceChip(
                    label: Text(option),
                    selected: category == option,
                    onSelected: (_) => setState(() => _category = option),
                  ),
              ],
            ),
          if (state.isLoading) const AppLoadingIndicator(),
          if (state.hasError) AppButton(s.authRetry, onPressed: refresh),
          if (state.hasValue && articles.isEmpty) Text(s.householdEmpty),
          for (final article in articles)
            if (category == null || article['category'] == category)
              PublishedArticlePreview(article),
        ],
      ),
    );
  }
}

class PublishedArticlePreview extends StatelessWidget {
  const PublishedArticlePreview(this.article, {super.key});
  final Map<String, dynamic> article;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: () => context.push('/articles/${article['id']}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppLabel(article['category'] as String),
        Text(
          _translation(article, 'title', context.languageCode),
          style: AppTypography.heading(18),
        ),
        Text(_translation(article, 'summary', context.languageCode)),
      ],
    ),
  );
}

class PublishedArticleDetail extends ConsumerWidget {
  const PublishedArticleDetail(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final state = ref.watch(publishedArticlesProvider(id));
    final article = state.asData?.value.firstOrNull;
    final cover = Uri.tryParse((article?['cover_image_url'] as String?) ?? '');
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: s.articles,
            onBack: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/articles');
              }
            },
          ),
          if (state.isLoading) const AppLoadingIndicator(),
          if (state.hasError)
            AppButton(
              s.authRetry,
              onPressed: () => ref.invalidate(publishedArticlesProvider(id)),
            ),
          if (state.hasValue && article == null) Text(s.householdEmpty),
          if (article != null) ...[
            if (cover != null &&
                cover.scheme == 'https' &&
                cover.host.isNotEmpty &&
                cover.userInfo.isEmpty)
              Image.network(
                cover.toString(),
                height: 190,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            AppLabel(article['category'] as String, color: AppColors.gold),
            Text(
              _translation(article, 'title', context.languageCode),
              style: AppTypography.heading(24),
            ),
            const SizedBox(height: 10),
            Text(_translation(article, 'summary', context.languageCode)),
            const SizedBox(height: 16),
            MarkdownBody(
              data: _translation(article, 'content', context.languageCode),
              selectable: true,
              imageBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

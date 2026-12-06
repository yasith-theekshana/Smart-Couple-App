import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';

/// Returns a network image for a safe `https` cover URL, otherwise null.
ImageProvider? articleCoverImage(String? url) {
  final uri = Uri.tryParse(url ?? '');
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return NetworkImage(uri.toString());
}

/// Cover artwork; falls back to a branded royal gradient when an article has
/// no cover image.
class ArticleCover extends StatelessWidget {
  const ArticleCover({this.image, this.iconSize = 28, super.key});
  final ImageProvider? image;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyA(0.8)],
        ),
      ),
      child: Center(
        child: FaIcon(
          FontAwesomeIcons.solidHeart,
          color: AppColors.goldA(0.6),
          size: iconSize,
        ),
      ),
    );
    if (image == null) return placeholder;
    return Image(
      image: image!,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

/// Gold category badge (`bg-gold text-white text-[8px] rounded-sm`).
class ArticleCategoryBadge extends StatelessWidget {
  const ArticleCategoryBadge(this.category, {super.key});
  final String category;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.gold,
      borderRadius: BorderRadius.circular(2),
    ),
    child: AppLabel(category, color: Colors.white, size: 8),
  );
}

/// Dashboard featured article (`rounded-3xl border-2 border-gold`, `h-40`
/// image with a royal gradient, title, two-line excerpt, "Lire article").
class FeaturedArticleCard extends StatelessWidget {
  const FeaturedArticleCard({
    required this.title,
    required this.excerpt,
    required this.category,
    required this.onTap,
    this.image,
    super.key,
  });
  final String title;
  final String excerpt;
  final String category;
  final ImageProvider? image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    scale: 0.98,
    semanticLabel: title,
    child: Container(
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.gold, width: 2),
        boxShadow: AppShadows.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 160,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ArticleCover(image: image),
                Opacity(
                  opacity: 0.6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [AppColors.navyA(0.6), Colors.transparent],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  bottom: 16,
                  child: ArticleCategoryBadge(category),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.heading(18).copyWith(height: 1.25),
                ),
                const SizedBox(height: 8),
                Text(
                  excerpt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(11, AppColors.gray400),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.only(bottom: 2),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: AppColors.gold, width: 2),
                        ),
                      ),
                      child: Text(
                        context.strings.readArticle.toUpperCase(),
                        style: AppTypography.label(AppColors.navy, 10, 0.2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const FaIcon(
                      FontAwesomeIcons.arrowRight,
                      size: 8,
                      color: AppColors.navy,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Library row (`border-2 border-gold/10 rounded-2xl p-3`, 96 px thumbnail).
class ArticleListTile extends StatelessWidget {
  const ArticleListTile({
    required this.title,
    required this.category,
    required this.meta,
    required this.onTap,
    this.image,
    this.highlighted = false,
    super.key,
  });
  final String title;
  final String category;
  final String meta;

  /// Newest article: a stronger gold outline, as in the reference library.
  final bool highlighted;
  final ImageProvider? image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Pressable(
      onTap: onTap,
      scale: 0.98,
      semanticLabel: title,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.goldA(highlighted ? 0.35 : 0.1),
            width: 2,
          ),
          boxShadow: AppShadows.soft,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 96,
                height: 96,
                child: ArticleCover(image: image, iconSize: 20),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLabel(category, color: AppColors.gold, size: 8),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.heading(14).copyWith(height: 1.25),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (meta.isNotEmpty) ...[
                        AppLabel(meta, color: AppColors.gray400, size: 9),
                        const SizedBox(width: 8),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      AppLabel(
                        context.strings.read,
                        color: AppColors.gray400,
                        size: 9,
                      ),
                    ],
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

/// Reader top bar (`px-6 pt-12 pb-4 border-b border-gold/10`): gold chevron
/// back link, centred serif title.
class ArticleTopBar extends StatelessWidget {
  const ArticleTopBar({
    required this.backLabel,
    required this.title,
    required this.onBack,
    this.action,
    super.key,
  });
  final String backLabel;
  final String title;
  final VoidCallback onBack;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      24,
      MediaQuery.paddingOf(context).top + 16,
      24,
      16,
    ),
    decoration: BoxDecoration(
      color: AppColors.paper,
      border: Border(bottom: BorderSide(color: AppColors.goldA(0.1))),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Pressable(
                onTap: onBack,
                semanticLabel: backLabel,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FaIcon(
                        FontAwesomeIcons.chevronLeft,
                        size: 12,
                        color: AppColors.gold,
                      ),
                      const SizedBox(width: 8),
                      Flexible(child: AppLabel(backLabel, size: 10)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.55),
            child: Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTypography.heading(14).copyWith(letterSpacing: 1.4),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: action ?? const SizedBox(width: 40),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Reader hero (`h-60`, black gradient, badge and white serif title).
class ArticleHero extends StatelessWidget {
  const ArticleHero({
    required this.title,
    required this.category,
    this.image,
    super.key,
  });
  final String title;
  final String category;
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 240,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ArticleCover(image: image, iconSize: 40),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0x99000000), Colors.transparent],
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ArticleCategoryBadge(category),
              const SizedBox(height: 8),
              Text(
                title,
                style: AppTypography.heading(
                  24,
                  Colors.white,
                ).copyWith(height: 1.25),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

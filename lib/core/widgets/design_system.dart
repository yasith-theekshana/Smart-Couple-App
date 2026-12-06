import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';

extension LocalizedContext on BuildContext {
  AppLocalizations get strings => AppLocalizations.of(this);
  String get languageCode => Localizations.localeOf(this).languageCode;
}

// ---------------------------------------------------------------------------
// Motion primitives
// ---------------------------------------------------------------------------

/// A [Curve] that follows framer-motion's default spring
/// (stiffness 500, damping 25), normalised to settle at t = 1.
class SpringCurve extends Curve {
  const SpringCurve([this.spring = AppMotion.spring, this.seconds = 0.55]);
  final SpringDescription spring;
  final double seconds;

  @override
  double transformInternal(double t) =>
      SpringSimulation(spring, 0, 1, 0).x(t * seconds);
}

/// Replays the reference screen entrance (`opacity 0 → 1`, `x ±20 → 0`,
/// 0.4 s) whenever it is first built or its key changes.
class AppEntrance extends StatefulWidget {
  const AppEntrance({
    required this.child,
    this.offset = 20,
    this.duration = AppMotion.screen,
    this.delay = Duration.zero,
    this.vertical = false,
    this.trigger,
    super.key,
  });
  final Widget child;

  /// When this value changes the entrance replays without rebuilding the
  /// child subtree.
  final Object? trigger;
  final double offset;
  final Duration duration;
  final Duration delay;
  final bool vertical;

  @override
  State<AppEntrance> createState() => _AppEntranceState();
}

class _AppEntranceState extends State<AppEntrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void didUpdateWidget(AppEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return widget.child;
    return FadeTransition(
      opacity: _curve,
      child: AnimatedBuilder(
        animation: _curve,
        child: widget.child,
        builder: (context, child) {
          final distance = widget.offset * (1 - _curve.value);
          return Transform.translate(
            offset: widget.vertical ? Offset(0, distance) : Offset(distance, 0),
            child: child,
          );
        },
      ),
    );
  }
}

/// Tailwind `active:scale-95` press feedback (`transition-transform`,
/// 150 ms) for tappable surfaces.
///
/// When [onTap] is null and [feedback] is true, only the press animation is
/// applied, so a child button keeps handling the tap itself.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    this.onTap,
    this.scale = 0.95,
    this.semanticLabel,
    this.feedback = false,
    super.key,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final String? semanticLabel;
  final bool feedback;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final tappable = widget.onTap != null;
    final animated = tappable || widget.feedback;
    final reduced = AppMotion.reduced(context);
    Widget child = Listener(
      onPointerDown: animated ? (_) => _set(true) : null,
      onPointerUp: animated ? (_) => _set(false) : null,
      onPointerCancel: animated ? (_) => _set(false) : null,
      child: AnimatedScale(
        scale: _down && !reduced ? widget.scale : 1,
        duration: AppMotion.quick,
        curve: AppMotion.tailwindEase,
        child: widget.child,
      ),
    );
    if (tappable) {
      child = Semantics(
        button: true,
        label: widget.semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: child,
        ),
      );
    }
    return child;
  }
}

// ---------------------------------------------------------------------------
// Text
// ---------------------------------------------------------------------------

class AppLabel extends StatelessWidget {
  const AppLabel(
    this.text, {
    this.color = AppColors.navy,
    this.size = 11,
    this.textAlign,
    super.key,
  });
  final String text;
  final Color color;
  final double size;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    textAlign: textAlign,
    style: AppTypography.label(color, size),
  );
}

/// Section heading (`h3`, 11 px, gray-400, 0.2em tracking, Playfair).
class AppSectionTitle extends StatelessWidget {
  const AppSectionTitle(this.title, {this.trailing, super.key});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 16),
    child: Row(
      children: [
        Expanded(
          child: Text(title.toUpperCase(), style: AppTypography.section()),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Module header: chevron + `text-2xl font-serif font-bold text-royal`.
class AppHeader extends StatelessWidget {
  const AppHeader({
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.subtitleIcon,
    this.action,
    this.back = true,
    this.onBack,
    super.key,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final FaIconData? subtitleIcon;
  final Widget? action;
  final bool back;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Row(
      children: [
        if (back) ...[
          Tooltip(
            message: context.strings.back,
            child: Pressable(
              semanticLabel: context.strings.back,
              onTap:
                  onBack ??
                  () => context.canPop() ? context.pop() : context.go('/'),
              child: const SizedBox(
                width: 28,
                height: 40,
                child: Center(
                  child: FaIcon(
                    FontAwesomeIcons.chevronLeft,
                    size: 16,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null)
                AppLabel(eyebrow!, color: AppColors.gold, size: 10),
              Text(title, style: AppTypography.heading(24)),
              if (subtitle != null)
                Row(
                  children: [
                    if (subtitleIcon != null) ...[
                      FaIcon(subtitleIcon, size: 10, color: AppColors.gold),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: AppLabel(
                        subtitle!,
                        color: AppColors.gold,
                        size: 10,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        ?action,
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

/// Scrollable page body with the reference padding (`px-6 pt-4 pb-8`).
class AppPage extends StatelessWidget {
  const AppPage({required this.children, this.controller, super.key});
  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final inset = (constraints.maxWidth - 560).clamp(0.0, 2000.0) / 2;
        return ListView(
          controller: controller,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page + inset,
            16,
            AppSpacing.page + inset,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: children,
        );
      },
    ),
  );
}

/// White card with the reference's `border-2 border-gold rounded-2xl
/// shadow-soft` treatment.
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
    this.color = AppColors.paper,
    this.border = AppColors.gold,
    this.borderWidth = 2,
    this.radius = AppSpacing.radius,
    this.shadow = AppShadows.soft,
    this.pressScale = 0.98,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color border;
  final double borderWidth;
  final double radius;
  final List<BoxShadow> shadow;
  final double pressScale;

  @override
  Widget build(BuildContext context) {
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: borderWidth),
        boxShadow: shadow,
      ),
      child: Padding(padding: padding, child: child),
    );
    return onTap == null
        ? card
        : Pressable(onTap: onTap, scale: pressScale, child: card);
  }
}

/// Small rounded tile used for icons (`w-10 h-10 rounded-xl bg-royal/5`).
class AppIconTile extends StatelessWidget {
  const AppIconTile(
    this.icon, {
    this.size = 40,
    this.iconSize = 18,
    this.background,
    this.color = AppColors.navy,
    this.radius = 12,
    super.key,
  });
  final FaIconData icon;
  final double size;
  final double iconSize;
  final Color? background;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background ?? AppColors.navyA(0.05),
      borderRadius: BorderRadius.circular(radius),
    ),
    alignment: Alignment.center,
    child: FaIcon(icon, size: iconSize, color: color),
  );
}

/// Rounded pill (`px-3 py-1 rounded-full`) used for badges.
class AppPill extends StatelessWidget {
  const AppPill(
    this.text, {
    this.icon,
    this.color = AppColors.gold,
    this.background,
    super.key,
  });
  final String text;
  final FaIconData? icon;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: background ?? color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          FaIcon(icon, size: 8, color: color),
          const SizedBox(width: 8),
        ],
        Flexible(child: AppLabel(text, color: color, size: 8)),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Buttons and fields
// ---------------------------------------------------------------------------

enum AppButtonTone { navy, gold }

/// Primary action: `py-4 rounded-2xl text-[10px] font-bold uppercase
/// tracking-widest shadow-xl`. Outlined actions use `border-2`.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    required this.onPressed,
    this.icon,
    this.outlined = false,
    this.compact = false,
    this.tone = AppButtonTone.navy,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined;
  final bool compact;
  final AppButtonTone tone;

  @override
  Widget build(BuildContext context) {
    final fill = tone == AppButtonTone.gold ? AppColors.gold : AppColors.navy;
    final content = compact && icon != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15),
              const SizedBox(height: 3),
              Text(label.toUpperCase(), textAlign: TextAlign.center),
            ],
          )
        : Text(label.toUpperCase(), textAlign: TextAlign.center);
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, compact ? 44 : 52)),
      elevation: const WidgetStatePropertyAll(0),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: compact ? 4 : 20, vertical: 12),
      ),
      textStyle: WidgetStatePropertyAll(
        AppTypography.label(AppColors.navy, compact ? 8 : 10),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: .08)),
    );
    final button = outlined
        ? OutlinedButton(
            onPressed: onPressed,
            style: style.copyWith(
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? AppColors.navyA(0.4)
                    : AppColors.navy,
              ),
              side: const WidgetStatePropertyAll(
                BorderSide(color: AppColors.gold, width: 2),
              ),
            ),
            child: content,
          )
        : FilledButton(
            onPressed: onPressed,
            style: style.copyWith(
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? AppColors.gray100
                    : fill,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? AppColors.gray400
                    : Colors.white,
              ),
            ),
            child: content,
          );
    final shadowed = outlined || onPressed == null
        ? button
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: AppShadows.lg,
            ),
            child: button,
          );
    return Pressable(feedback: onPressed != null, child: shadowed);
  }
}

/// Field label above inputs: `text-[10px] font-bold text-gray-400
/// uppercase tracking-widest ml-1`.
class AppFieldLabel extends StatelessWidget {
  const AppFieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: AppLabel(text, color: AppColors.gray400, size: 10),
  );
}

class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.label,
    required this.controller,
    this.validator,
    this.keyboard,
    this.obscure = false,
    this.suffixIcon,
    this.enabled = true,
    this.lines = 1,
    this.hint,
    this.autofillHints,
    this.textInputAction,
    super.key,
  });
  final String label;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffixIcon;
  final bool enabled;
  final int lines;
  final String? hint;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      AppFieldLabel(label),
      TextFormField(
        controller: controller,
        validator: validator,
        errorBuilder: (_, error) => Text(error, overflow: TextOverflow.visible),
        keyboardType: keyboard,
        obscureText: obscure,
        maxLines: lines,
        enabled: enabled,
        autofillHints: autofillHints,
        textInputAction: textInputAction,
        style: AppTypography.body(14, AppColors.navy, FontWeight.w700),
        decoration: InputDecoration(
          hintText: hint,
          suffixIcon: suffixIcon,
          semanticCounterText: label,
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// States
// ---------------------------------------------------------------------------

/// Empty state: large pale icon and a `text-[10px] font-bold text-gray-300
/// uppercase tracking-widest` caption (`py-12`).
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    this.message,
    this.icon,
    this.faIcon = FontAwesomeIcons.receipt,
    super.key,
  });
  final String? message;
  final IconData? icon;
  final FaIconData faIcon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
    child: Column(
      children: [
        if (icon != null)
          Icon(icon, color: AppColors.gray200, size: 36)
        else
          FaIcon(faIcon, color: AppColors.gray200, size: 36),
        const SizedBox(height: 16),
        AppLabel(
          message ?? context.strings.empty,
          color: AppColors.gray300,
          size: 10,
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class AppLoadingIndicator extends StatelessWidget {
  const AppLoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 16),
    child: Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(color: AppColors.gold, strokeWidth: 3),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Modals and sheets
// ---------------------------------------------------------------------------

/// Centred modal: `bg-white rounded-[40px] p-8 shadow-2xl border-4
/// border-gold`, shown over a `royal/80` blurred backdrop.
class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.title,
    required this.child,
    required this.actions,
    this.icon,
    this.subtitle,
    this.accentColor,
    super.key,
  });
  final String title;
  final Widget child;
  final List<Widget> actions;
  final FaIconData? icon;
  final String? subtitle;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.paper,
    insetPadding: const EdgeInsets.all(24),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(40),
      side: const BorderSide(color: AppColors.gold, width: 4),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 384),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (icon != null) ...[
              Center(
                child: AppIconTile(
                  icon!,
                  size: 64,
                  iconSize: 24,
                  radius: 16,
                  color: accentColor ?? AppColors.gold,
                  background:
                      accentColor?.withValues(alpha: 0.1) ??
                      AppColors.goldA(0.1),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTypography.heading(20)
                  .copyWith(color: accentColor, letterSpacing: 2, height: 1.3),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              AppLabel(
                subtitle!,
                color: AppColors.gray400,
                size: 10,
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            DefaultTextStyle.merge(
              style: AppTypography.body(13, AppColors.navy),
              textAlign: TextAlign.center,
              child: child,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                for (final action in actions) ...[
                  if (action != actions.first) const SizedBox(width: 12),
                  Expanded(child: action),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Shows a centred modal with the reference transition (backdrop fade,
/// panel `scale .9 → 1` and fade).
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool dismissible = true,
  double backdropBlur = 12,
  double backdropOpacity = 0.8,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: dismissible,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.transparent,
  transitionDuration: AppMotion.fade,
  pageBuilder: (context, _, _) => builder(context),
  transitionBuilder: (context, animation, _, child) {
    final reduced = AppMotion.reduced(context);
    final fade = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: FadeTransition(
              opacity: fade,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: backdropBlur,
                  sigmaY: backdropBlur,
                ),
                child: ColoredBox(color: AppColors.navyA(backdropOpacity)),
              ),
            ),
          ),
        ),
        FadeTransition(
          opacity: fade,
          child: reduced
              ? child
              : ScaleTransition(
                  scale: Tween(begin: 0.9, end: 1.0).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: const SpringCurve(),
                      reverseCurve: Curves.easeIn,
                    ),
                  ),
                  child: child,
                ),
        ),
      ],
    );
  },
);

/// Bottom sheet: `bg-white rounded-t-[40px] p-8 shadow-premium border-t-4
/// border-gold`, sliding up from `y: 100%` with framer's default spring over
/// a `royal/40` blurred backdrop.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double topBorder = 4,
  bool dismissible = true,
}) => Navigator.of(context, rootNavigator: true).push<T>(
  _AppSheetRoute<T>(
    builder: builder,
    topBorder: topBorder,
    dismissible: dismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  ),
);

class _AppSheetRoute<T> extends PopupRoute<T> {
  _AppSheetRoute({
    required this.builder,
    required this.topBorder,
    required this.dismissible,
    required this.barrierLabel,
  });
  final WidgetBuilder builder;
  final double topBorder;
  final bool dismissible;

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => dismissible;

  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 550);

  @override
  Duration get reverseTransitionDuration => AppMotion.fade;

  @override
  Widget buildPage(context, animation, secondaryAnimation) {
    final media = MediaQuery.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: dismissible ? () => Navigator.maybePop(context) : null,
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: const Interval(0, 0.55, curve: Curves.easeOut),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: ColoredBox(color: AppColors.navyA(0.4)),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, child) {
              final reduced = AppMotion.reduced(context);
              final value = reduced
                  ? 1.0
                  : animation.status == AnimationStatus.reverse
                  ? Curves.easeIn.transform(animation.value)
                  : const SpringCurve().transform(animation.value);
              return FractionalTranslation(
                translation: Offset(0, 1 - value),
                child: child,
              );
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: media.size.height * 0.9,
                maxWidth: 560,
              ),
              child: Material(
                color: AppColors.paper,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(40)),
                ),
                clipBehavior: Clip.antiAlias,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    border: Border(
                      top: BorderSide(color: AppColors.gold, width: topBorder),
                    ),
                    boxShadow: AppShadows.premium,
                  ),
                  child: Padding(
                    padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        32,
                        24,
                        32,
                        32 + media.padding.bottom,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 48,
                              height: 6,
                              margin: const EdgeInsets.only(bottom: 32),
                              decoration: BoxDecoration(
                                color: AppColors.gray100,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          Builder(builder: builder),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Sheet title block: serif uppercase title with a gray step caption.
class AppSheetTitle extends StatelessWidget {
  const AppSheetTitle(this.title, {this.caption, super.key});
  final String title;
  final String? caption;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 32),
    child: Column(
      children: [
        Text(
          title.toUpperCase(),
          textAlign: TextAlign.center,
          style: AppTypography.heading(20).copyWith(letterSpacing: 2),
        ),
        if (caption != null) ...[
          const SizedBox(height: 8),
          AppLabel(
            caption!,
            color: AppColors.gray400,
            size: 10,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    ),
  );
}

/// The full-width "cancel" link under sheet actions.
class AppSheetCancel extends StatelessWidget {
  const AppSheetCancel({this.onPressed, this.label, super.key});
  final VoidCallback? onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: TextButton(
      onPressed: onPressed ?? () => Navigator.maybePop(context),
      child: AppLabel(
        label ?? context.strings.cancel,
        color: AppColors.gray300,
        size: 10,
      ),
    ),
  );
}

/// Segmented choice used inside forms (`py-3 rounded-xl text-[9px]`,
/// selected `bg-royal text-white shadow-md`, otherwise `bg-bgGray
/// text-royal/40`).
class AppChoiceChips<T> extends StatelessWidget {
  const AppChoiceChips({
    required this.options,
    required this.value,
    required this.onChanged,
    this.selectedColor = AppColors.navy,
    super.key,
  });
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final Color selectedColor;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 12,
    children: [
      for (final (option, label) in options)
        LayoutBuilder(
          builder: (context, _) {
            final selected = option == value;
            return Pressable(
              onTap: onChanged == null ? null : () => onChanged!(option),
              semanticLabel: label,
              child: AnimatedContainer(
                duration: AppMotion.quick,
                constraints: const BoxConstraints(minWidth: 80),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: selected ? selectedColor : AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: selected ? AppShadows.md : null,
                ),
                child: AppLabel(
                  label,
                  size: 9,
                  textAlign: TextAlign.center,
                  color: selected ? Colors.white : AppColors.navyA(0.4),
                ),
              ),
            );
          },
        ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Navigation
// ---------------------------------------------------------------------------

/// Bottom navigation of the reference (`h-24 bg-[#FFF9E5] border-t
/// border-gold/10`), with the scaled selected item, `royal/10` icon box,
/// fading label and the sliding `nav-dot`.
class AppBottomNavigation extends StatelessWidget {
  const AppBottomNavigation({
    required this.index,
    required this.onSelect,
    super.key,
  });
  final int index;
  final ValueChanged<int> onSelect;

  static const icons = [
    FontAwesomeIcons.solidHouse,
    FontAwesomeIcons.wallet,
    FontAwesomeIcons.cartShopping,
    FontAwesomeIcons.solidCalendarDays,
    FontAwesomeIcons.broom,
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final labels = [s.home, s.finance, s.shopping, s.agenda, s.tasks];
    final reduced = AppMotion.reduced(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.cream,
        border: Border(top: BorderSide(color: AppColors.goldA(0.1))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 96,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = constraints.maxWidth / icons.length;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < icons.length; i++)
                          Expanded(
                            child: _NavItem(
                              icon: icons[i],
                              label: labels[i],
                              selected: i == index,
                              onTap: () => onSelect(i),
                            ),
                          ),
                      ],
                    ),
                    AnimatedPositioned(
                      duration: reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 550),
                      curve: const SpringCurve(),
                      left: slot * index + slot / 2 - 2,
                      bottom: 6,
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                          color: AppColors.navy,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final FaIconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: label,
    excludeSemantics: true,
    child: Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.1 : 1,
          duration: AppMotion.nav,
          curve: AppMotion.tailwindEase,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: AppMotion.quick,
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: selected ? AppColors.navyA(0.1) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(
                    end: selected ? AppColors.navy : AppColors.gold,
                  ),
                  duration: AppMotion.nav,
                  builder: (context, color, _) =>
                      FaIcon(icon, size: 18, color: color),
                ),
              ),
              const SizedBox(height: 6),
              AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: AppMotion.nav,
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  softWrap: false,
                  style: AppTypography.label(AppColors.navy, 8),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

String? requiredText(BuildContext context, String? value) =>
    value == null || value.trim().isEmpty
    ? context.strings.requiredField
    : null;

String? emailError(BuildContext context, String? value) =>
    requiredText(context, value) ??
    (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value!.trim())
        ? null
        : context.strings.invalidEmail);

double? parseAmount(String? value) =>
    double.tryParse((value ?? '').trim().replaceAll(',', '.'));

String euro(BuildContext context, num amount) {
  final value = amount.toStringAsFixed(2);
  return context.languageCode == 'fr'
      ? '${value.replaceAll('.', ',')} €'
      : '€$value';
}

Future<bool> confirmDelete(BuildContext context, {String? message}) async {
  final s = context.strings;
  return await showAppDialog<bool>(
        context: context,
        builder: (context) => AppDialog(
          title: s.delete,
          icon: FontAwesomeIcons.solidTrashCan,
          actions: [
            AppButton(
              s.cancel,
              outlined: true,
              onPressed: () => Navigator.pop(context, false),
            ),
            AppButton(
              s.delete,
              tone: AppButtonTone.gold,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
          child: Text(message ?? s.deleteConfirm),
        ),
      ) ??
      false;
}

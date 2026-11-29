import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import 'design_system.dart';

const smartCoupleLogo = 'assets/images/smartcouple-icon.png';

/// The original SmartCouple logo image.
class AppLogo extends StatelessWidget {
  const AppLogo({this.size = 64, super.key});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    smartCoupleLogo,
    width: size,
    height: size,
    fit: BoxFit.contain,
    semanticLabel: 'SmartCouple',
  );
}

/// Brand lock-up from the reference splash: logo, gold "SMART" and royal
/// "COUPLE" in Playfair Display (`text-3xl tracking-tighter`), the gold bar
/// and the tagline (`text-[10px] text-gray-300 tracking-[0.3em]`).
///
/// When [animate] is set the lock-up plays the splash motion:
/// `scale .8 → 1.1`, `opacity 0 → 1`, 1.5 s ease-out.
class BrandMark extends StatefulWidget {
  const BrandMark({this.animate = false, this.showTagline = true, super.key});
  final bool animate;
  final bool showTagline;

  @override
  State<BrandMark> createState() => _BrandMarkState();
}

class _BrandMarkState extends State<BrandMark>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    value: widget.animate ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mark = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Color(0x1a000000),
                blurRadius: 8,
                offset: Offset(0, 4),
              ),
            ],
            shape: BoxShape.circle,
          ),
          child: const AppLogo(),
        ),
        const SizedBox(height: 16),
        Text.rich(
          const TextSpan(
            children: [
              TextSpan(text: 'SMART'),
              TextSpan(
                text: 'COUPLE',
                style: TextStyle(color: AppColors.navy),
              ),
            ],
          ),
          semanticsLabel: 'SmartCouple',
          textAlign: TextAlign.center,
          style: AppTypography.heading(
            30,
            AppColors.gold,
          ).copyWith(letterSpacing: -1.5, height: 1.2),
        ),
        const SizedBox(height: 8),
        Container(
          width: 48,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.gold,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        if (widget.showTagline) ...[
          const SizedBox(height: 24),
          Text(
            context.strings.tagline.toUpperCase(),
            textAlign: TextAlign.center,
            style: AppTypography.label(AppColors.gray300, 10, 0.3),
          ),
        ],
      ],
    );
    if (!widget.animate || AppMotion.reduced(context)) return mark;
    final curve = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    return FadeTransition(
      opacity: curve,
      child: ScaleTransition(
        scale: Tween(begin: 0.8, end: 1.1).animate(curve),
        child: mark,
      ),
    );
  }
}

/// Cold-start splash overlay: the reference shows the animated brand mark on
/// white for 2 s, then fades it out while the app appears beneath.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({required this.child, this.enabled = true, super.key});
  final Widget child;
  final bool enabled;

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash> {
  late bool _visible = widget.enabled;
  bool _removed = false;

  @override
  void initState() {
    super.initState();
    if (_visible) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _visible = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _removed) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_visible,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: AppMotion.fade,
              onEnd: () {
                if (!_visible && mounted) setState(() => _removed = true);
              },
              child: const ColoredBox(
                color: AppColors.paper,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 40),
                    child: BrandMark(animate: true),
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

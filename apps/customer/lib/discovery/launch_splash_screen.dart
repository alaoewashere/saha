import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../brand/saha_brand_lockup.dart';
import '../l10n/app_localizations.dart';
import '../theme/palette.dart';

class LaunchSplashScreen extends StatefulWidget {
  const LaunchSplashScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<LaunchSplashScreen> createState() => _LaunchSplashScreenState();
}

class _LaunchSplashScreenState extends State<LaunchSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  Timer? _timer;
  bool _started = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reducedMotion = MediaQuery.of(context).disableAnimations;
    _reduceMotion = reducedMotion;
    final duration = reducedMotion
        ? const Duration(milliseconds: 300)
        : const Duration(milliseconds: 1500);
    _animation.duration = duration;
    _animation.forward();
    _timer = Timer(duration, widget.onFinished);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final background = SahaColors.dark['background']!;
    final accent = SahaColors.dark['primary']!;
    final white = SahaColors.dark['ink']!;
    final muted = SahaColors.dark['muted']!;

    return Scaffold(
      backgroundColor: background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _SplashPitchPainter(
              color: white.withValues(alpha: .14),
            ),
          ),
          Center(
            child: AnimatedBuilder(
              animation: _animation,
              builder: (context, _) {
                final progress = Curves.easeInOutCubic.transform(
                  _animation.value,
                );
                final entrance = Curves.easeOutCubic.transform(
                  (progress / .72).clamp(0.0, 1.0),
                );
                return Opacity(
                  opacity: _reduceMotion ? progress : entrance,
                  child: Transform.scale(
                    scale: _reduceMotion ? 1 : .96 + .04 * entrance,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SahaBrandLockup(width: 224, darkVariant: true),
                        const SizedBox(height: 18),
                        Opacity(
                          opacity: ((progress - .3) / .35).clamp(0.0, 1.0),
                          child: Text(
                            t.splashTagline,
                            style: TextStyle(color: muted, fontSize: 14),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 30),
                        SizedBox(
                          width: 108,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 3,
                              color: accent,
                              backgroundColor: white.withValues(alpha: .16),
                            ),
                          ),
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
    );
  }
}

class _SplashPitchPainter extends CustomPainter {
  const _SplashPitchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final top = size.height - 210;
    final bounds = Rect.fromLTWH(
      size.width * .08,
      top,
      size.width * .84,
      250,
    );
    canvas.drawRect(bounds, paint);
    canvas.drawLine(
      Offset(bounds.center.dx, bounds.top),
      Offset(bounds.center.dx, bounds.bottom),
      paint,
    );
    canvas.drawCircle(Offset(bounds.center.dx, bounds.top + 125), 44, paint);
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(bounds.center.dx, bounds.bottom),
        radius: 70,
      ),
      math.pi,
      math.pi,
      false,
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(bounds.left + 48, bounds.top + 75, bounds.width - 96, 175),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SplashPitchPainter oldDelegate) =>
      oldDelegate.color != color;
}

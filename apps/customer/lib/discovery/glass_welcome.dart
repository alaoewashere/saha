import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';

/// Presentation only: authentication and navigation remain owned by WelcomeScreen.
class GlassWelcome extends StatefulWidget {
  const GlassWelcome({
    super.key,
    required this.header,
    required this.actions,
    this.skipIntro = false,
  });

  final Widget header;
  final Widget actions;
  final bool skipIntro;

  @override
  State<GlassWelcome> createState() => _GlassWelcomeState();
}

class _GlassWelcomeState extends State<GlassWelcome>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
    value: widget.skipIntro ? 1 : 0,
  );
  late bool _revealed = widget.skipIntro;
  bool _settling = false;
  Offset _offset = Offset.zero;

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(covariant GlassWelcome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.skipIntro && !oldWidget.skipIntro) {
      _progress.value = 1;
      _revealed = true;
      _settling = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion && _settling) {
      _progress.value = 1;
      _revealed = true;
      _settling = false;
    }
  }

  Future<void> _enter() async {
    if (_settling || _revealed) return;
    HapticFeedback.selectionClick();
    setState(() => _settling = true);
    if (_reduceMotion) {
      _progress.value = 1;
    } else {
      try {
        await _progress.animateTo(1, curve: Curves.easeOutCubic).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) {
      setState(() {
        _revealed = true;
        _settling = false;
      });
    }
  }

  void _resetSwipe() {
    if (_settling || _revealed) return;
    if (_reduceMotion) {
      _progress.value = 0;
    } else {
      _progress.animateBack(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final titleStyle = TextStyle(
      fontFamily: rtl ? null : 'Georgia',
      fontFamilyFallback: const ['Times New Roman'],
      fontSize: 40,
      height: 1.12,
      fontWeight: FontWeight.w400,
      letterSpacing: rtl ? 0 : -1.5,
      color: c.onSurface,
    );
    final duration = _reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 650);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            widget.header,
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Scrolling is preferable to clipping on SE or large text sizes.
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(16) / 16;
                  final height = math.max(
                    constraints.maxHeight,
                    (_revealed ? 740.0 : 560.0) * math.max(1.0, textScale),
                  );
                  final width = constraints.maxWidth;
                  final startY = height - 160;
                  final endY = height * .26;
                  final travel = startY - endY;
                  final bubbleSize = 112.0;
                  void moveBubble(Offset delta) {
                    setState(() {
                      _offset = Offset(
                        (_offset.dx + delta.dx).clamp(
                          -math.max(0.0, width / 2 - 68),
                          math.max(0.0, width / 2 - 68),
                        ),
                        (_offset.dy + delta.dy).clamp(
                          68 - endY,
                          height * .38 - endY,
                        ),
                      );
                    });
                  }

                  return SingleChildScrollView(
                    child: SizedBox(
                      height: height,
                      child: AnimatedBuilder(
                        animation: _progress,
                        builder: (context, _) {
                          final p = _progress.value;
                          final y = ui.lerpDouble(startY, endY, p)!;
                          return Stack(
                            children: [
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        center: const Alignment(.7, -.6),
                                        radius: 1.2,
                                        colors: [
                                          c.primary.withValues(alpha: .09),
                                          c.surface.withValues(alpha: 0),
                                        ],
                                      ),
                                    ),
                                    child: CustomPaint(
                                      painter: _PitchPainter(c.outlineVariant),
                                    ),
                                  ),
                                ),
                              ),
                              if (!_revealed)
                                Positioned(
                                  top: height * .12,
                                  left: 24,
                                  right: 24,
                                  child: ExcludeSemantics(
                                    excluding: _settling,
                                    child: Opacity(
                                      opacity: 1 - p,
                                      child: Column(
                                        children: [
                                          Text(
                                            t.glassIntroEyebrow,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: c.primary,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: rtl ? 0 : 2,
                                            ),
                                          ),
                                          const SizedBox(height: 22),
                                          Text(
                                            t.glassIntroTitle,
                                            textAlign: TextAlign.center,
                                            style: titleStyle,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            t.glassIntroSubtitle,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: c.onSurfaceVariant,
                                              fontSize: 15,
                                              height: 1.6,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (_revealed) ...[
                                for (final (i, icon) in [
                                  Icons.sports_soccer_outlined,
                                  Icons.emoji_events_outlined,
                                  Icons.location_on_outlined,
                                  Icons.calendar_month_outlined,
                                  Icons.schedule_outlined,
                                ].indexed)
                                  Positioned(
                                    left:
                                        width / 2 +
                                        [-105.0, 35.0, 90.0, -38.0, -125.0][i] -
                                        24,
                                    top:
                                        endY +
                                        [-60.0, -115.0, -15.0, -130.0, 30.0][i],
                                    child: _Reveal(
                                      delay: Duration(milliseconds: i * 60),
                                      reduceMotion: _reduceMotion,
                                      child: ExcludeSemantics(
                                        child: Container(
                                          width: [
                                            58.0,
                                            46.0,
                                            50.0,
                                            36.0,
                                            38.0,
                                          ][i],
                                          height: [
                                            58.0,
                                            46.0,
                                            50.0,
                                            36.0,
                                            38.0,
                                          ][i],
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: c.primaryContainer,
                                            border: Border.all(
                                              color: c.outlineVariant,
                                            ),
                                          ),
                                          child: Icon(
                                            icon,
                                            size: 25,
                                            color: c.onPrimaryContainer,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  top: height * .43,
                                  left: 24,
                                  right: 24,
                                  child: _Reveal(
                                    reduceMotion: _reduceMotion,
                                    child: Column(
                                      children: [
                                        Semantics(
                                          header: true,
                                          liveRegion: true,
                                          child: Text(
                                            t.glassMeet,
                                            textAlign: TextAlign.center,
                                            style: titleStyle,
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        Text(
                                          t.glassMeetSubtitle,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: c.onSurfaceVariant,
                                            fontSize: 15,
                                            height: 1.6,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 20,
                                  left: 22,
                                  right: 22,
                                  child: _Reveal(
                                    reduceMotion: _reduceMotion,
                                    delay: const Duration(milliseconds: 120),
                                    child: widget.actions,
                                  ),
                                ),
                              ],
                              Positioned(
                                left: width / 2 - bubbleSize / 2 + _offset.dx,
                                top: y - bubbleSize / 2 + _offset.dy,
                                child: Semantics(
                                  button: true,
                                  label: _revealed
                                      ? t.glassMoveBubble
                                      : t.glassSwipe,
                                  onTap: _revealed ? null : _enter,
                                  child: FocusableActionDetector(
                                    shortcuts: const {
                                      SingleActivator(LogicalKeyboardKey.enter):
                                          ActivateIntent(),
                                      SingleActivator(LogicalKeyboardKey.space):
                                          ActivateIntent(),
                                      SingleActivator(
                                        LogicalKeyboardKey.arrowUp,
                                      ): DirectionalFocusIntent(
                                        TraversalDirection.up,
                                      ),
                                      SingleActivator(
                                        LogicalKeyboardKey.arrowDown,
                                      ): DirectionalFocusIntent(
                                        TraversalDirection.down,
                                      ),
                                      SingleActivator(
                                        LogicalKeyboardKey.arrowLeft,
                                      ): DirectionalFocusIntent(
                                        TraversalDirection.left,
                                      ),
                                      SingleActivator(
                                        LogicalKeyboardKey.arrowRight,
                                      ): DirectionalFocusIntent(
                                        TraversalDirection.right,
                                      ),
                                    },
                                    actions: {
                                      ActivateIntent:
                                          CallbackAction<ActivateIntent>(
                                            onInvoke: (_) {
                                              _enter();
                                              return null;
                                            },
                                          ),
                                      DirectionalFocusIntent:
                                          CallbackAction<
                                            DirectionalFocusIntent
                                          >(
                                            onInvoke: (intent) {
                                              if (!_revealed) {
                                                if (intent.direction ==
                                                    TraversalDirection.up) {
                                                  _enter();
                                                }
                                              } else {
                                                moveBubble(
                                                  switch (intent.direction) {
                                                    TraversalDirection.up =>
                                                      const Offset(0, -16),
                                                    TraversalDirection.down =>
                                                      const Offset(0, 16),
                                                    TraversalDirection.left =>
                                                      const Offset(-16, 0),
                                                    TraversalDirection.right =>
                                                      const Offset(16, 0),
                                                  },
                                                );
                                              }
                                              return null;
                                            },
                                          ),
                                    },
                                    child: GestureDetector(
                                      key: const ValueKey(
                                        'welcome-glass-bubble',
                                      ),
                                      excludeFromSemantics: true,
                                      onTap: _revealed ? null : _enter,
                                      onPanStart: (_) {
                                        if (!_settling && !_revealed) {
                                          _progress.stop();
                                        }
                                      },
                                      onPanUpdate: (details) {
                                        if (_revealed) {
                                          moveBubble(details.delta);
                                        } else if (!_settling) {
                                          _progress.value =
                                              (_progress.value -
                                                      details.delta.dy / travel)
                                                  .clamp(0, 1);
                                        }
                                      },
                                      onPanEnd: (_) {
                                        if (_revealed || _settling) return;
                                        if (_progress.value > .42) {
                                          _enter();
                                        } else {
                                          _resetSwipe();
                                        }
                                      },
                                      onPanCancel: _resetSwipe,
                                      child: AnimatedScale(
                                        scale: _revealed ? 1 : 1 + p * .35,
                                        duration: _revealed
                                            ? duration
                                            : Duration.zero,
                                        child: _GlassBubble(
                                          title: t.glassMeet,
                                          titleOpacity: _revealed
                                              ? 0
                                              : .18 + p * .82,
                                          duration: duration,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (!_revealed && !_settling)
                                Positioned(
                                  bottom: 24,
                                  left: 24,
                                  right: 24,
                                  child: TextButton(
                                    key: const ValueKey('welcome-enter'),
                                    onPressed: _enter,
                                    child: Column(
                                      children: [
                                        const Icon(
                                          Icons
                                              .keyboard_double_arrow_up_rounded,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          t.glassSwipe,
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          t.glassTap,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: c.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassBubble extends StatelessWidget {
  const _GlassBubble({
    required this.title,
    required this.titleOpacity,
    required this.duration,
  });
  final String title;
  final double titleOpacity;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 112,
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-.65, -.7),
                colors: [
                  Colors.white.withValues(alpha: .8),
                  Colors.white.withValues(alpha: .08),
                  c.primary.withValues(alpha: .2),
                ],
                stops: const [0, .55, 1],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: .75)),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.all(5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c.primary.withValues(alpha: .15),
                        width: 2,
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
                Icon(
                  Icons.sports_soccer_outlined,
                  size: 58,
                  color: c.primary.withValues(alpha: .12),
                ),
                AnimatedOpacity(
                  opacity: titleOpacity,
                  duration: duration,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: ExcludeSemantics(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Georgia',
                          fontSize: 23,
                          height: 1.1,
                          color: c.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.child,
    required this.reduceMotion,
    this.delay = Duration.zero,
  });
  final Widget child;
  final bool reduceMotion;
  final Duration delay;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
    duration: reduceMotion
        ? Duration.zero
        : Duration(milliseconds: 650 + delay.inMilliseconds),
    builder: (context, value, child) {
      final start = delay.inMilliseconds / (650 + delay.inMilliseconds);
      final progress = reduceMotion
          ? 1.0
          : Curves.easeOutCubic.transform(
              ((value - start) / (1 - start)).clamp(0, 1),
            );
      return Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - progress)),
          child: child,
        ),
      );
    },
    child: child,
  );
}

class _PitchPainter extends CustomPainter {
  const _PitchPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.save();
    canvas.translate(size.width / 2, size.height * .4);
    canvas.rotate(-.3);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * .82,
      height: size.height * .63,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(100)),
      paint,
    );
    canvas.drawLine(Offset(rect.left, 0), Offset(rect.right, 0), paint);
    canvas.drawCircle(Offset.zero, 55, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PitchPainter oldDelegate) => color != oldDelegate.color;
}

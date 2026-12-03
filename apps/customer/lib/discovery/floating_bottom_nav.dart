import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/saha_theme.dart';

class SahaFloatingBottomNav extends StatefulWidget {
  const SahaFloatingBottomNav({
    super.key,
    required this.selectedIndex,
    required this.labels,
    required this.onDestinationSelected,
  }) : assert(labels.length == 4),
       assert(selectedIndex >= 0 && selectedIndex < 4);

  final int selectedIndex;
  final List<String> labels;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<SahaFloatingBottomNav> createState() => _SahaFloatingBottomNavState();
}

class _SahaFloatingBottomNavState extends State<SahaFloatingBottomNav>
    with SingleTickerProviderStateMixin {
  static const _inactiveBaseWidth = 40.0;
  static const _hitTargetHeight = 44.0;
  static const _horizontalInset = 4.0;
  static const _pillSidePadding = 40.0;

  static const _outlinedIcons = <IconData>[
    Icons.home_outlined,
    Icons.explore_outlined,
    Icons.calendar_month_outlined,
    Icons.notifications_none_rounded,
  ];

  static const _filledIcons = <IconData>[
    Icons.home_rounded,
    Icons.explore_rounded,
    Icons.calendar_month_rounded,
    Icons.notifications_rounded,
  ];

  late final AnimationController _controller;
  late List<double> _fromWidths;
  late int _fromLabelIndex;
  late int _targetIndex;
  late double _fromPillStart;
  late double _fromPillWidth;
  double _lastInnerWidth = 0;
  double _lastInactiveWidth = _inactiveBaseWidth;
  double _lastActiveWidth = 0;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _targetIndex = widget.selectedIndex;
    _fromLabelIndex = widget.selectedIndex;
    _fromWidths = List<double>.filled(4, _inactiveBaseWidth)
      ..[widget.selectedIndex] = 0;
    _fromPillStart = widget.selectedIndex * _inactiveBaseWidth;
    _fromPillWidth = 0;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant SahaFloatingBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex &&
        widget.selectedIndex != _targetIndex) {
      _moveTo(widget.selectedIndex, notify: false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _moveTo(int index, {required bool notify}) {
    if (index == _targetIndex) return;

    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final currentWidths = _currentWidths(
      _controller.value,
      _lastInactiveWidth,
      _lastActiveWidth,
    );
    final currentPill = _currentPill(
      _controller.value,
      _lastInnerWidth,
      _lastInactiveWidth,
      _lastActiveWidth,
      _activePillWidth(context, _targetIndex, _lastActiveWidth),
      reducedMotion,
    );

    _fromLabelIndex = _targetIndex;
    _fromWidths = currentWidths;
    _fromPillStart = currentPill.start;
    _fromPillWidth = currentPill.width;
    _targetIndex = index;
    _controller.duration = Duration(milliseconds: reducedMotion ? 150 : 550);
    _controller.forward(from: 0);

    if (notify) {
      HapticFeedback.selectionClick();
      widget.onDestinationSelected(index);
    }
  }

  void _onDragStart(DragStartDetails details) {
    setState(() => _pressed = true);
    _selectNearest(details.localPosition.dx - _horizontalInset);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _selectNearest(details.localPosition.dx - _horizontalInset);
  }

  void _onDragEnd(DragEndDetails details) {
    setState(() => _pressed = false);
  }

  void _selectNearest(double x) {
    if (_lastInnerWidth <= 0) return;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final widths = _currentWidths(
      _controller.value,
      _lastInactiveWidth,
      _lastActiveWidth,
    );
    var nearest = 0;
    var nearestDistance = double.infinity;
    var logicalStart = 0.0;
    for (var index = 0; index < widths.length; index++) {
      final width = widths[index];
      final physicalStart = isRtl
          ? _lastInnerWidth - logicalStart - width
          : logicalStart;
      final center = physicalStart + width / 2;
      final distance = (center - x).abs();
      if (distance < nearestDistance) {
        nearest = index;
        nearestDistance = distance;
      }
      logicalStart += width;
    }
    _moveTo(nearest, notify: true);
  }

  List<double> _targetWidths(double inactiveWidth, double activeWidth) => [
    for (var index = 0; index < 4; index++)
      index == _targetIndex ? activeWidth : inactiveWidth,
  ];

  List<double> _currentWidths(
    double rawProgress,
    double inactiveWidth,
    double activeWidth,
  ) {
    if (inactiveWidth <= 0 || activeWidth <= 0) {
      return _fromWidths.toList();
    }
    final progress = Curves.easeInOutCubic.transform(rawProgress);
    final target = _targetWidths(inactiveWidth, activeWidth);
    return [
      for (var index = 0; index < 4; index++)
        ui.lerpDouble(_fromWidths[index], target[index], progress)!,
    ];
  }

  ({double start, double width}) _targetPill(
    double inactiveWidth,
    double activeWidth,
    double pillWidth,
  ) => (
    start: _targetIndex * inactiveWidth + (activeWidth - pillWidth) / 2,
    width: pillWidth,
  );

  ({double start, double width}) _currentPill(
    double rawProgress,
    double innerWidth,
    double inactiveWidth,
    double activeWidth,
    double targetPillWidth,
    bool reducedMotion,
  ) {
    if (innerWidth <= 0 || activeWidth <= 0) {
      return (start: _fromPillStart, width: _fromPillWidth);
    }
    final target = _targetPill(inactiveWidth, activeWidth, targetPillWidth);
    final curve = reducedMotion ? Curves.easeOutCubic : Curves.easeOutBack;
    final progress = curve.transform(rawProgress);
    return (
      start: ui.lerpDouble(_fromPillStart, target.start, progress)!,
      width: ui.lerpDouble(_fromPillWidth, target.width, progress)!,
    );
  }

  double _measuredLabelWidth(BuildContext context, TextDirection direction) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final style = (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    var widest = 0.0;
    for (final label in widget.labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
    }
    return widest;
  }

  double _activePillWidth(
    BuildContext context,
    int index,
    double maximumWidth,
  ) {
    const iconAndGap = 25.0;
    final contentWidth =
        _measuredSingleLabelWidth(context, widget.labels[index]) + iconAndGap;
    return (contentWidth + _pillSidePadding * 2)
        .clamp(0.0, maximumWidth)
        .toDouble();
  }

  double _inactiveWidthFor(double innerWidth, double textWidth) {
    const iconAndGap = 25.0;
    const activeSidePadding = 16.0;
    final requiredActiveWidth = textWidth + iconAndGap + activeSidePadding;
    return ((innerWidth - requiredActiveWidth) / 3)
        .clamp(32.0, _inactiveBaseWidth)
        .toDouble();
  }

  double _labelOpacity(int index, double rawProgress, bool reducedMotion) {
    if (_fromLabelIndex == _targetIndex) return index == _targetIndex ? 1 : 0;
    if (reducedMotion) {
      return index == _fromLabelIndex
          ? 1 - rawProgress
          : index == _targetIndex
          ? rawProgress
          : 0;
    }
    if (index == _fromLabelIndex) {
      final outgoingProgress = (rawProgress / .82).clamp(0.0, 1.0);
      return 1 - Curves.easeInOutCubic.transform(outgoingProgress);
    }
    if (index == _targetIndex) {
      final delayed = ((rawProgress - .145) / .82).clamp(0.0, 1.0);
      return Curves.easeOutCubic.transform(delayed);
    }
    return 0;
  }

  double _labelScale(int index, double opacity) {
    if (index == _fromLabelIndex && index != _targetIndex) {
      return ui.lerpDouble(1, .88, 1 - opacity)!;
    }
    return ui.lerpDouble(.94, 1, opacity)!;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SahaDesignTokens>()!;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final textDirection = Directionality.of(context);
    final contentColor = theme.brightness == Brightness.dark
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onPrimary;
    final isDark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final shadowAlpha = isDark ? .22 : .08;

    return RepaintBoundary(
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: shadowAlpha),
              blurRadius: 20,
              spreadRadius: -4,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                // A slightly brighter upper edge gives the capsule depth while
                // the tinted lower surface keeps icons readable over photos.
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.alphaBlend(
                      Colors.white.withValues(alpha: isDark ? .035 : .35),
                      theme.scaffoldBackgroundColor,
                    ).withValues(
                      alpha: highContrast ? 1 : (isDark ? .88 : .82),
                    ),
                    theme.scaffoldBackgroundColor.withValues(
                      alpha: highContrast ? 1 : (isDark ? .80 : .68),
                    ),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: isDark ? .16 : .65),
                  width: 1,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final innerWidth = math.max(
                    0.0,
                    constraints.maxWidth - _horizontalInset * 2,
                  );
                  final inactiveWidth = _inactiveWidthFor(
                    innerWidth,
                    _measuredLabelWidth(context, textDirection),
                  );
                  final activeWidth = innerWidth - inactiveWidth * 3;
                  final targetPillWidth = _activePillWidth(
                    context,
                    _targetIndex,
                    activeWidth,
                  );
                  _lastInnerWidth = innerWidth;
                  _lastInactiveWidth = inactiveWidth;
                  _lastActiveWidth = activeWidth;

                  return Listener(
                    onPointerDown: (_) => setState(() => _pressed = true),
                    onPointerUp: (_) => setState(() => _pressed = false),
                    onPointerCancel: (_) => setState(() => _pressed = false),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: _onDragStart,
                      onHorizontalDragUpdate: _onDragUpdate,
                      onHorizontalDragEnd: _onDragEnd,
                      onHorizontalDragCancel: () =>
                          setState(() => _pressed = false),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: _horizontalInset,
                          vertical: 3,
                        ),
                        child: AnimatedBuilder(
                          animation: _controller,
                          builder: (context, _) {
                            final rawProgress = _controller.value;
                            final widths = _currentWidths(
                              rawProgress,
                              inactiveWidth,
                              activeWidth,
                            );
                            final pill = _currentPill(
                              rawProgress,
                              innerWidth,
                              inactiveWidth,
                              activeWidth,
                              targetPillWidth,
                              reducedMotion,
                            );
                            final position = pill.start;
                            final pillWidth = pill.width;
                            final reduceScale = reducedMotion;

                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                PositionedDirectional(
                                  start: position,
                                  top: 0,
                                  bottom: 0,
                                  width: pillWidth,
                                  child: AnimatedContainer(
                                    duration: Duration(
                                      milliseconds: _pressed
                                          ? 110
                                          : reduceScale
                                          ? 150
                                          : 180,
                                    ),
                                    curve: Curves.easeOutCubic,
                                    transform: Matrix4.diagonal3Values(
                                      _pressed ? 1.04 : 1,
                                      _pressed ? 1.10 : 1,
                                      1,
                                    ),
                                    transformAlignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                                ..._buildTabs(
                                  context,
                                  widths,
                                  inactiveWidth,
                                  activeWidth,
                                  innerWidth,
                                  contentColor,
                                  tokens.navInactiveIcon,
                                  theme.colorScheme.primary,
                                  rawProgress,
                                  reducedMotion,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildTabs(
    BuildContext context,
    List<double> widths,
    double inactiveWidth,
    double activeWidth,
    double innerWidth,
    Color activeColor,
    Color inactiveColor,
    Color detailColor,
    double rawProgress,
    bool reducedMotion,
  ) {
    final widgets = <Widget>[];
    var logicalStart = 0.0;
    for (var index = 0; index < 4; index++) {
      final segmentWidth = widths[index];
      final labelOpacity = _labelOpacity(index, rawProgress, reducedMotion);
      final labelIsVisible = labelOpacity > 0.001;
      final textWidth = labelIsVisible
          ? _measuredSingleLabelWidth(context, widget.labels[index])
          : 0.0;
      final requiredContentWidth = textWidth + 25;
      final contentWidth = math.max(
        segmentWidth,
        labelIsVisible ? requiredContentWidth : _hitTargetHeight,
      );
      final itemStart = logicalStart - (contentWidth - segmentWidth) / 2;
      final itemCenter = logicalStart + segmentWidth / 2;

      widgets.add(
        PositionedDirectional(
          start: itemStart,
          top: 0,
          bottom: 0,
          width: contentWidth,
          child: Semantics(
            container: true,
            button: true,
            selected: index == _targetIndex,
            label: widget.labels[index],
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _moveTo(index, notify: true),
              child: ExcludeSemantics(
                child: Center(
                  child: _tabContent(
                    context,
                    index,
                    labelOpacity,
                    activeColor,
                    inactiveColor,
                    detailColor,
                    reducedMotion,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      logicalStart = itemCenter + segmentWidth / 2;
    }
    return widgets;
  }

  Widget _tabContent(
    BuildContext context,
    int index,
    double labelOpacity,
    Color activeColor,
    Color inactiveColor,
    Color detailColor,
    bool reducedMotion,
  ) {
    final selected = index == _targetIndex;
    final labelVisible = labelOpacity > .001;
    final duration = Duration(milliseconds: reducedMotion ? 150 : 300);
    final icon = AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(
            begin: reducedMotion ? 1 : .96,
            end: reducedMotion ? 1 : 1.05,
          ).animate(animation),
          child: child,
        ),
      ),
      child: _NavigationIcon(
        key: ValueKey<bool>(selected),
        index: index,
        selected: selected,
        color: selected ? activeColor : inactiveColor,
        detailColor: detailColor,
      ),
    );

    if (!labelVisible) return icon;
    final textDirection = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final labelStyle =
        (Theme.of(context).textTheme.labelMedium ?? const TextStyle()).copyWith(
          color: activeColor,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1,
        );
    final labelPainter = TextPainter(
      text: TextSpan(text: widget.labels[index], style: labelStyle),
      textDirection: textDirection,
      textScaler: scaler,
      maxLines: 1,
    )..layout();

    return Opacity(
      opacity: labelOpacity,
      child: Transform.scale(
        scale: _labelScale(index, labelOpacity),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 5),
            SizedBox(
              width: labelPainter.width,
              child: Text(
                widget.labels[index],
                maxLines: 1,
                softWrap: false,
                style: labelStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _measuredSingleLabelWidth(BuildContext context, String label) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }
}

class _NavigationIcon extends StatelessWidget {
  const _NavigationIcon({
    super.key,
    required this.index,
    required this.selected,
    required this.color,
    required this.detailColor,
  });

  final int index;
  final bool selected;
  final Color color;
  final Color detailColor;

  @override
  Widget build(BuildContext context) {
    final icon = selected
        ? _SahaFloatingBottomNavState._filledIcons[index]
        : _SahaFloatingBottomNavState._outlinedIcons[index];
    if (!selected) return Icon(icon, size: 20, color: color);

    return SizedBox(
      width: 20,
      height: 20,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(icon, size: 20, color: color),
          if (index == 0)
            Positioned(
              bottom: 3,
              child: Container(
                width: 4,
                height: 6,
                decoration: BoxDecoration(
                  color: detailColor,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            )
          else if (index == 1)
            Icon(Icons.navigation_rounded, size: 9, color: detailColor)
          else if (index == 2)
            Positioned(
              top: 6,
              left: 4,
              right: 4,
              child: Container(height: 2, color: detailColor),
            )
          else
            Positioned(
              bottom: 2,
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: detailColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/palette.dart';

/// Theme-aware rendering of the approved, custom SAHA Arabic wordmark.
///
/// The Arabic artwork is kept as SVG assets so its hand-drawn geometry is not
/// approximated by a UI font or a second painter implementation.
class SahaBrandLockup extends StatelessWidget {
  const SahaBrandLockup({
    super.key,
    this.width = 108,
    this.showLatin = true,
    this.darkVariant,
  });

  final double width;
  final bool showLatin;
  final bool? darkVariant;

  @override
  Widget build(BuildContext context) {
    final isDark = darkVariant ??
        Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      image: true,
      label: 'SAHA, ساحة',
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                isDark
                    ? 'assets/brand/saha-wordmark-dark.svg'
                    : 'assets/brand/saha-wordmark-light.svg',
                width: width,
                height: width * 100 / 290,
                fit: BoxFit.contain,
              ),
              if (showLatin) ...[
                SizedBox(height: width * .012),
                Text(
                  'SAHA',
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark
                        ? SahaColors.dark['ink']!
                        : SahaColors.light['ink']!,
                    fontFamily: 'SahaMarhey',
                    fontSize: width * .205,
                    fontWeight: FontWeight.w700,
                    letterSpacing: width * .036,
                    height: 1.12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

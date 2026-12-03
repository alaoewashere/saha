import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;
import '../l10n/app_localizations.dart';
import '../theme/palette.dart';
import '../theme/saha_theme.dart';
import 'repository.dart';

class SahaHero extends StatelessWidget {
  const SahaHero({
    super.key,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SahaDesignTokens>()!;
    final foreground = tokens.ink;
    final secondary = tokens.slate;
    return Container(
      height: SahaMetrics.heroHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.studioMist,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -SahaMetrics.spacing5,
            bottom: -SahaMetrics.spacing12,
            child: _PitchMark(color: tokens.steel),
          ),
          PositionedDirectional(
            start: SahaMetrics.spacing5,
            top: SahaMetrics.spacing4,
            end: SahaMetrics.spacing8,
            bottom: SahaMetrics.spacing4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAHA',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: tokens.ink,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                    fontSize: SahaMetrics.textProductKicker,
                    height: 1.05,
                  ),
                ),
                SizedBox(height: SahaMetrics.spacing1),
                Text(
                  body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: secondary,
                    fontWeight: FontWeight.w400,
                    fontSize: SahaMetrics.textBodySmall,
                    height: 1.25,
                  ),
                ),
                SizedBox(height: SahaMetrics.spacing2),
                SizedBox(
                  height: SahaMetrics.touchTarget,
                  child: FilledButton(
                    style: ButtonStyle(
                      minimumSize: const WidgetStatePropertyAll(Size.zero),
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: SahaMetrics.spacing4),
                      ),
                    ),
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PitchMark extends StatelessWidget {
  const _PitchMark({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -.10,
    child: SizedBox(
      width: SahaMetrics.pitchArtWidth,
      height: SahaMetrics.pitchArtHeight,
      child: CustomPaint(painter: _PitchPainter(color: color)),
    ),
  );
}

class _PitchPainter extends CustomPainter {
  const _PitchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color.withValues(alpha: .42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    canvas.drawRRect(rect, line);
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      line,
    );
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), 22, line);
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * .28, 31, size.height * .44),
      line,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width - 31, size.height * .28, 31, size.height * .44),
      line,
    );
    final spot = Paint()..color = color;
    canvas.drawCircle(Offset(size.width * .25, size.height * .45), 4, spot);
    canvas.drawCircle(Offset(size.width * .67, size.height * .64), 4, spot);
  }

  @override
  bool shouldRepaint(covariant _PitchPainter oldDelegate) =>
      oldDelegate.color != color;
}

String fieldMoney(BuildContext context, int? minor, String currency) {
  if (minor == null) return AppLocalizations.of(context)!.priceUnavailable;
  final value = NumberFormat.currency(
    locale: Localizations.localeOf(context).languageCode,
    name: currency,
    decimalDigits: currency == 'IQD' ? 0 : 2,
  ).format(currency == 'TRY' ? minor / 100 : minor);
  return currency == 'IQD' ? value.replaceFirst('IQD', 'IQD ') : value;
}

class StateMessage extends StatelessWidget {
  const StateMessage({super.key, required this.message, this.retry});
  final String message;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 18),
    padding: EdgeInsets.all(SahaMetrics.cardPadding),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(SahaMetrics.radiusCard),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          retry == null ? Icons.sports_soccer : Icons.wifi_off_outlined,
          size: 40,
          color: Theme.of(context).extension<SahaDesignTokens>()!.steel,
        ),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        if (retry != null)
          TextButton(
            onPressed: retry,
            child: Text(AppLocalizations.of(context)!.retry),
          ),
      ],
    ),
  );
}

class FieldCard extends StatefulWidget {
  const FieldCard({
    super.key,
    required this.field,
    required this.city,
    required this.onOpen,
    this.photoUrls,
    this.animationIndex = 0,
  });

  final Field field;
  final String city;
  final VoidCallback onOpen;
  final List<String>? photoUrls;
  final int animationIndex;

  @override
  State<FieldCard> createState() => _FieldCardState();
}

class _FieldCardState extends State<FieldCard> {
  late final PageController _photos = PageController();
  bool _pressed = false;
  int _activePhoto = 0;

  @override
  void dispose() {
    _photos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final photos = (widget.photoUrls ?? widget.field.photoGallery)
        .where((photo) => photo.trim().isNotEmpty)
        .take(5)
        .toList();
    final facts = _fieldCardFacts(context, widget.field.features);
    final address = _shortVenueAddress(widget.field.address, widget.city);
    final price = cardFieldMoney(
      context,
      widget.field.price,
      widget.field.currency,
    );
    final white = SahaColors.light['surface']!;
    final scrim = SahaColors.dark['dashboard-frame']!;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final scale = MediaQuery.of(
      context,
    ).textScaler.scale(1).clamp(.8, 1.2).toDouble();
    final cappedMedia = MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale));
    final semanticParts = <String>[
      widget.field.name,
      address,
      '$price ${t.perHour}',
      ...facts.map((fact) => fact.semanticValue),
    ].where((part) => part.trim().isNotEmpty).toList();

    return MediaQuery(
      data: cappedMedia,
      child: AnimatedScale(
        scale: reducedMotion ? 1 : (_pressed ? .975 : 1),
        duration: Duration(milliseconds: reducedMotion ? 1 : 130),
        curve: Curves.easeOutCubic,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reducedMotion ? 1 : 0, end: 1),
          duration: Duration(
            milliseconds: reducedMotion ? 1 : 260 + widget.animationIndex * 30,
          ),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, reducedMotion ? 0 : 8 * (1 - value)),
              child: child,
            ),
          ),
          child: Semantics(
            button: true,
            label: semanticParts.join(', '),
            hint: t.bookNowLabel,
            onTap: widget.onOpen,
            child: ExcludeSemantics(
              child: Material(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onOpen,
                  onTapDown: (_) => setState(() => _pressed = true),
                  onTapCancel: () => setState(() => _pressed = false),
                  onTapUp: (_) => setState(() => _pressed = false),
                  child: LayoutBuilder(
                    builder: (context, bounds) => Stack(
                      fit: StackFit.expand,
                      children: [
                        _cardPhotoPager(context, photos),
                        PositionedDirectional(
                          start: 0,
                          end: 0,
                          bottom: 0,
                          height: bounds.maxHeight * .62,
                          child: _CardScrim(color: scrim),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                10,
                                10,
                                10,
                                10,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (photos.length > 1) ...[
                                    _PhotoDots(
                                      count: photos.length,
                                      active: _activePhoto,
                                      color: white,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  Text(
                                    widget.field.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          height: 1.15,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.location_on_outlined,
                                        size: 13,
                                        color: white.withValues(alpha: .78),
                                      ),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          address,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: white.withValues(
                                                  alpha: .78,
                                                ),
                                                fontSize: 11,
                                                height: 1.15,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (facts.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    _CardFacts(facts: facts, color: white),
                                  ],
                                  const SizedBox(height: 10),
                                  LayoutBuilder(
                                    builder: (context, rowBounds) {
                                      final narrow = rowBounds.maxWidth < 155;
                                      final pricePadding = narrow ? 5.0 : 10.0;
                                      final rowGap = narrow ? 4.0 : 8.0;
                                      final priceWidth =
                                          (rowBounds.maxWidth - 38 - rowGap)
                                              .clamp(0.0, rowBounds.maxWidth)
                                              .toDouble();
                                      return Row(
                                        children: [
                                          ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: priceWidth,
                                              minHeight: 38,
                                            ),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: BackdropFilter(
                                                filter: ImageFilter.blur(
                                                  sigmaX: 7,
                                                  sigmaY: 7,
                                                ),
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    color: white.withValues(
                                                      alpha: .20,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                  ),
                                                  child: Padding(
                                                    padding:
                                                        EdgeInsetsDirectional.symmetric(
                                                          horizontal:
                                                              pricePadding,
                                                        ),
                                                    child: Center(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        child: Text(
                                                          price,
                                                          maxLines: 1,
                                                          softWrap: false,
                                                          style: theme
                                                              .textTheme
                                                              .labelLarge
                                                              ?.copyWith(
                                                                color: white,
                                                                fontSize: narrow
                                                                    ? 11
                                                                    : 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                height: 1,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: rowGap),
                                          SizedBox.square(
                                            dimension: 38,
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color:
                                                    theme.colorScheme.primary,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                Directionality.of(
                                                          context,
                                                        ).name ==
                                                        'rtl'
                                                    ? Icons.arrow_back_rounded
                                                    : Icons
                                                          .arrow_forward_rounded,
                                                size: 20,
                                                color: SahaColors.light['ink']!,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardPhotoPager(BuildContext context, List<String> photos) {
    Widget photo(String? source) {
      final placeholder = _VenueInitial(field: widget.field);
      if (source == null || source.isEmpty) return placeholder;
      final isAsset =
          !source.startsWith('http://') && !source.startsWith('https://');
      final image = isAsset
          ? Image.asset(
              source,
              fit: BoxFit.cover,
              cacheWidth: 600,
              cacheHeight: 860,
              errorBuilder: (_, _, _) => placeholder,
            )
          : Image.network(
              source,
              fit: BoxFit.cover,
              cacheWidth: 600,
              cacheHeight: 860,
              frameBuilder: (context, child, frame, synchronouslyLoaded) =>
                  frame == null && !synchronouslyLoaded ? placeholder : child,
              errorBuilder: (_, _, _) => placeholder,
            );
      return SizedBox.expand(child: image);
    }

    final pager = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: photos.isEmpty
          ? photo(null)
          : PageView.builder(
              controller: _photos,
              itemCount: photos.length,
              onPageChanged: (index) => setState(() => _activePhoto = index),
              itemBuilder: (context, index) => photo(photos[index]),
            ),
    );
    return pager;
  }
}

class _CardScrim extends StatelessWidget {
  const _CardScrim({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.white],
          stops: [0, 1],
        ).createShader(rect),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: ColoredBox(color: Colors.white.withValues(alpha: .3)),
        ),
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0), color.withValues(alpha: .82)],
            stops: const [0, 1],
          ),
        ),
      ),
    ],
  );
}

class _VenueInitial extends StatelessWidget {
  const _VenueInitial({required this.field});
  final Field field;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = field.name.trim();
    final initial = name.isEmpty
        ? '•'
        : String.fromCharCode(name.runes.first).toUpperCase();
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerLow,
      child: Center(
        child: Text(
          initial,
          style: theme.textTheme.headlineLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _PhotoDots extends StatelessWidget {
  const _PhotoDots({
    required this.count,
    required this.active,
    required this.color,
  });
  final int count;
  final int active;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var index = 0; index < count; index++) ...[
        if (index > 0) const SizedBox(width: 5),
        AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 140),
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: color.withValues(alpha: index == active ? 1 : .45),
            shape: BoxShape.circle,
          ),
        ),
      ],
    ],
  );
}

class _CardFact {
  const _CardFact(this.label, this.semanticValue);
  final String label;
  final String semanticValue;
}

class _CardFacts extends StatelessWidget {
  const _CardFacts({required this.facts, required this.color});
  final List<_CardFact> facts;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var index = 0; index < facts.length; index++) ...[
        if (index > 0)
          Container(width: 1, height: 12, color: color.withValues(alpha: .25)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                facts[index].label,
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

List<_CardFact> _fieldCardFacts(BuildContext context, List<String> features) {
  return features
      .take(3)
      .map((feature) {
        final label = localizedFeature(context, feature);
        return _CardFact(label, label);
      })
      .toList(growable: false);
}

String _shortVenueAddress(String? rawAddress, String city) {
  final parts = (rawAddress ?? '')
      .split(RegExp(r'[,·]'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  final cityPart = parts
      .where((part) => part.toLowerCase() == city.toLowerCase())
      .firstOrNull;
  final area = parts.where((part) {
    final normalized = part.toLowerCase();
    return normalized != city.toLowerCase() &&
        !normalized.contains('governorate') &&
        normalized != 'iraq' &&
        normalized != 'turkey' &&
        normalized != 'türkiye' &&
        !RegExp(
          r'^[a-z0-9]{3,}\+[a-z0-9]+$',
          caseSensitive: false,
        ).hasMatch(normalized);
  }).firstOrNull;
  final selectedCity = cityPart ?? city;
  if (area == null || area.toLowerCase() == selectedCity.toLowerCase()) {
    return selectedCity;
  }
  return '$area, $selectedCity';
}

String cardFieldMoney(BuildContext context, int? minor, String currency) {
  final t = AppLocalizations.of(context)!;
  if (minor == null) return t.priceUnavailable;
  final language = Localizations.localeOf(context).languageCode;
  final amount = currency == 'TRY' ? minor / 100 : minor.toDouble();
  final decimals = amount.truncateToDouble() == amount ? 0 : 2;
  final value = decimals == 0
      ? NumberFormat.decimalPatternDigits(
          locale: language,
          decimalDigits: 0,
        ).format(amount)
      : NumberFormat.decimalPatternDigits(
          locale: language,
          decimalDigits: decimals,
        ).format(amount);
  if (language == 'ar') {
    final symbol = currency == 'IQD' ? 'د.ع' : '₺';
    return '$value $symbol';
  }
  return '$currency $value';
}

class FieldCardSkeleton extends StatelessWidget {
  const FieldCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final placeholder = theme.colorScheme.surfaceContainerHighest;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: theme.colorScheme.surfaceContainerLow),
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: 0,
            height: 118,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.colorScheme.surfaceContainerLow.withValues(alpha: 0),
                    theme.colorScheme.surfaceContainerLow,
                  ],
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 10,
            end: 10,
            bottom: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SkeletonBar(color: placeholder, widthFactor: .72, height: 15),
                const SizedBox(height: 7),
                _SkeletonBar(color: placeholder, widthFactor: .88, height: 11),
                const SizedBox(height: 10),
                _SkeletonBar(color: placeholder, widthFactor: 1, height: 13),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SkeletonBar(
                        color: placeholder,
                        widthFactor: .68,
                        height: 38,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox.square(
                      dimension: 38,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: placeholder,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({
    required this.color,
    required this.widthFactor,
    required this.height,
  });
  final Color color;
  final double widthFactor;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: widthFactor,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: SizedBox(height: height),
    ),
  );
}

Color venuePastel(BuildContext context, String venueId) {
  final brightness = Theme.of(context).brightness;
  final colors = brightness == Brightness.dark
      ? SahaColors.dark
      : SahaColors.light;
  const keys = [
    'dashboard-mint',
    'dashboard-lilac',
    'dashboard-cream',
    'dashboard-blue',
  ];
  var hash = 0;
  for (final codeUnit in venueId.codeUnits) {
    hash = (hash * 31 + codeUnit) & 0x7fffffff;
  }
  return colors[keys[hash % keys.length]]!;
}

String localizedFeature(BuildContext context, String value) {
  final t = AppLocalizations.of(context)!;
  final key = value.trim().toLowerCase();
  final language = Localizations.localeOf(context).languageCode;
  const english = <String, String>{
    'artificial_turf': 'Artificial turf',
    'natural_grass': 'Natural grass',
    'indoor_field': 'Indoor field',
    'outdoor_field': 'Outdoor field',
    'covered_roof': 'Covered roof',
    'floodlights': 'Floodlights',
    '5v5': '5v5',
    '6v6': '6v6',
    '7v7': '7v7',
    '11v11': '11v11',
    'scoreboard': 'Scoreboard',
    'spectator_seating': 'Spectator seating',
    'player_amenities': 'Player amenities',
    'changing_rooms': 'Changing rooms',
    'showers': 'Showers',
    'toilets': 'Toilets',
    'lockers': 'Lockers',
    'first_aid_kit': 'First-aid kit',
    'drinking_water': 'Drinking water',
    'football_provided': 'Football provided',
    'training_bibs': 'Training bibs',
    'equipment_rental': 'Equipment rental',
    'free_parking': 'Free parking',
    'paid_parking': 'Paid parking',
    'cafe': 'Café',
    'snacks_drinks': 'Snacks & drinks',
    'wifi': 'Wi-Fi',
    'air_conditioning': 'Air conditioning',
    'heating': 'Heating',
    'prayer_room': 'Prayer room',
    'security_cameras': 'Security cameras',
    'wheelchair_access': 'Wheelchair access',
    'referee_available': 'Referee available',
    'match_recording': 'Match recording',
    'live_streaming': 'Live streaming',
    'photography': 'Photography',
    'coaching': 'Coaching',
    'equipment_shop': 'Equipment shop',
  };
  const turkish = <String, String>{
    'artificial_turf': 'Sentetik çim',
    'natural_grass': 'Doğal çim',
    'indoor_field': 'Kapalı saha',
    'outdoor_field': 'Açık saha',
    'covered_roof': 'Kapalı çatı',
    'floodlights': 'Projektör ışıkları',
    '5v5': '5’e 5',
    '6v6': '6’ya 6',
    '7v7': '7’ye 7',
    '11v11': '11’e 11',
    'scoreboard': 'Skor tabelası',
    'spectator_seating': 'Seyirci tribünü',
    'player_amenities': 'Oyuncu olanakları',
    'changing_rooms': 'Soyunma odaları',
    'showers': 'Duşlar',
    'toilets': 'Tuvaletler',
    'lockers': 'Dolaplar',
    'first_aid_kit': 'İlk yardım çantası',
    'drinking_water': 'İçme suyu',
    'football_provided': 'Top sağlanır',
    'training_bibs': 'Antrenman yelekleri',
    'equipment_rental': 'Ekipman kiralama',
    'free_parking': 'Ücretsiz otopark',
    'paid_parking': 'Ücretli otopark',
    'cafe': 'Kafe',
    'snacks_drinks': 'Atıştırmalık ve içecekler',
    'wifi': 'Wi-Fi',
    'air_conditioning': 'Klima',
    'heating': 'Isıtma',
    'prayer_room': 'Mescit',
    'security_cameras': 'Güvenlik kameraları',
    'wheelchair_access': 'Tekerlekli sandalye erişimi',
    'referee_available': 'Hakem bulunur',
    'match_recording': 'Maç kaydı',
    'live_streaming': 'Canlı yayın',
    'photography': 'Fotoğraf çekimi',
    'coaching': 'Antrenörlük',
    'equipment_shop': 'Ekipman mağazası',
  };
  const arabic = <String, String>{
    'artificial_turf': 'عشب صناعي',
    'natural_grass': 'عشب طبيعي',
    'indoor_field': 'ملعب داخلي',
    'outdoor_field': 'ملعب خارجي',
    'covered_roof': 'سقف مغطى',
    'floodlights': 'كشافات',
    '5v5': '5 ضد 5',
    '6v6': '6 ضد 6',
    '7v7': '7 ضد 7',
    '11v11': '11 ضد 11',
    'scoreboard': 'لوحة النتائج',
    'spectator_seating': 'مقاعد للمشاهدين',
    'player_amenities': 'مرافق اللاعبين',
    'changing_rooms': 'غرف تبديل الملابس',
    'showers': 'دُشّ',
    'toilets': 'دورات مياه',
    'lockers': 'خزائن',
    'first_aid_kit': 'حقيبة إسعافات أولية',
    'drinking_water': 'مياه للشرب',
    'football_provided': 'كرة قدم متوفرة',
    'training_bibs': 'صدريات تدريب',
    'equipment_rental': 'تأجير معدات',
    'free_parking': 'موقف مجاني',
    'paid_parking': 'موقف مدفوع',
    'cafe': 'مقهى',
    'snacks_drinks': 'وجبات خفيفة ومشروبات',
    'wifi': 'واي فاي',
    'air_conditioning': 'تكييف',
    'heating': 'تدفئة',
    'prayer_room': 'مصلى',
    'security_cameras': 'كاميرات مراقبة',
    'wheelchair_access': 'دخول للكراسي المتحركة',
    'referee_available': 'حكم متاح',
    'match_recording': 'تسجيل المباراة',
    'live_streaming': 'بث مباشر',
    'photography': 'تصوير فوتوغرافي',
    'coaching': 'تدريب',
    'equipment_shop': 'متجر معدات',
  };
  final localized = language == 'ar'
      ? arabic
      : language == 'tr'
      ? turkish
      : english;
  return localized[key] ??
      switch (key) {
        'parking' => t.parking,
        'lights' || 'lighting' => t.lights,
        'showers' || 'shower' => t.showers,
        _ => value,
      };
}

IconData featureIcon(String value) => switch (value.trim().toLowerCase()) {
  'parking' || 'free_parking' || 'paid_parking' => Icons.local_parking_rounded,
  'lights' || 'lighting' || 'floodlights' => Icons.lightbulb_outline_rounded,
  'showers' || 'shower' => Icons.water_drop_outlined,
  '5v5' ||
  '6v6' ||
  '7v7' ||
  '11v11' ||
  'spectator_seating' => Icons.groups_outlined,
  'wifi' => Icons.wifi_rounded,
  'cafe' || 'snacks_drinks' => Icons.local_cafe_outlined,
  'changing_rooms' || 'lockers' => Icons.checkroom_outlined,
  'wheelchair_access' => Icons.accessible_forward_rounded,
  _ => Icons.sports_soccer_rounded,
};

class VenuePhotoNotchClipper extends CustomClipper<Path> {
  const VenuePhotoNotchClipper({this.rtl = false});
  final bool rtl;

  @override
  Path getClip(Size size) {
    const radius = 16.0;
    final notchWidth = (size.width * .45).clamp(70.0, 130.0);
    final notchHeight = (size.height * .27).clamp(34.0, 54.0);
    final path = Path()
      ..moveTo(radius, 0)
      ..lineTo(size.width - notchWidth - radius, 0)
      ..quadraticBezierTo(
        size.width - notchWidth,
        0,
        size.width - notchWidth,
        radius,
      )
      ..lineTo(size.width - notchWidth, notchHeight - radius)
      ..quadraticBezierTo(
        size.width - notchWidth,
        notchHeight,
        size.width - notchWidth + radius,
        notchHeight,
      )
      ..lineTo(size.width - radius, notchHeight)
      ..quadraticBezierTo(
        size.width,
        notchHeight,
        size.width,
        notchHeight + radius,
      )
      ..lineTo(size.width, size.height - radius)
      ..quadraticBezierTo(
        size.width,
        size.height,
        size.width - radius,
        size.height,
      )
      ..lineTo(radius, size.height)
      ..quadraticBezierTo(0, size.height, 0, size.height - radius)
      ..lineTo(0, radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..close();
    if (!rtl) return path;
    return path.transform(
      Float64List.fromList([
        -1,
        0,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        0,
        1,
        0,
        size.width,
        0,
        0,
        1,
      ]),
    );
  }

  @override
  bool shouldReclip(covariant VenuePhotoNotchClipper oldClipper) => false;
}

class FieldPhoto extends StatelessWidget {
  const FieldPhoto({
    super.key,
    required this.field,
    this.height = 180,
    this.showUnavailableLabel = true,
    this.photoUrl,
  });
  final Field field;
  final double height;
  final bool showUnavailableLabel;
  final String? photoUrl;
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final compact = height < 130;
    Widget fallback() => Container(
      height: height,
      width: double.infinity,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.sports_soccer,
            size: compact ? 32 : 48,
            color: Theme.of(context).extension<SahaDesignTokens>()!.steel,
          ),
          if (showUnavailableLabel) ...[
            SizedBox(height: compact ? 5 : 12),
            Text(
              t.photoUnavailable,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: compact ? Theme.of(context).textTheme.labelSmall : null,
            ),
          ],
        ],
      ),
    );
    final imageUrl = photoUrl ?? field.photo;
    if (imageUrl == null || imageUrl.isEmpty) return fallback();
    if (!imageUrl.startsWith('http://') && !imageUrl.startsWith('https://')) {
      return Image.asset(
        imageUrl,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        semanticLabel: field.name,
        errorBuilder: (_, _, _) => fallback(),
      );
    }
    return Image.network(
      imageUrl,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      semanticLabel: field.name,
      frameBuilder: (context, child, frame, synchronouslyLoaded) =>
          AnimatedOpacity(
            opacity: synchronouslyLoaded || frame != null ? 1 : 0,
            duration: const Duration(milliseconds: 320),
            child: child,
          ),
      errorBuilder: (_, error, stack) => fallback(),
    );
  }
}

class BookingProgress extends StatelessWidget {
  const BookingProgress({
    super.key,
    required this.labels,
    required this.active,
  });
  final List<String> labels;
  final int active;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: List.generate(
      labels.length,
      (i) => Chip(
        avatar: Icon(
          i < active ? Icons.check : Icons.circle_outlined,
          size: 16,
        ),
        label: Text(labels[i]),
        backgroundColor: i == active
            ? Theme.of(context).colorScheme.primaryContainer
            : null,
      ),
    ),
  );
}

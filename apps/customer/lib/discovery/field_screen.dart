import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import 'booking_flow.dart';
import 'repository.dart';
import 'widgets.dart';

class FieldScreen extends StatefulWidget {
  const FieldScreen({super.key, required this.field, required this.repository});

  final Field field;
  final DiscoveryRepository repository;

  @override
  State<FieldScreen> createState() => _FieldScreenState();
}

class _FieldScreenState extends State<FieldScreen> {
  late final PageController _photoController;
  late DateTime _selectedDay;
  late Future<List<Slot>> _slotsFuture;
  Slot? _selectedSlot;
  int _activePhoto = 0;
  bool _expandedDescription = false;

  List<String> get _photos => widget.field.photoGallery
      .where((photo) => photo.trim().isNotEmpty)
      .toList();

  @override
  void initState() {
    super.initState();
    _photoController = PageController();
    final now = DateTime.now();
    _selectedDay = DateTime(now.year, now.month, now.day);
    _slotsFuture = _loadSlots(_selectedDay);
  }

  @override
  void dispose() {
    _photoController.dispose();
    super.dispose();
  }

  Future<List<Slot>> _loadSlots(DateTime day) =>
      widget.repository.slots(widget.field.id, day);

  void _selectDay(DateTime day) {
    if (day.year == _selectedDay.year &&
        day.month == _selectedDay.month &&
        day.day == _selectedDay.day) {
      return;
    }
    setState(() {
      _selectedDay = day;
      _selectedSlot = null;
      _slotsFuture = _loadSlots(day);
    });
  }

  void _retrySlots() {
    setState(() => _slotsFuture = _loadSlots(_selectedDay));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final money = cardFieldMoney(
      context,
      widget.field.price,
      widget.field.currency,
    );
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final visibleFeatures = widget.field.features
        .take(3)
        .toList(growable: false);
    final selectedSummary = _selectedSlot == null
        ? t.perHour
        : _formatSelectedSummary(context, widget.field, _selectedSlot!);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _photoGallery(context)),
          SliverPadding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 30),
            sliver: SliverList.list(
              children: [
                Text(
                  widget.field.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.star_border_rounded,
                      size: 22,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.noReviews,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (visibleFeatures.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 100,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: visibleFeatures.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) =>
                          _FacilityTile(feature: visibleFeatures[index]),
                    ),
                  ),
                ],
                if ((widget.field.description ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 26),
                  _sectionHeading(context, t.aboutVenue),
                  const SizedBox(height: 10),
                  AnimatedSize(
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 190),
                    curve: Curves.easeInOut,
                    alignment: AlignmentDirectional.topStart,
                    child: Text(
                      widget.field.description!.trim(),
                      maxLines: _expandedDescription ? null : 2,
                      overflow: _expandedDescription
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 8,
                        ),
                      ),
                      onPressed: () => setState(
                        () => _expandedDescription = !_expandedDescription,
                      ),
                      child: Text(
                        _expandedDescription ? t.readLess : t.readMore,
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                _sectionHeading(context, t.availability),
                const SizedBox(height: 14),
                _availability(context),
                const SizedBox(height: 26),
                _sectionHeading(context, t.location),
                const SizedBox(height: 12),
                _LocationCard(field: widget.field),
                const SizedBox(height: 26),
                _sectionHeading(context, t.reviews),
                const SizedBox(height: 10),
                Text(
                  t.noReviews,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _BottomBookingBar(
        money: money,
        subline: selectedSummary,
        enabled: _selectedSlot != null,
        label: _selectedSlot == null ? t.chooseTime : t.bookNow,
        onPressed: _selectedSlot == null
            ? null
            : () => _openBookingSummary(context, _selectedSlot!),
      ),
    );
  }

  Widget _photoGallery(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final photos = _photos;
    final photoHeight = (MediaQuery.sizeOf(context).width - 32) * .825;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: SizedBox(
            height: photoHeight,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (photos.isEmpty)
                  _PhotoInitial(name: widget.field.name)
                else if (photos.length == 1)
                  _venuePhoto(photos.single)
                else
                  PageView.builder(
                    controller: _photoController,
                    itemCount: photos.length,
                    onPageChanged: (index) =>
                        setState(() => _activePhoto = index),
                    itemBuilder: (context, index) => _venuePhoto(photos[index]),
                  ),
                PositionedDirectional(
                  start: 12,
                  top: 12,
                  child: _PhotoAction(
                    icon: Directionality.of(context).name == 'rtl'
                        ? Icons.arrow_forward_rounded
                        : Icons.arrow_back_rounded,
                    label: MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
                PositionedDirectional(
                  end: 12,
                  top: 12,
                  child: _PhotoAction(
                    icon: Icons.ios_share_rounded,
                    label: t.shareVenue,
                    onPressed: () {
                      unawaited(
                        SharePlus.instance.share(
                          ShareParams(
                            text:
                                '${widget.field.name} · ${widget.field.address ?? ''}',
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (photos.length > 1)
                  PositionedDirectional(
                    end: 12,
                    bottom: 12,
                    child: Semantics(
                      label: t.photoCounter(
                        _latinDigits(_activePhoto + 1),
                        _latinDigits(photos.length),
                      ),
                      child: ExcludeSemantics(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withValues(
                              alpha: .94,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            child: Text(
                              '${_latinDigits(_activePhoto + 1)} / ${_latinDigits(photos.length)}',
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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

  Widget _venuePhoto(String source) {
    if (!source.startsWith('http://') && !source.startsWith('https://')) {
      return Image.asset(
        source,
        fit: BoxFit.cover,
        cacheWidth: 900,
        cacheHeight: 742,
        errorBuilder: (_, _, _) => _PhotoInitial(name: widget.field.name),
      );
    }
    final url = widget.repository is SupabaseDiscoveryRepository
        ? (widget.repository as SupabaseDiscoveryRepository).detailPhotoUrl(
            source,
          )
        : source;
    return Image.network(
      url,
      fit: BoxFit.cover,
      cacheWidth: 900,
      cacheHeight: 742,
      frameBuilder: (context, child, frame, sync) => frame == null && !sync
          ? _PhotoInitial(name: widget.field.name)
          : child,
      errorBuilder: (_, _, _) => _PhotoInitial(name: widget.field.name),
    );
  }

  Widget _availability(BuildContext context) => FutureBuilder<List<Slot>>(
    future: _slotsFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const _AvailabilitySkeleton();
      }
      if (snapshot.hasError) {
        return _TimesError(onRetry: _retrySlots);
      }
      final slots = snapshot.data ?? const <Slot>[];
      final days = List<DateTime>.generate(
        7,
        (index) => DateTime.now().add(Duration(days: index)),
      ).map((day) => DateTime(day.year, day.month, day.day)).toList();
      final hasFreeSlot = slots.any((slot) => slot.available);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 74,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => _DayChip(
                day: days[index],
                selected: _sameDay(days[index], _selectedDay),
                onTap: () => _selectDay(days[index]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (slots.isEmpty || !hasFreeSlot) ...[
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: Text(
                AppLocalizations.of(context)!.noSlotsDay,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (slots.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final width = (constraints.maxWidth - spacing * 2) / 3;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final slot in slots)
                      SizedBox(
                        width: width,
                        height: 48,
                        child: _TimeSlotButton(
                          field: widget.field,
                          slot: slot,
                          selected: _sameSlot(slot, _selectedSlot),
                          onTap: slot.available
                              ? () => setState(() {
                                  _selectedSlot = _sameSlot(slot, _selectedSlot)
                                      ? null
                                      : slot;
                                })
                              : null,
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      );
    },
  );

  void _openBookingSummary(BuildContext context, Slot slot) {
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.bookingEligibilityMissing,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingFlowScreen(
          repository: repository,
          field: widget.field,
          slot: slot,
        ),
      ),
    );
  }
}

class _PhotoInitial extends StatelessWidget {
  const _PhotoInitial({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = name.trim().isEmpty
        ? '•'
        : String.fromCharCode(name.trim().runes.first).toUpperCase();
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

class _CardTextScale extends StatelessWidget {
  const _CardTextScale({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scale = media.textScaler.scale(1).clamp(.8, 1.3).toDouble();
    return MediaQuery(
      data: media.copyWith(textScaler: TextScaler.linear(scale)),
      child: child,
    );
  }
}

class _PhotoAction extends StatelessWidget {
  const _PhotoAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: SizedBox.square(
        dimension: 44,
        child: Material(
          color: scheme.surface.withValues(alpha: .96),
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            icon: Icon(icon, color: scheme.onSurface, size: 21),
          ),
        ),
      ),
    );
  }
}

class _FacilityTile extends StatelessWidget {
  const _FacilityTile({required this.feature});
  final String feature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final key = feature.trim().toLowerCase();
    final label = switch (key) {
      'artificial_turf' ||
      'natural_grass' ||
      'grass' ||
      'turf' => t.facilityTurf,
      'scoreboard' => t.facilityScoreboard,
      'spectator_seating' => t.facilitySpectators,
      'toilets' || 'toilet' => t.facilityToilets,
      'lights' || 'lighting' || 'floodlights' => t.facilityLights,
      _ => localizedFeature(context, feature),
    };
    final icon = switch (key) {
      'artificial_turf' ||
      'natural_grass' ||
      'grass' ||
      'turf' => Icons.grass_rounded,
      'scoreboard' => Icons.scoreboard_outlined,
      'spectator_seating' => Icons.groups_outlined,
      'toilets' || 'toilet' => Icons.wc_outlined,
      'lights' ||
      'lighting' ||
      'floodlights' => Icons.lightbulb_outline_rounded,
      _ => featureIcon(feature),
    };
    final pitch = RegExp(
      r'^\d+\s*v\s*\d+$',
      caseSensitive: false,
    ).hasMatch(feature.trim());
    return _CardTextScale(
      child: Semantics(
        label: label,
        child: ExcludeSemantics(
          child: Container(
            width: 88,
            height: 88,
            padding: const EdgeInsetsDirectional.fromSTEB(5, 9, 5, 7),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!pitch)
                  Icon(icon, size: 24, color: theme.colorScheme.primary)
                else
                  Icon(
                    Icons.sports_soccer_outlined,
                    size: 24,
                    color: theme.colorScheme.primary,
                  ),
                const SizedBox(height: 6),
                Text(
                  pitch ? feature.trim() : label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.visible,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontSize: 12,
                    height: 1.05,
                    fontWeight: FontWeight.w500,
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

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.selected,
    required this.onTap,
  });
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final scheme = theme.colorScheme;
    return _CardTextScale(
      child: Semantics(
        button: true,
        selected: selected,
        label: DateFormat('EEEE d MMMM', locale).format(day),
        child: SizedBox(
          width: 58,
          height: 74,
          child: Material(
            color: selected ? scheme.primary : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    DateFormat('EEE', locale).format(day),
                    maxLines: 1,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _latinDigits(DateFormat('d', locale).format(day)),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: selected ? scheme.onPrimary : scheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeSlotButton extends StatelessWidget {
  const _TimeSlotButton({
    required this.field,
    required this.slot,
    required this.selected,
    required this.onTap,
  });
  final Field field;
  final Slot slot;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = field.local(slot.start);
    final end = start.add(const Duration(hours: 1));
    final range = '${_clock(context, start)} – ${_clock(context, end)}';
    final t = AppLocalizations.of(context)!;
    final status = !slot.available
        ? t.slotBooked
        : selected
        ? t.slotSelected
        : t.slotAvailable;
    final disabled = !slot.available;
    return _CardTextScale(
      child: Semantics(
        button: !disabled,
        enabled: !disabled,
        selected: selected,
        label: '$range, $status',
        child: ExcludeSemantics(
          child: Material(
            color: selected
                ? scheme.primary
                : disabled
                ? scheme.surfaceContainerLow.withValues(alpha: .6)
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    range,
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? scheme.onPrimary
                          : disabled
                          ? scheme.onSurfaceVariant.withValues(alpha: .5)
                          : scheme.onSurface,
                      decoration: disabled ? TextDecoration.lineThrough : null,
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
}

class _AvailabilitySkeleton extends StatelessWidget {
  const _AvailabilitySkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerLow;
    return Column(
      children: [
        SizedBox(
          height: 74,
          child: Row(
            children: List.generate(
              7,
              (index) => Expanded(
                child: Container(
                  height: 74,
                  margin: EdgeInsetsDirectional.only(end: index == 6 ? 0 : 8),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 9,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisExtent: 48,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemBuilder: (_, _) => DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimesError extends StatelessWidget {
  const _TimesError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 18, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.timesError,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: Text(t.tryAgain),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.field});
  final Field field;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final fullAddress = (field.address ?? '').trim().isEmpty
        ? t.locationUnavailable
        : field.address!.trim();
    final hasCoordinates = _hasUsableCoordinates(field);
    final uri = defaultTargetPlatform == TargetPlatform.iOS
        ? Uri.https('maps.apple.com', '/', {
            'q': hasCoordinates
                ? '${field.latitude},${field.longitude}'
                : fullAddress,
          })
        : Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': hasCoordinates
                ? '${field.latitude},${field.longitude}'
                : fullAddress,
          });
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerLow,
        child: Column(
          children: [
            SizedBox(
              height: 150,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasCoordinates)
                    _VenueMapPreview(
                      latitude: field.latitude!,
                      longitude: field.longitude!,
                      unavailableLabel: t.mapUnavailable,
                      retryLabel: t.tryAgain,
                    )
                  else
                    _MapUnavailable(label: t.mapUnavailable),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      fullAddress,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonal(
                    onPressed:
                        !hasCoordinates && fullAddress == t.locationUnavailable
                        ? null
                        : () => launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 14,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(t.openInMaps, maxLines: 1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _hasUsableCoordinates(Field field) {
  final latitude = field.latitude;
  final longitude = field.longitude;
  return latitude != null &&
      longitude != null &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

class _VenueMapPreview extends StatefulWidget {
  const _VenueMapPreview({
    required this.latitude,
    required this.longitude,
    required this.unavailableLabel,
    required this.retryLabel,
  });

  final double latitude;
  final double longitude;
  final String unavailableLabel;
  final String retryLabel;

  @override
  State<_VenueMapPreview> createState() => _VenueMapPreviewState();
}

class _VenueMapPreviewState extends State<_VenueMapPreview> {
  static const _styleUrl = 'https://tiles.openfreemap.org/styles/liberty';
  static const _loadTimeout = Duration(seconds: 12);

  Timer? _timeout;
  bool _loaded = false;
  bool _failed = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _startTimeout();
  }

  @override
  void didUpdateWidget(covariant _VenueMapPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      _timeout?.cancel();
      _loaded = false;
      _failed = false;
      _attempt++;
      _startTimeout();
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  void _startTimeout() {
    _timeout = Timer(_loadTimeout, () {
      if (!mounted || _loaded) return;
      setState(() => _failed = true);
    });
  }

  void _onMapLoaded() {
    if (!mounted || _loaded) return;
    _timeout?.cancel();
    setState(() => _loaded = true);
  }

  void _retry() {
    setState(() {
      _loaded = false;
      _failed = false;
      _attempt++;
    });
    _startTimeout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_failed) {
      return _MapUnavailable(
        label: widget.unavailableLabel,
        retryLabel: widget.retryLabel,
        onRetry: _retry,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        MapLibreMap(
          key: ValueKey('${widget.latitude},${widget.longitude}:$_attempt'),
          styleString: _styleUrl,
          initialCameraPosition: CameraPosition(
            target: LatLng(widget.latitude, widget.longitude),
            zoom: 15,
          ),
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          doubleClickZoomEnabled: false,
          dragEnabled: false,
          compassEnabled: false,
          logoEnabled: false,
          onStyleLoadedCallback: _onMapLoaded,
          onMapIdle: _onMapLoaded,
        ),
        IgnorePointer(
          child: Center(
            child: Transform.translate(
              offset: const Offset(0, -18),
              child: Icon(
                Icons.location_on_rounded,
                size: 42,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
        if (!_loaded)
          ColoredBox(
            color: theme.colorScheme.surfaceContainerLow,
            child: Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MapUnavailable extends StatelessWidget {
  const _MapUnavailable({required this.label, this.retryLabel, this.onRetry});

  final String label;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerLow,
      child: Center(
        child: onRetry == null
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            : TextButton(onPressed: onRetry, child: Text(retryLabel ?? label)),
      ),
    );
  }
}

class _BottomBookingBar extends StatelessWidget {
  const _BottomBookingBar({
    required this.money,
    required this.subline,
    required this.enabled,
    required this.label,
    required this.onPressed,
  });
  final String money;
  final String subline;
  final bool enabled;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 10),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    money,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(138, 54),
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 20,
                  ),
                  backgroundColor: enabled
                      ? scheme.primary
                      : scheme.surfaceContainerHigh,
                  foregroundColor: enabled
                      ? scheme.onPrimary
                      : scheme.onSurfaceVariant,
                  disabledBackgroundColor: scheme.surfaceContainerHigh,
                  disabledForegroundColor: scheme.onSurfaceVariant,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _sectionHeading(BuildContext context, String title) => Text(
  title,
  style: Theme.of(
    context,
  ).textTheme.titleLarge?.copyWith(fontSize: 24, fontWeight: FontWeight.w800),
);

bool _sameDay(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

bool _sameSlot(Slot slot, Slot? selected) =>
    selected != null && slot.start.toUtc() == selected.start.toUtc();

String _clock(BuildContext context, DateTime dateTime) => _latinDigits(
  DateFormat(
    'HH:mm',
    Localizations.localeOf(context).toLanguageTag(),
  ).format(dateTime),
);

String _formatSelectedSummary(BuildContext context, Field field, Slot slot) {
  final local = field.local(slot.start);
  final end = local.add(const Duration(hours: 1));
  final locale = Localizations.localeOf(context).toLanguageTag();
  final date = _latinDigits(DateFormat('EEE d MMM', locale).format(local));
  final startTime = _clock(context, local);
  final endTime = _clock(context, end);
  return AppLocalizations.of(context)!.timeRangeTo(date, startTime, endTime);
}

String _latinDigits(Object value) => value
    .toString()
    .replaceAll('٠', '0')
    .replaceAll('١', '1')
    .replaceAll('٢', '2')
    .replaceAll('٣', '3')
    .replaceAll('٤', '4')
    .replaceAll('٥', '5')
    .replaceAll('٦', '6')
    .replaceAll('٧', '7')
    .replaceAll('٨', '8')
    .replaceAll('٩', '9')
    .replaceAll('۰', '0')
    .replaceAll('۱', '1')
    .replaceAll('۲', '2')
    .replaceAll('۳', '3')
    .replaceAll('۴', '4')
    .replaceAll('۵', '5')
    .replaceAll('۶', '6')
    .replaceAll('۷', '7')
    .replaceAll('۸', '8')
    .replaceAll('۹', '9');

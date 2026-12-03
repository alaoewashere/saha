import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../theme/saha_theme.dart';
import 'repository.dart';

enum BookingCardState {
  awaitingReceipt,
  reviewing,
  retryReceipt,
  confirmed,
  completed,
  cancelled,
  expired,
  rejectedFinal,
  unavailable,
}

class BookingSegmentControl extends StatelessWidget {
  const BookingSegmentControl({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final labels = [t.bookingUpcoming, t.bookingPast, t.bookingCancelled];
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++)
            _buildSegment(context, theme, labels[index], index),
        ],
      ),
    );
  }

  Widget _buildSegment(
    BuildContext context,
    ThemeData theme,
    String label,
    int index,
  ) {
    final selected = selectedIndex == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          key: ValueKey('booking-segment-$index'),
          borderRadius: BorderRadius.circular(24),
          onTap: () => onChanged(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? theme.colorScheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BookingCardWidget extends StatelessWidget {
  const BookingCardWidget({
    super.key,
    required this.booking,
    required this.state,
    required this.now,
    required this.onOpen,
    this.onUpload,
    this.onDirections,
    this.onBookAgain,
  });

  final Map<String, dynamic> booking;
  final BookingCardState state;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback? onUpload;
  final VoidCallback? onDirections;
  final VoidCallback? onBookAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final field = booking['field'] as Field?;
    final bookingId = booking['id']?.toString() ?? 'booking';
    final status = _statusLabel(t);
    final statusColor = _statusColor(theme);

    return Card(
      key: ValueKey('booking-card-$bookingId'),
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _VenueThumbnail(photo: field?.photo),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          field?.name ??
                              (booking['venue_name'] as String? ??
                                  t.bookingVenueUnavailable),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _dateTimeRange(context),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          status,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(
                height: 1,
                thickness: 1,
                color: theme.colorScheme.outlineVariant,
              ),
              const SizedBox(height: 10),
              ..._stateContent(context),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(AppLocalizations t) => switch (state) {
    BookingCardState.awaitingReceipt => t.bookingUploadReceiptStatus,
    BookingCardState.reviewing => t.bookingOwnerReviewing,
    BookingCardState.retryReceipt => t.bookingRetryReceiptStatus,
    BookingCardState.confirmed => t.bookingStatusConfirmed,
    BookingCardState.completed => t.bookingStatusCompleted,
    BookingCardState.cancelled => t.bookingStatusCancelled,
    BookingCardState.expired => t.bookingStatusExpired,
    BookingCardState.rejectedFinal => t.bookingStatusRejected,
    BookingCardState.unavailable => t.bookingStatusUnavailable,
  };

  Color _statusColor(ThemeData theme) => switch (state) {
    BookingCardState.awaitingReceipt ||
    BookingCardState.reviewing => theme.extension<SahaDesignTokens>()!.warning,
    BookingCardState.retryReceipt => theme.colorScheme.error,
    BookingCardState.confirmed ||
    BookingCardState.completed => theme.colorScheme.primary,
    BookingCardState.rejectedFinal => theme.colorScheme.onSurfaceVariant,
    BookingCardState.cancelled ||
    BookingCardState.expired ||
    BookingCardState.unavailable => theme.colorScheme.onSurfaceVariant,
  };

  List<Widget> _stateContent(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context)!;
    final currency = booking['currency_code'] as String? ?? 'IQD';
    final option = booking['payment_option'] as String?;
    final offeredAmount = _intValue(
      booking['amount_to_send_minor'] ?? booking['amount_due_minor'],
    );
    final verifiedAmount = _intValue(booking['verified_amount_minor']);
    final amount = switch (state) {
      BookingCardState.confirmed ||
      BookingCardState.completed => verifiedAmount,
      BookingCardState.reviewing => offeredAmount,
      _ => null,
    };
    final children = <Widget>[];

    if (state == BookingCardState.reviewing) {
      children.addAll([
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            minHeight: 5,
            value: 2 / 3,
            color: theme.colorScheme.primary,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          t.bookingApprovalNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        _amountRow(
          context,
          option == 'deposit_50' ? t.bookingDepositLabel : t.bookingPaidInFull,
          offeredAmount,
          currency,
        ),
      ]);
    } else if (state == BookingCardState.awaitingReceipt ||
        state == BookingCardState.retryReceipt) {
      final deadline = DateTime.tryParse(
        (state == BookingCardState.awaitingReceipt
                    ? booking['hold_expires_at']
                    : booking['retry_deadline'])
                as String? ??
            '',
      )?.toUtc();
      children.add(
        Row(
          children: [
            if (deadline != null && deadline.isAfter(now))
              Expanded(
                child: Text(
                  _timeLeft(context, deadline.difference(now)),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _statusColor(theme),
                  ),
                ),
              )
            else
              const Spacer(),
            if (onUpload != null)
              FilledButton(
                onPressed: onUpload,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: _primaryBookingActionLabel(
                  context,
                  state == BookingCardState.retryReceipt
                      ? t.bookingUploadNewReceipt
                      : t.bookingUploadReceipt,
                ),
              ),
          ],
        ),
      );
    } else if (state == BookingCardState.confirmed ||
        state == BookingCardState.completed) {
      if (amount != null) {
        children.add(
          _amountRow(
            context,
            state == BookingCardState.completed
                ? t.bookingPaidLabel
                : t.bookingPaidLabel,
            amount,
            currency,
          ),
        );
      }
      if (state == BookingCardState.confirmed && onDirections != null) {
        children.add(const SizedBox(height: 10));
        children.add(
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onOpen,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  child: _primaryBookingActionLabel(
                    context,
                    t.bookingViewReceipt,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: onDirections,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
                  ),
                  child: _tonalBookingActionLabel(context, t.bookingDirections),
                ),
              ),
            ],
          ),
        );
      } else if (state == BookingCardState.confirmed) {
        children.add(const SizedBox(height: 10));
        children.add(
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onOpen,
              style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
              child: _primaryBookingActionLabel(context, t.bookingViewReceipt),
            ),
          ),
        );
      }
      if (state == BookingCardState.completed) {
        children.add(const SizedBox(height: 10));
        children.add(
          Row(
            children: [
              if (onBookAgain != null)
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: onBookAgain,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      backgroundColor: theme.colorScheme.primaryContainer,
                      foregroundColor: theme.colorScheme.onPrimaryContainer,
                    ),
                    child: _tonalBookingActionLabel(
                      context,
                      t.bookingBookAgain,
                    ),
                  ),
                ),
              if (onBookAgain != null) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpen,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  child: _outlinedBookingActionLabel(context, t.bookingReceipt),
                ),
              ),
            ],
          ),
        );
      }
    } else if (state == BookingCardState.cancelled ||
        state == BookingCardState.expired ||
        state == BookingCardState.rejectedFinal) {
      if (onBookAgain != null) {
        children.add(
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.tonal(
              onPressed: onBookAgain,
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 44),
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
              ),
              child: _tonalBookingActionLabel(context, t.bookingBookAgain),
            ),
          ),
        );
      }
    }
    return children;
  }

  Widget _amountRow(
    BuildContext context,
    String label,
    int? amount,
    String currency,
  ) {
    final theme = Theme.of(context);
    if (amount == null) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatBookingAmount(context, amount, currency),
          textAlign: TextAlign.end,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  String _dateTimeRange(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final start = DateTime.tryParse(booking['slot_start'] as String? ?? '');
    final end = DateTime.tryParse(booking['slot_end'] as String? ?? '');
    if (start == null || end == null) {
      return AppLocalizations.of(context)!.bookingDateUnavailable;
    }
    final startLocal = _venueWallTime(start);
    final endLocal = _venueWallTime(end);
    final date = DateFormat('EEEE d MMMM', locale).format(startLocal);
    final startClock = DateFormat.jm(locale).format(startLocal);
    final endClock = DateFormat.jm(locale).format(endLocal);
    return AppLocalizations.of(
      context,
    )!.timeRangeTo(date, startClock, endClock);
  }

  DateTime _venueWallTime(DateTime value) {
    // Current supported market time zones are Asia/Baghdad and Europe/Istanbul,
    // both UTC+03. This conversion never depends on the customer's device zone.
    final field = booking['field'] as Field?;
    final timeZone = field?.timezone ?? booking['market_timezone'] as String?;
    final offset = switch (timeZone) {
      'Asia/Baghdad' || 'Europe/Istanbul' => const Duration(hours: 3),
      _ => Duration.zero,
    };
    return value.toUtc().add(offset);
  }

  String _timeLeft(BuildContext context, Duration remaining) {
    final totalMinutes = (remaining.inSeconds + 59) ~/ 60;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    final locale = Localizations.localeOf(context).toString();
    final numbers = NumberFormat.decimalPattern(locale);
    return AppLocalizations.of(
      context,
    )!.bookingTimeLeft(numbers.format(hours), numbers.format(minutes));
  }

  int? _intValue(Object? value) => (value as num?)?.toInt();
}

String formatBookingAmount(
  BuildContext context,
  int amountMinor,
  String currency,
) {
  final language = Localizations.localeOf(context).languageCode;
  final digits = currency == 'TRY' && amountMinor % 100 != 0 ? 2 : 0;
  final value = currency == 'TRY' ? amountMinor / 100 : amountMinor;
  final formatted = NumberFormat.decimalPatternDigits(
    locale: language,
    decimalDigits: digits,
  ).format(value);
  if (currency == 'TRY') return '₺$formatted';
  if (language == 'ar') return '$formatted د.ع';
  return 'IQD $formatted';
}

Text _primaryBookingActionLabel(BuildContext context, String label) => Text(
  label,
  style: Theme.of(context).textTheme.labelLarge?.copyWith(
    color: Theme.of(context).colorScheme.onPrimary,
    fontWeight: FontWeight.w600,
  ),
);

Text _tonalBookingActionLabel(BuildContext context, String label) => Text(
  label,
  style: Theme.of(context).textTheme.labelLarge?.copyWith(
    color: Theme.of(context).colorScheme.onPrimaryContainer,
    fontWeight: FontWeight.w600,
  ),
);

Text _outlinedBookingActionLabel(BuildContext context, String label) => Text(
  label,
  style: Theme.of(context).textTheme.labelLarge?.copyWith(
    color: Theme.of(context).colorScheme.onSurface,
    fontWeight: FontWeight.w600,
  ),
);

class BookingSkeletonCard extends StatelessWidget {
  const BookingSkeletonCard({super.key, required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final skeleton = theme.colorScheme.surfaceContainerLow;
    return Card(
      key: ValueKey('booking-skeleton-$index'),
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                _SkeletonBlock(
                  color: skeleton,
                  width: 54,
                  height: 54,
                  radius: 16,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SkeletonBlock(color: skeleton, width: 160, height: 14),
                      const SizedBox(height: 8),
                      _SkeletonBlock(color: skeleton, width: 210, height: 12),
                      const SizedBox(height: 8),
                      _SkeletonBlock(color: skeleton, width: 120, height: 12),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SkeletonBlock(
                    color: skeleton,
                    width: 110,
                    height: 14,
                  ),
                ),
                const SizedBox(width: 20),
                _SkeletonBlock(color: skeleton, width: 92, height: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    required this.color,
    required this.width,
    required this.height,
    this.radius = 5,
  });

  final Color color;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class _VenueThumbnail extends StatelessWidget {
  const _VenueThumbnail({this.photo});
  final String? photo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imageUrl = photo?.trim();
    final fallback = Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.sports_soccer_rounded,
        color: theme.colorScheme.onPrimaryContainer,
        size: 25,
      ),
    );
    if (imageUrl == null || imageUrl.isEmpty) return fallback;
    final image = imageUrl.startsWith('assets/')
        ? Image.asset(
            imageUrl,
            width: 54,
            height: 54,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => fallback,
          )
        : Image.network(
            imageUrl,
            width: 54,
            height: 54,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => fallback,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(width: 54, height: 54, child: image),
    );
  }
}

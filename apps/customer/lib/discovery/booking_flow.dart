import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:barcode_widget/barcode_widget.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../brand/saha_brand_lockup.dart';
import '../l10n/app_localizations.dart';
import '../theme/palette.dart';
import 'receipt_temp_cleanup.dart';
import 'repository.dart';
import 'widgets.dart';

class BookingFlowScreen extends StatefulWidget {
  const BookingFlowScreen({
    super.key,
    required this.repository,
    this.field,
    this.slot,
    this.bookingId,
  });

  final SupabaseDiscoveryRepository repository;
  final Field? field;
  final Slot? slot;
  final String? bookingId;

  @override
  State<BookingFlowScreen> createState() => _BookingFlowScreenState();
}

enum _BookingStage {
  loading,
  payment,
  upload,
  waiting,
  confirmed,
  rejected,
  expired,
  error,
}

const _enablePdfReceiptFiles = bool.fromEnvironment(
  'SAHA_ENABLE_PDF_RECEIPTS',
  defaultValue: true,
);
const _maxReceiptBytes = 10 * 1024 * 1024;

class _BookingFlowScreenState extends State<BookingFlowScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final _picker = ImagePicker();
  late final AnimationController _printController;
  late final AnimationController _spotlightController;
  Timer? _countdownTicker;
  RealtimeChannel? _bookingChannel;
  _BookingStage _stage = _BookingStage.loading;
  Map<String, dynamic>? _booking;
  Map<String, dynamic>? _payment;
  Map<String, dynamic>? _bank;
  String _paymentOption = 'deposit_50';
  String? _bookingId;
  String? _message;
  String? _uploadedPath;
  String? _receiptError;
  Uint8List? _receiptBytes;
  String? _receiptName;
  String? _receiptContentType;
  bool _receiptIsPdf = false;
  double _uploadProgress = 0;
  final ValueNotifier<Offset?> _zonePointer = ValueNotifier(null);
  bool _dragActive = false;
  ui.Picture? _dotPicture;
  Size? _dotPictureSize;
  Color? _dotPictureColor;
  bool _busy = false;
  bool _deadlineRefreshStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _printController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _spotlightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final deadline = _deadline;
      if (deadline == null) return;
      setState(() {});
      if (!deadline.isAfter(DateTime.now().toUtc()) &&
          !_deadlineRefreshStarted) {
        _deadlineRefreshStarted = true;
        unawaited(_refreshBooking());
      }
    });
    if (widget.bookingId != null) {
      _bookingId = widget.bookingId;
      unawaited(_loadExistingBooking());
    } else {
      unawaited(_startHold());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTicker?.cancel();
    _printController.dispose();
    _spotlightController.dispose();
    _zonePointer.dispose();
    _dotPicture?.dispose();
    final channel = _bookingChannel;
    if (channel != null) {
      unawaited(widget.repository.client.removeChannel(channel));
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _bookingId != null && !_busy) {
      unawaited(_refreshBooking());
    }
  }

  Future<void> _startHold() async {
    final field = widget.field;
    final slot = widget.slot;
    if (field == null || slot == null) {
      setState(() {
        _message = AppLocalizations.of(context)!.bookingEligibilityMissing;
        _stage = _BookingStage.error;
      });
      return;
    }
    if (!widget.repository.signedIn) {
      setState(() {
        _message = AppLocalizations.of(context)!.signInToBook;
        _stage = _BookingStage.error;
      });
      return;
    }
    setState(() => _busy = true);
    try {
      final readiness = await widget.repository.customerBookingReadiness(
        field.id,
      );
      if (readiness?['payment_destination_ready'] != true) {
        throw StateError('venue_payment_details_unavailable');
      }
      if (readiness?['checkout_enabled'] != true) {
        throw StateError('venue_subscription_not_eligible');
      }
      final hold = await widget.repository.createBookingHold(
        venueId: field.id,
        slotStart: slot.start,
        paymentOption: _paymentOption,
      );
      _bookingId = hold['booking_id'] as String?;
      if (_bookingId == null) throw StateError('booking_hold_not_created');
      _booking = {...hold, 'status': 'held'};
      _payment = {
        'payment_option': hold['payment_option'],
        'price_minor': hold['price_minor'],
        'chosen_amount_minor': hold['amount_to_send_minor'],
        'amount_to_send_minor': hold['amount_to_send_minor'],
        'remaining_amount_minor': hold['remaining_amount_minor'],
      };
      _bank = await widget.repository.bookingPaymentDetails(_bookingId!);
      _listenToBooking();
      if (!mounted) return;
      setState(() {
        _stage = _BookingStage.payment;
        _busy = false;
        _message = null;
      });
      unawaited(_refreshBooking());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = _friendlyBookingError(context, error);
        _stage = _BookingStage.error;
        _busy = false;
      });
    }
  }

  Future<void> _loadExistingBooking() async {
    _listenToBooking();
    await _refreshBooking(initial: true);
  }

  Future<void> _refreshBooking({bool initial = false}) async {
    final id = _bookingId;
    if (id == null || _busy) return;
    try {
      final oldStage = _stage;
      final state = await widget.repository.bookingState(id);
      if (!mounted) return;
      if (state == null) {
        setState(() {
          _message = AppLocalizations.of(context)!.loadFailed;
          _stage = _BookingStage.error;
          _busy = false;
        });
        return;
      }
      final payment = await widget.repository.bookingPayment(id);
      Map<String, dynamic>? bank;
      if (!['expired', 'cancelled'].contains(state['status'])) {
        bank = await widget.repository.bookingPaymentDetails(id);
      }
      if (!mounted) return;
      final status = state['status'] as String? ?? '';
      final deadline = _deadlineFrom(state);
      var next = switch (status) {
        'held' => _BookingStage.payment,
        'receipt_submitted' => _BookingStage.waiting,
        'confirmed' => _BookingStage.confirmed,
        'rejected' => _BookingStage.rejected,
        'expired' || 'cancelled' => _BookingStage.expired,
        _ => _BookingStage.error,
      };
      if (deadline != null &&
          !deadline.isAfter(DateTime.now().toUtc()) &&
          (status == 'held' || status == 'rejected')) {
        next = _BookingStage.expired;
      }
      setState(() {
        _booking = state;
        _payment = payment;
        _bank = bank;
        _paymentOption =
            (payment?['payment_option'] as String?) ??
            (state['payment_option'] as String?) ??
            'deposit_50';
        _stage = next;
        _busy = false;
        if (next != _BookingStage.error) _message = null;
        _deadlineRefreshStarted =
            deadline != null && !deadline.isAfter(DateTime.now().toUtc());
      });
      if (next == _BookingStage.confirmed &&
          oldStage != _BookingStage.confirmed) {
        if (!MediaQuery.disableAnimationsOf(context)) {
          unawaited(_printController.forward(from: 0));
        } else {
          _printController.value = 1;
        }
      } else if (initial && next == _BookingStage.confirmed) {
        _printController.value = 1;
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = _friendlyBookingError(context, error);
        _stage = _BookingStage.error;
        _busy = false;
      });
    }
  }

  void _listenToBooking() {
    final id = _bookingId;
    if (id == null || _bookingChannel != null) return;
    _bookingChannel = widget.repository.client
        .channel('customer-booking-$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: id,
          ),
          callback: (_) => unawaited(_refreshBooking()),
        )
        .subscribe();
  }

  Future<void> _choosePaymentOption(String value) async {
    if (value == _paymentOption || _bookingId == null || _busy) return;
    final previous = _paymentOption;
    setState(() {
      _paymentOption = value;
      _busy = true;
      _message = null;
    });
    try {
      await widget.repository.setBookingPaymentOption(
        bookingId: _bookingId!,
        paymentOption: value,
      );
      final payment = await widget.repository.bookingPayment(_bookingId!);
      if (!mounted) return;
      setState(() {
        _payment = payment;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _paymentOption = previous;
        _message = _friendlyBookingError(context, error);
        _busy = false;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final t = AppLocalizations.of(context)!;
    XFile? selected;
    try {
      selected = await _picker.pickImage(source: source);
      if (selected == null) return;
      if (await selected.length() > _maxReceiptBytes) {
        unawaited(discardPickerTemporaryFile(selected.path));
        _setReceiptError(t.errorFileSize);
        return;
      }
      final bytes = await selected.readAsBytes();
      unawaited(discardPickerTemporaryFile(selected.path));
      await _selectReceipt(selected.name, bytes);
    } catch (_) {
      if (selected != null) {
        unawaited(discardPickerTemporaryFile(selected.path));
      }
      if (mounted) _setReceiptError(t.receiptUploadFailed);
    }
  }

  Future<void> _pickPdf() async {
    if (!_enablePdfReceiptFiles) return;
    final t = AppLocalizations.of(context)!;
    try {
      final selected = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (selected.isEmpty) return;
      final file = selected.first;
      final fileSize = await file.length();
      if (fileSize != null && fileSize > _maxReceiptBytes) {
        _setReceiptError(t.errorFileSize);
        return;
      }
      await _selectReceipt(file.name, await file.readAsBytes());
    } catch (_) {
      if (mounted) _setReceiptError(t.receiptUploadFailed);
    }
  }

  bool get _supportsDesktopDrop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  Future<void> _handleDroppedFile(DropDoneDetails details) async {
    if (details.files.isEmpty || _busy) return;
    final file = details.files.first;
    final t = AppLocalizations.of(context)!;
    try {
      if (await file.length() > _maxReceiptBytes) {
        _setReceiptError(t.errorFileSize);
        return;
      }
      await _selectReceipt(file.name, await file.readAsBytes());
    } catch (_) {
      if (mounted) _setReceiptError(t.receiptUploadFailed);
    }
  }

  Future<void> _selectReceipt(String name, Uint8List sourceBytes) async {
    final t = AppLocalizations.of(context)!;
    if (sourceBytes.length > _maxReceiptBytes) {
      _setReceiptError(t.errorFileSize);
      return;
    }
    final extension = name.toLowerCase().split('.').last;
    final isPdf = extension == 'pdf' && _startsWithAscii(sourceBytes, '%PDF-');
    if (isPdf) {
      if (!_enablePdfReceiptFiles) {
        _setReceiptError(t.errorFileType);
        return;
      }
      if (!mounted) return;
      setState(() {
        _receiptBytes = sourceBytes;
        _receiptName = _safeFileName(name);
        _receiptContentType = 'application/pdf';
        _receiptIsPdf = true;
        _uploadedPath = null;
        _receiptError = null;
        _uploadProgress = 0;
      });
      return;
    }

    final imageKind = _receiptImageKind(sourceBytes);
    final extensionAllowed = const {
      'jpg',
      'jpeg',
      'png',
      'heic',
    }.contains(extension);
    if (imageKind == null || !extensionAllowed || extension == 'pdf') {
      _setReceiptError(t.errorFileType);
      return;
    }
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        sourceBytes,
        minWidth: 2000,
        minHeight: 2000,
        quality: 85,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (compressed.isEmpty) {
        _setReceiptError(t.errorFileType);
        return;
      }
      if (!mounted) return;
      setState(() {
        _receiptBytes = compressed;
        _receiptName = _safeFileName(name);
        _receiptContentType = 'image/jpeg';
        _receiptIsPdf = false;
        _uploadedPath = null;
        _receiptError = null;
        _uploadProgress = 0;
      });
    } catch (_) {
      _setReceiptError(t.errorFileType);
    }
  }

  void _setReceiptError(String message) {
    if (!mounted) return;
    setState(() => _receiptError = message);
  }

  Future<void> _showReceiptPicker() async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    final t = AppLocalizations.of(context)!;
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(t.sheetPhotoLibrary),
              onTap: () => Navigator.pop(context, 'library'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(t.sheetCamera),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            if (_enablePdfReceiptFiles)
              ListTile(
                leading: const Icon(Icons.folder_open_outlined),
                title: Text(t.sheetFiles),
                onTap: () => Navigator.pop(context, 'files'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    switch (source) {
      case 'library':
        await _pickImage(ImageSource.gallery);
        break;
      case 'camera':
        await _pickImage(ImageSource.camera);
        break;
      case 'files':
        await _pickPdf();
        break;
      case null:
        break;
    }
  }

  Future<void> _sendReceipt() async {
    final id = _bookingId;
    final bytes = _receiptBytes;
    final contentType = _receiptContentType;
    if (id == null || bytes == null || contentType == null || _busy) return;
    setState(() {
      _busy = true;
      _receiptError = null;
      _uploadProgress = 0;
    });
    try {
      final extension = _receiptIsPdf ? 'pdf' : 'jpg';
      final path = _uploadedPath ?? '$id/${_newUuid()}.$extension';
      _uploadedPath = path;
      await widget.repository.uploadBookingReceipt(
        path: path,
        bytes: bytes,
        contentType: contentType,
        onProgress: (progress) {
          if (!mounted) return;
          if ((progress - _uploadProgress).abs() >= .01 || progress >= 1) {
            setState(
              () => _uploadProgress = progress.clamp(0.0, 1.0).toDouble(),
            );
          }
        },
      );
      await widget.repository.scanBookingReceipt(
        bookingId: id,
        storagePath: path,
      );
      await widget.repository.submitBookingReceipt(
        bookingId: id,
        storagePath: path,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _receiptBytes = null;
        _receiptName = null;
        _receiptContentType = null;
        _receiptIsPdf = false;
        _uploadedPath = null;
        _uploadProgress = 0;
      });
      await _refreshBooking();
    } catch (error) {
      if (!mounted) return;
      final localization = AppLocalizations.of(context)!;
      setState(() {
        _busy = false;
        _receiptError =
            error is StateError && error.message == 'receipt_scan_blocked'
            ? localization.receiptScanBlocked
            : error is StateError && error.message == 'receipt_scan_unavailable'
            ? localization.receiptScanUnavailable
            : localization.receiptUploadFailed;
      });
      if (_remaining <= Duration.zero) unawaited(_refreshBooking());
    }
  }

  bool _startsWithAscii(Uint8List bytes, String text) {
    if (bytes.length < text.length) return false;
    for (var i = 0; i < text.length; i++) {
      if (bytes[i] != text.codeUnitAt(i)) return false;
    }
    return true;
  }

  String? _receiptImageKind(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'jpeg';
    }
    const png = [137, 80, 78, 71, 13, 10, 26, 10];
    if (bytes.length >= png.length) {
      var matchesPng = true;
      for (var i = 0; i < png.length; i++) {
        if (bytes[i] != png[i]) {
          matchesPng = false;
          break;
        }
      }
      if (matchesPng) return 'png';
    }
    if (bytes.length >= 12 && _startsWithAscii(bytes.sublist(4, 8), 'ftyp')) {
      final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
      if (const {
        'heic',
        'heix',
        'hevc',
        'hevx',
        'mif1',
        'msf1',
      }.contains(brand)) {
        return 'heic';
      }
    }
    return null;
  }

  String _safeFileName(String name) {
    final baseName = name.split(RegExp(r'[/\\]')).last.trim();
    return baseName.isEmpty ? 'receipt' : baseName;
  }

  void _setZonePointer(Offset? pointer) {
    if (!MediaQuery.disableAnimationsOf(context)) {
      if (_zonePointer.value == null && pointer != null) {
        _spotlightController.forward();
      } else if (_zonePointer.value != null && pointer == null) {
        _spotlightController.reverse();
      }
    }
    _zonePointer.value = pointer;
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.copied)),
    );
  }

  Future<void> _handleBack() async {
    if (_busy) return;
    if (_stage == _BookingStage.upload && _receiptBytes != null) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(AppLocalizations.of(context)!.receiptBackConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(AppLocalizations.of(context)!.back),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (leave != true) return;
      _receiptBytes = null;
      _receiptName = null;
      _receiptContentType = null;
      _receiptIsPdf = false;
      _uploadedPath = null;
    }
    if (_stage == _BookingStage.upload && _bookingId != null) {
      setState(() => _stage = _BookingStage.payment);
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _viewBookings() => context.go('/?tab=bookings');

  void _chooseAnotherTime() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  Future<void> _reprint() async {
    if (MediaQuery.disableAnimationsOf(context)) {
      _printController.value = 1;
    } else {
      await _printController.forward(from: 0);
    }
  }

  DateTime? get _deadline => _deadlineFrom(_booking);

  Duration get _remaining {
    final deadline = _deadline;
    if (deadline == null) return Duration.zero;
    final left = deadline.difference(DateTime.now().toUtc());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final title = switch (_stage) {
      _BookingStage.payment => t.paymentTitle,
      _BookingStage.upload => t.uploadReceiptTitle,
      _BookingStage.waiting => t.waitingOwner,
      _BookingStage.confirmed => t.bookingConfirmed,
      _BookingStage.rejected => t.receiptRejected,
      _BookingStage.expired => t.timeRanOut,
      _ => t.paymentTitle,
    };
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          tooltip: t.back,
          onPressed: _handleBack,
          icon: const BackButtonIcon(),
        ),
      ),
      body: _stage == _BookingStage.loading
          ? const Center(child: CircularProgressIndicator())
          : _stage == _BookingStage.error
          ? _errorBody(context)
          : _stage == _BookingStage.upload
          ? MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: _uploadBody(context),
            )
          : ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24),
              children: [
                if (_stage == _BookingStage.payment) _paymentBody(context),
                if (_stage == _BookingStage.waiting) _waitingBody(context),
                if (_stage == _BookingStage.confirmed) _confirmedBody(context),
                if (_stage == _BookingStage.rejected) _rejectedBody(context),
                if (_stage == _BookingStage.expired) _expiredBody(context),
              ],
            ),
      bottomNavigationBar: _bottomBar(context),
    );
  }

  Widget _paymentBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final title =
        _booking?['venue_name'] as String? ?? widget.field?.name ?? '';
    final currency =
        _booking?['currency_code'] as String? ??
        widget.field?.currency ??
        'IQD';
    final price =
        (_payment?['price_minor'] as num?)?.toInt() ??
        (_booking?['price_minor'] as num?)?.toInt() ??
        widget.field?.price;
    final amount = (_payment?['amount_to_send_minor'] as num?)?.toInt() ?? 0;
    final remaining =
        (_payment?['remaining_amount_minor'] as num?)?.toInt() ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _holdCard(context),
        const SizedBox(height: 14),
        _summaryCard(context, title),
        const SizedBox(height: 24),
        Text(
          t.howMuchPayNow,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        _paymentChoice(
          context,
          value: 'deposit_50',
          title: t.deposit,
          subtitle: t.depositSubtitle,
          amount: cardFieldMoney(
            context,
            (price ?? 0) ~/ 2 + (price ?? 0) % 2,
            currency,
          ),
        ),
        const SizedBox(height: 10),
        _paymentChoice(
          context,
          value: 'full',
          title: t.fullPayment,
          subtitle: t.fullPaymentSubtitle,
          amount: cardFieldMoney(context, price, currency),
        ),
        if (_message != null) ...[
          const SizedBox(height: 10),
          _inlineMessage(context, _message!),
        ],
        const SizedBox(height: 24),
        Text(
          t.sendMoneyTo,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        if (_bank == null)
          _inlineMessage(context, t.ownerBankMissing)
        else
          _bankDetailsCard(
            context,
            amount: amount,
            remaining: remaining,
            currency: currency,
          ),
        if (_bank != null) ...[
          const SizedBox(height: 14),
          Text(
            t.transferTrust,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _holdCard(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final remaining = _remaining;
    final minutes = remaining.inMinutes.toString().padLeft(2, '0');
    final seconds = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    final time = '$minutes:$seconds';
    return Semantics(
      label: '${t.holdingTime}, $time',
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                t.holdingTime,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              time,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(BuildContext context, String venueName) {
    final theme = Theme.of(context);
    final summary = _slotSummary(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            venueName,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            summary,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentChoice(
    BuildContext context, {
    required String value,
    required String title,
    required String subtitle,
    required String amount,
  }) {
    final theme = Theme.of(context);
    final selected = _paymentOption == value;
    final scheme = theme.colorScheme;
    final background = selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerLow;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title, $subtitle, $amount',
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: _busy ? null : () => unawaited(_choosePaymentOption(value)),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: selected
                              ? foreground
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    amount,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w800,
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

  Widget _bankDetailsCard(
    BuildContext context, {
    required int amount,
    required int remaining,
    required String currency,
  }) {
    final t = AppLocalizations.of(context)!;
    final bank = _bank!;
    final scheme = Theme.of(context).colorScheme;
    final amountText = cardFieldMoney(context, amount, currency);
    final iban = bank['iban'] as String? ?? '';
    return Container(
      padding: const EdgeInsetsDirectional.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          _bankRow(
            context,
            t.accountHolder,
            bank['account_holder_name'] as String? ?? '',
          ),
          _rowDivider(context),
          _bankRow(context, t.bankName, bank['bank_name'] as String? ?? ''),
          _rowDivider(context),
          _copyRow(context, t.ibanLabel, iban, () => _copy(iban), ltr: true),
          _rowDivider(context),
          _copyRow(
            context,
            t.amountToSend,
            amountText,
            () => _copy(amountText),
            ltr: true,
          ),
          if (_paymentOption == 'deposit_50' && remaining > 0) ...[
            _rowDivider(context),
            _bankRow(
              context,
              t.leftToPay,
              cardFieldMoney(context, remaining, currency),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bankRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SelectableText(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _copyRow(
    BuildContext context,
    String label,
    String value,
    VoidCallback onCopy, {
    bool ltr = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: ltr
                      ? ui.TextDirection.ltr
                      : Directionality.of(context),
                  child: SelectableText(
                    value,
                    maxLines: 2,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          TextButton(
            onPressed: onCopy,
            child: Text(AppLocalizations.of(context)!.copy),
          ),
        ],
      ),
    );
  }

  Widget _rowDivider(BuildContext context) => Divider(
    height: 1,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .5),
  );

  Widget _uploadBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _holdCard(context),
          const SizedBox(height: 14),
          Text(
            t.uploadHint,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: _receiptDropZone(context)),
          if (_receiptError != null) ...[
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _receiptError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy || _receiptBytes == null
                        ? _showReceiptPicker
                        : _sendReceipt,
                    child: Text(t.tryAgain),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _receiptDropZone(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final motionReduced = MediaQuery.disableAnimationsOf(context);
    final zone = LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final picture = _cachedDotPicture(size, scheme.onSurfaceVariant);
        final semanticLabel = _receiptName == null
            ? t.receiptFileAccessibility
            : '$_receiptName, ${_formatFileSize(_receiptBytes?.length ?? 0)}';
        Widget content = ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: CustomPaint(
            painter: _ReceiptDotGridPainter(
              picture: picture,
              pointer: _zonePointer,
              spotlightAnimation: _spotlightController,
              accent: scheme.primary,
              motionReduced: motionReduced,
            ),
            child: ColoredBox(
              color: scheme.surfaceContainerLow,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ValueListenableBuilder<Offset?>(
                    valueListenable: _zonePointer,
                    builder: (context, pointer, child) {
                      final center = Offset(size.width / 2, size.height / 2);
                      final displacement = pointer == null || motionReduced
                          ? Offset.zero
                          : Offset(
                              ((pointer.dx - center.dx) * .07)
                                  .clamp(-12.0, 12.0)
                                  .toDouble(),
                              ((pointer.dy - center.dy) * .07)
                                  .clamp(-12.0, 12.0)
                                  .toDouble(),
                            );
                      return Center(
                        child: AnimatedContainer(
                          duration: motionReduced
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                          transform: Matrix4.translationValues(
                            displacement.dx,
                            displacement.dy,
                            0,
                          ),
                          width: min(size.width * .78, 460),
                          constraints: const BoxConstraints(minHeight: 210),
                          decoration: BoxDecoration(
                            color: _dragActive
                                ? scheme.surfaceContainerHighest
                                : scheme.surface,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: _receiptCardContents(context, t),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
        content = Semantics(
          button: true,
          enabled: !_busy,
          liveRegion: _receiptName != null,
          label: semanticLabel,
          hint: _receiptBytes == null ? t.chooseFileFirst : null,
          onTap: _busy ? null : _showReceiptPicker,
          child: FocusableActionDetector(
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  unawaited(_showReceiptPicker());
                  return null;
                },
              ),
            },
            child: MouseRegion(
              onHover: (event) => _setZonePointer(event.localPosition),
              onExit: (_) => _setZonePointer(null),
              child: Listener(
                onPointerDown: (event) {
                  _setZonePointer(event.localPosition);
                  if (motionReduced) setState(() => _dragActive = true);
                },
                onPointerMove: (event) => _setZonePointer(event.localPosition),
                onPointerUp: (event) {
                  _setZonePointer(
                    event.kind == PointerDeviceKind.mouse
                        ? event.localPosition
                        : null,
                  );
                  if (motionReduced) setState(() => _dragActive = false);
                },
                onPointerCancel: (_) {
                  _setZonePointer(null);
                  setState(() => _dragActive = false);
                },
                child: InkWell(
                  onTap: _busy ? null : _showReceiptPicker,
                  splashFactory: NoSplash.splashFactory,
                  child: _receiptBytes == null
                      ? ExcludeSemantics(child: content)
                      : content,
                ),
              ),
            ),
          ),
        );
        if (_supportsDesktopDrop) {
          content = DropTarget(
            onDragEntered: (details) {
              setState(() => _dragActive = true);
              _setZonePointer(details.localPosition);
            },
            onDragUpdated: (details) => _setZonePointer(details.localPosition),
            onDragExited: (_) {
              setState(() => _dragActive = false);
              _setZonePointer(null);
            },
            onDragDone: (details) {
              setState(() => _dragActive = false);
              _setZonePointer(null);
              unawaited(_handleDroppedFile(details));
            },
            child: content,
          );
        }
        return content;
      },
    );
    // Keep the painter's background independent from widget semantics.
    return zone;
  }

  Widget _receiptCardContents(BuildContext context, AppLocalizations t) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasFile = _receiptBytes != null;
    final card = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: hasFile
          ? _receiptPreview(context, t)
          : Padding(
              key: const ValueKey('empty-receipt'),
              padding: const EdgeInsetsDirectional.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 64,
                    height: 64,
                    transform:
                        Matrix4.translationValues(0, _dragActive ? -8 : 0, 0)
                          ..scaleByDouble(
                            _dragActive ? 1.1 : 1.0,
                            _dragActive ? 1.1 : 1.0,
                            _dragActive ? 1.1 : 1.0,
                            1,
                          ),
                    decoration: BoxDecoration(
                      color: _dragActive
                          ? scheme.primary
                          : scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      Icons.file_upload_outlined,
                      size: 30,
                      color: _dragActive
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _dragActive ? t.dropRelease : t.dropTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.dropHelp,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
    );
    return Center(child: card);
  }

  Widget _receiptPreview(BuildContext context, AppLocalizations t) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bytes = _receiptBytes!;
    return Padding(
      key: const ValueKey('selected-receipt'),
      padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 18, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_receiptIsPdf)
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'PDF',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.memory(
                bytes,
                height: 150,
                width: double.infinity,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Text(
              _receiptName ?? 'receipt',
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Text(
              _formatFileSize(bytes.length),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              TextButton(
                onPressed: _busy ? null : _showReceiptPicker,
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                child: Text(t.changeFile),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _receiptBytes = null;
                        _receiptName = null;
                        _receiptContentType = null;
                        _receiptIsPdf = false;
                        _uploadedPath = null;
                        _receiptError = null;
                        _uploadProgress = 0;
                      }),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: scheme.error,
                ),
                child: Text(t.removeFile),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatFileSize(int size) => size < 1024 * 1024
      ? '${(size / 1024).ceil()} KB'
      : '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';

  ui.Picture _cachedDotPicture(Size size, Color color) {
    if (_dotPicture != null &&
        _dotPictureSize == size &&
        _dotPictureColor == color) {
      return _dotPicture!;
    }
    _dotPicture?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = color.withValues(alpha: .25);
    for (double y = 9; y < size.height; y += 18) {
      for (double x = 9; x < size.width; x += 18) {
        canvas.drawCircle(Offset(x, y), .6, paint);
      }
    }
    _dotPicture = recorder.endRecording();
    _dotPictureSize = size;
    _dotPictureColor = color;
    return _dotPicture!;
  }

  Widget _waitingBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        Center(
          child: CircleAvatar(
            radius: 48,
            backgroundColor: theme.colorScheme.surfaceContainerLow,
            child: Icon(
              Icons.schedule_rounded,
              size: 40,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          t.waitingOwner,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t.waitingOwnerBody,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 26),
        _timelineRow(context, t.receiptSent, done: true),
        _timelineRow(context, t.ownerVerifying, current: true),
        _timelineRow(context, t.bookingConfirmed, pending: true),
        const SizedBox(height: 20),
        _summaryCard(context, _venueName),
      ],
    );
  }

  Widget _timelineRow(
    BuildContext context,
    String label, {
    bool done = false,
    bool current = false,
    bool pending = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final icon = done
        ? Icons.check_rounded
        : current
        ? Icons.circle
        : Icons.circle_outlined;
    final color = done
        ? scheme.primary
        : current
        ? scheme.primary
        : scheme.outlineVariant;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: pending ? scheme.onSurfaceVariant : scheme.onSurface,
                fontWeight: current || done ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _confirmedBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final slotEnd = DateTime.tryParse(
      _booking?['slot_end'] as String? ?? '',
    )?.toUtc();
    final isPastBooking =
        slotEnd != null && !slotEnd.isAfter(DateTime.now().toUtc());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        _printedReceipt(context),
        const SizedBox(height: 16),
        if (!isPastBooking) ...[
          Text(
            t.confirmedBody,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t.freeCancellation,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _printedReceipt(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final ink = SahaColors.light['ink']!;
    final paper = SahaColors.light['surface']!;
    final muted = SahaColors.light['muted']!;
    final dash = SahaColors.light['border']!;
    final compactId = (_bookingId ?? '').replaceAll('-', '').toUpperCase();
    final bookingCode =
        'SH-${compactId.length > 4 ? compactId.substring(compactId.length - 4) : compactId}';
    final price = (_payment?['price_minor'] as num?)?.toInt() ?? 0;
    final paid =
        (_payment?['verified_amount_minor'] as num?)?.toInt() ??
        (_payment?['amount_to_send_minor'] as num?)?.toInt() ??
        0;
    final remaining =
        (_payment?['remaining_amount_minor'] as num?)?.toInt() ?? 0;
    final currency =
        _booking?['currency_code'] as String? ??
        widget.field?.currency ??
        'IQD';
    final start = _booking?['slot_start'] as String?;
    final end = _booking?['slot_end'] as String?;
    final date = start == null
        ? ''
        : _formatDate(context, DateTime.parse(start).toUtc());
    final startTime = start == null
        ? ''
        : _formatClock(context, DateTime.parse(start).toUtc());
    final endTime = end == null
        ? ''
        : _formatClock(context, DateTime.parse(end).toUtc());
    final pitch =
        widget.field?.features.firstWhere(
          (f) => RegExp(r'^\d+v\d+$', caseSensitive: false).hasMatch(f),
          orElse: () => t.facilityTurf,
        ) ??
        t.facilityTurf;
    return Column(
      children: [
        SizedBox(
          height: 740,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PositionedDirectional(
                start: 16,
                end: 16,
                top: 112,
                bottom: 0,
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _printController,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(0, -(1 - _printController.value) * 680),
                      child: child,
                    ),
                    child: _receiptPaper(
                      context,
                      paper: paper,
                      ink: ink,
                      muted: muted,
                      dash: dash,
                      t: t,
                      bookingCode: bookingCode,
                      price: price,
                      paid: paid,
                      remaining: remaining,
                      currency: currency,
                      date: date,
                      startTime: startTime,
                      endTime: endTime,
                      pitch: pitch,
                    ),
                  ),
                ),
              ),
              Container(
                height: 132,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: SahaColors.dark['dashboard-frame']!,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: SahaColors.light['surface']!.withValues(alpha: .1),
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 16,
                        ),
                        decoration: BoxDecoration(
                          color: SahaColors.dark['surface']!,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.bookingConfirmed,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: SahaColors.dark['ink'],
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: theme.colorScheme.primary,
                              child: Icon(
                                Icons.check_rounded,
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: SahaColors.dark['background']!,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        TextButton(onPressed: _reprint, child: Text(t.printAgain)),
      ],
    );
  }

  Widget _receiptPaper(
    BuildContext context, {
    required Color paper,
    required Color ink,
    required Color muted,
    required Color dash,
    required AppLocalizations t,
    required String bookingCode,
    required int price,
    required int paid,
    required int remaining,
    required String currency,
    required String date,
    required String startTime,
    required String endTime,
    required String pitch,
  }) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: _receiptSemantic(
        context,
        bookingCode,
        paid,
        remaining,
        currency,
        date,
        startTime,
        endTime,
      ),
      child: ExcludeSemantics(
        child: ClipPath(
          clipper: _ReceiptTearClipper(),
          child: ColoredBox(
            color: paper,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 20, 18, 24),
              child: DefaultTextStyle(
                style: theme.textTheme.bodySmall!.copyWith(
                  color: ink,
                  fontFamily: 'monospace',
                  fontSize: 11,
                  height: 1.35,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SahaBrandLockup(
                      width: 128,
                      showLatin: false,
                      darkVariant: false,
                    ),
                    const SizedBox(height: 12),
                    _ReceiptDash(color: dash),
                    const SizedBox(height: 10),
                    _receiptPair(
                      context,
                      _venueName.toUpperCase(),
                      cardFieldMoney(context, price, currency),
                      ink,
                      bold: true,
                    ),
                    const SizedBox(height: 4),
                    Text(t.receiptItem(pitch), style: TextStyle(color: muted)),
                    const SizedBox(height: 10),
                    _ReceiptDash(color: dash),
                    const SizedBox(height: 10),
                    _receiptPair(context, t.dateLabel, date, ink),
                    const SizedBox(height: 4),
                    _receiptPair(
                      context,
                      t.timeLabel,
                      '$startTime – $endTime',
                      ink,
                    ),
                    const SizedBox(height: 10),
                    _ReceiptDash(color: dash),
                    const SizedBox(height: 10),
                    _receiptPair(
                      context,
                      t.paid,
                      cardFieldMoney(context, paid, currency),
                      ink,
                    ),
                    if (remaining > 0) ...[
                      const SizedBox(height: 4),
                      _receiptPair(
                        context,
                        t.leftToPay,
                        cardFieldMoney(context, remaining, currency),
                        ink,
                      ),
                    ],
                    const SizedBox(height: 8),
                    _receiptPair(
                      context,
                      t.totalPaid,
                      cardFieldMoney(context, paid, currency),
                      ink,
                      bold: true,
                      size: 17,
                    ),
                    const SizedBox(height: 10),
                    _ReceiptDash(color: dash),
                    const SizedBox(height: 10),
                    _receiptPair(context, t.bookingNo, bookingCode, ink),
                    const SizedBox(height: 4),
                    _receiptPair(context, t.paidBy, t.bankTransfer, ink),
                    const SizedBox(height: 4),
                    _receiptPair(context, t.statusLabel, t.ownerConfirmed, ink),
                    const SizedBox(height: 14),
                    Semantics(
                      excludeSemantics: true,
                      child: BarcodeWidget(
                        barcode: Barcode.code128(),
                        data: bookingCode,
                        width: 240,
                        height: 42,
                        drawText: false,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      bookingCode.split('').join(' '),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: muted,
                        fontSize: 9,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _receiptPair(
    BuildContext context,
    String label,
    String value,
    Color ink, {
    bool bold = false,
    double size = 11,
  }) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: ink,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
                fontSize: size,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Directionality(
              textDirection: ui.TextDirection.ltr,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: ink,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                  fontSize: size,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rejectedBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final reason = _booking?['latest_receipt_reason'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 44),
        Icon(Icons.close_rounded, size: 64, color: theme.colorScheme.error),
        const SizedBox(height: 16),
        Text(
          t.receiptRejected,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: theme.colorScheme.error,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t.receiptRejectedBody,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (reason != null && reason.trim().isNotEmpty) ...[
          const SizedBox(height: 18),
          _inlineMessage(context, '${t.ownerReason}: ${reason.trim()}'),
        ],
        const SizedBox(height: 20),
        _summaryCard(context, _venueName),
      ],
    );
  }

  Widget _expiredBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      children: [
        const SizedBox(height: 64),
        CircleAvatar(
          radius: 48,
          backgroundColor: theme.colorScheme.surfaceContainerLow,
          child: Icon(
            Icons.schedule_rounded,
            size: 40,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          t.timeRanOut,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          t.timeRanOutBody,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _errorBody(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final needsLogin = !widget.repository.signedIn;
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 36,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text(
              _message ?? t.loadFailed,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            if (needsLogin)
              FilledButton(
                onPressed: () => context.go('/auth'),
                child: Text(t.signIn),
              )
            else
              TextButton(
                onPressed: _busy ? null : _retryCurrentBooking,
                child: Text(t.tryAgain),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _retryCurrentBooking() async {
    if (_bookingId != null) {
      await _refreshBooking(initial: true);
    } else {
      await _startHold();
    }
  }

  Widget? _bottomBar(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (_stage == _BookingStage.loading || _stage == _BookingStage.error) {
      return null;
    }
    if (_stage == _BookingStage.upload) {
      final enabled =
          !_busy && _receiptBytes != null && _remaining > Duration.zero;
      return Container(
        padding: EdgeInsetsDirectional.fromSTEB(
          20,
          12,
          20,
          12 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: .5),
            ),
          ),
        ),
        child: SizedBox(
          height: 54,
          child: Semantics(
            button: true,
            enabled: enabled,
            label: _busy ? t.sending : t.sendReceipt,
            hint: _receiptBytes == null ? t.chooseFileFirst : null,
            child: ExcludeSemantics(
              child: Material(
                color: enabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.surfaceContainerHigh,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? () => unawaited(_sendReceipt()) : null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_busy && _uploadProgress > 0)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            widthFactor: _uploadProgress,
                            heightFactor: 1,
                            child: ColoredBox(
                              color: theme.colorScheme.primary.withValues(
                                alpha: .35,
                              ),
                            ),
                          ),
                        ),
                      Center(
                        child: Text(
                          _busy ? t.sending : t.sendReceipt,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: enabled
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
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
      );
    }
    String label;
    VoidCallback? action;
    bool enabled = !_busy;
    switch (_stage) {
      case _BookingStage.payment:
        label = t.paySent;
        enabled = enabled && _bank != null && _remaining > Duration.zero;
        action = enabled
            ? () => setState(() => _stage = _BookingStage.upload)
            : null;
      case _BookingStage.upload:
        label = t.sendReceipt;
        action = null;
      case _BookingStage.waiting:
      case _BookingStage.confirmed:
        label = t.viewBookings;
        action = _viewBookings;
      case _BookingStage.rejected:
        label = t.uploadNewReceipt;
        enabled = enabled && _remaining > Duration.zero;
        action = enabled
            ? () => setState(() {
                _receiptBytes = null;
                _receiptName = null;
                _receiptContentType = null;
                _receiptIsPdf = false;
                _uploadedPath = null;
                _stage = _BookingStage.upload;
              })
            : null;
      case _BookingStage.expired:
        label = t.chooseAnotherTime;
        action = _chooseAnotherTime;
      case _BookingStage.loading || _BookingStage.error:
        return null;
    }
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        20,
        12,
        20,
        12 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: .5),
          ),
        ),
      ),
      child: SizedBox(
        height: 54,
        child: FilledButton(
          onPressed: enabled ? action : null,
          style: FilledButton.styleFrom(
            backgroundColor: enabled
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerHigh,
            foregroundColor: enabled
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
            disabledBackgroundColor: theme.colorScheme.surfaceContainerHigh,
            disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
            shape: const StadiumBorder(),
          ),
          child: _busy && _stage == _BookingStage.upload
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  label,
                  semanticsLabel: enabled ? label : '$label, ${t.chooseTime}',
                ),
        ),
      ),
    );
  }

  Widget _inlineMessage(BuildContext context, String message) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  String get _venueName =>
      _booking?['venue_name'] as String? ?? widget.field?.name ?? '';

  String _slotSummary(BuildContext context) {
    final startValue = _booking?['slot_start'] as String?;
    final start = startValue == null
        ? widget.slot?.start
        : DateTime.tryParse(startValue)?.toUtc();
    if (start == null) return '';
    final local =
        widget.field?.local(start) ?? start.add(const Duration(hours: 3));
    final date = _latinDigits(
      DateFormat(
        'EEE d MMM',
        Localizations.localeOf(context).toLanguageTag(),
      ).format(local),
    );
    final end = _booking?['slot_end'] as String?;
    final endTime = end == null
        ? _formatClock(context, start.add(const Duration(hours: 1)))
        : _formatClock(context, DateTime.parse(end).toUtc());
    return AppLocalizations.of(
      context,
    )!.timeRangeTo(date, _formatClock(context, start), endTime);
  }

  String _formatDate(BuildContext context, DateTime utc) {
    final local = widget.field?.local(utc) ?? utc.add(const Duration(hours: 3));
    return _latinDigits(
      DateFormat(
        'EEE, d MMM yyyy',
        Localizations.localeOf(context).toLanguageTag(),
      ).format(local),
    );
  }

  String _formatClock(BuildContext context, DateTime utc) {
    final local = widget.field?.local(utc) ?? utc.add(const Duration(hours: 3));
    return _latinDigits(
      DateFormat(
        'HH:mm',
        Localizations.localeOf(context).toLanguageTag(),
      ).format(local),
    );
  }

  String _receiptSemantic(
    BuildContext context,
    String code,
    int paid,
    int remaining,
    String currency,
    String date,
    String from,
    String to,
  ) {
    final moneyPaid = cardFieldMoney(context, paid, currency);
    final moneyRemaining = remaining > 0
        ? ', ${AppLocalizations.of(context)!.leftToPay} ${cardFieldMoney(context, remaining, currency)}'
        : '';
    return 'Receipt. $_venueName, $date, $from to $to. ${AppLocalizations.of(context)!.paid} $moneyPaid$moneyRemaining. ${AppLocalizations.of(context)!.bookingNo} $code. ${AppLocalizations.of(context)!.ownerConfirmed}.';
  }
}

DateTime? _deadlineFrom(Map<String, dynamic>? booking) {
  if (booking == null) return null;
  final key = booking['status'] == 'rejected'
      ? 'retry_deadline'
      : 'hold_expires_at';
  final raw = booking[key] as String?;
  return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
}

String _friendlyBookingError(BuildContext context, Object error) {
  final t = AppLocalizations.of(context)!;
  final message = error is PostgrestException
      ? error.message
      : error.toString();
  if (message.contains('booking_hold_restriction_active')) {
    return t.bookingHoldRestriction;
  }
  if (message.contains('venue_payment_details_unavailable') ||
      message.contains('booking_payment_details')) {
    return t.ownerBankMissing;
  }
  if (message.contains('venue_subscription_not_eligible') ||
      message.contains('venue_unavailable') ||
      message.contains('venue_market_unavailable')) {
    return t.bookingEligibilityMissing;
  }
  if (message.contains('slot_unavailable') || message.contains('23P01')) {
    return t.timeRanOutBody;
  }
  if (message.contains('booking_deadline_elapsed') ||
      message.contains('retry_deadline_elapsed')) {
    return t.timeRanOutBody;
  }
  return t.loadFailed;
}

String _newUuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _latinDigits(String value) => value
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

class _ReceiptDotGridPainter extends CustomPainter {
  _ReceiptDotGridPainter({
    required this.picture,
    required this.pointer,
    required this.spotlightAnimation,
    required this.accent,
    required this.motionReduced,
  }) : super(repaint: Listenable.merge([pointer, spotlightAnimation]));

  final ui.Picture picture;
  final ValueListenable<Offset?> pointer;
  final Animation<double> spotlightAnimation;
  final Color accent;
  final bool motionReduced;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(picture);
    final center = pointer.value;
    if (motionReduced || center == null || spotlightAnimation.value <= 0) {
      return;
    }
    const radius = 110.0;
    final firstColumn = max(0, ((center.dx - radius - 9) / 18).floor());
    final lastColumn = min(
      ((size.width - 9) / 18).floor(),
      ((center.dx + radius - 9) / 18).ceil(),
    );
    final firstRow = max(0, ((center.dy - radius - 9) / 18).floor());
    final lastRow = min(
      ((size.height - 9) / 18).floor(),
      ((center.dy + radius - 9) / 18).ceil(),
    );
    final paint = Paint();
    for (var row = firstRow; row <= lastRow; row++) {
      final y = 9 + row * 18.0;
      for (var column = firstColumn; column <= lastColumn; column++) {
        final point = Offset(9 + column * 18.0, y);
        final distance = (point - center).distance;
        if (distance > radius) continue;
        final fade = (1 - distance / radius) * spotlightAnimation.value;
        paint.color = accent.withValues(alpha: fade);
        canvas.drawCircle(point, .8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ReceiptDotGridPainter oldDelegate) =>
      oldDelegate.picture != picture ||
      oldDelegate.pointer != pointer ||
      oldDelegate.spotlightAnimation != spotlightAnimation ||
      oldDelegate.accent != accent ||
      oldDelegate.motionReduced != motionReduced;
}

class _ReceiptDash extends StatelessWidget {
  const _ReceiptDash({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 2, child: CustomPaint(painter: _DashPainter(color)));
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, 1),
        Offset((x + 4).clamp(0, size.width), 1),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ReceiptTearClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const tooth = 10.0;
    const depth = 8.0;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - depth);
    var x = size.width;
    var down = true;
    while (x > 0) {
      x = max(0, x - tooth);
      path.lineTo(x, size.height - (down ? 0 : depth));
      down = !down;
    }
    return path
      ..lineTo(0, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _ReceiptTearClipper oldClipper) => false;
}

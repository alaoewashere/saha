import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import '../theme/palette.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.phone,
    required this.shouldCreateUser,
    required this.authConfigured,
    required this.onBack,
    required this.onVerified,
  });

  final String phone;
  final bool shouldCreateUser;
  final bool authConfigured;
  final VoidCallback onBack;
  final VoidCallback onVerified;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _controllers = List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());
  Timer? _resendTimer;
  int _resendSeconds = 60;
  bool _busy = false;
  bool _verified = false;
  String? _notice;
  bool _distributePaste = false;

  String get _code => _controllers.map((controller) => controller.text).join();

  @override
  void initState() {
    super.initState();
    _startCooldown();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes.first.requestFocus();
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _startCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  void _onDigitChanged(int index, String value) {
    if (_distributePaste) return;
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      _distributePaste = true;
      for (
        var offset = 0;
        offset < digits.length && index + offset < 6;
        offset++
      ) {
        _controllers[index + offset].value = TextEditingValue(
          text: digits[offset],
          selection: const TextSelection.collapsed(offset: 1),
        );
      }
      _distributePaste = false;
      final next = (index + digits.length).clamp(0, 5);
      _focusNodes[next].requestFocus();
      _maybeVerify();
      return;
    }
    if (digits.isEmpty) {
      if (index > 0) _focusNodes[index - 1].requestFocus();
      return;
    }
    _controllers[index].value = TextEditingValue(
      text: digits,
      selection: const TextSelection.collapsed(offset: 1),
    );
    if (index < 5) {
      _focusNodes[index + 1].requestFocus();
    } else {
      _focusNodes[index].unfocus();
    }
    _maybeVerify();
  }

  void _maybeVerify() {
    if (_code.length == 6 && !_busy) _verifyCode();
  }

  Future<void> _resendCode() async {
    if (_busy || _resendSeconds > 0) return;
    final t = AppLocalizations.of(context)!;
    if (!widget.authConfigured) {
      setState(() => _notice = t.authTemporarilyUnavailable);
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: widget.phone,
        shouldCreateUser: widget.shouldCreateUser,
      );
      HapticFeedback.selectionClick();
      _startCooldown();
      for (final controller in _controllers) {
        controller.clear();
      }
      _focusNodes.first.requestFocus();
    } on AuthException {
      if (mounted) {
        setState(() => _notice = t.otpRequestFailed);
        HapticFeedback.mediumImpact();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _notice = t.otpRequestFailed);
        HapticFeedback.mediumImpact();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    final t = AppLocalizations.of(context)!;
    if (_busy || _code.length != 6) return;
    if (!widget.authConfigured) {
      setState(() => _notice = t.authTemporarilyUnavailable);
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        phone: widget.phone,
        token: _code,
        type: OtpType.sms,
      );
      if (response.user == null) {
        throw const AuthException('verification_failed');
      }
      if (!mounted) return;
      setState(() => _verified = true);
      HapticFeedback.mediumImpact();
      final reduceMotion = MediaQuery.of(context).disableAnimations;
      await Future<void>.delayed(
        reduceMotion
            ? const Duration(milliseconds: 180)
            : const Duration(milliseconds: 900),
      );
      if (mounted) widget.onVerified();
    } on AuthException {
      if (mounted) {
        setState(() => _notice = t.otpVerificationFailed);
        HapticFeedback.heavyImpact();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _notice = t.otpVerificationFailed);
        HapticFeedback.heavyImpact();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final reducedMotion = MediaQuery.of(context).disableAnimations;
    if (_verified) {
      final duration = reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 620);
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  builder: (context, progress, _) => CustomPaint(
                    size: const Size.square(116),
                    painter: _SuccessCheckPainter(
                      progress: progress,
                      fill: theme.colorScheme.primary,
                      check: theme.colorScheme.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  t.otpSuccessTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: t.back,
          onPressed: _busy ? null : widget.onBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(
              SahaMetrics.spacing5,
              SahaMetrics.spacing4,
              SahaMetrics.spacing5,
              SahaMetrics.spacing8,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 22),
                  Text(
                    t.otpTitle,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t.otpSentTo(widget.phone),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 36),
                  LayoutBuilder(
                    builder: (context, box) {
                      final gap = 8.0;
                      final width = ((box.maxWidth - gap * 5) / 6).clamp(
                        40.0,
                        58.0,
                      );
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(6, (index) {
                          return SizedBox(
                            width: width,
                            height: 60,
                            child: Semantics(
                              label: t.otpDigitLabel(index + 1),
                              child: TextField(
                                controller: _controllers[index],
                                focusNode: _focusNodes[index],
                                enabled: !_busy,
                                textAlign: TextAlign.center,
                                textDirection: TextDirection.ltr,
                                keyboardType: TextInputType.number,
                                autofillHints: index == 0
                                    ? const [AutofillHints.oneTimeCode]
                                    : null,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (value) =>
                                    _onDigitChanged(index, value),
                                decoration: InputDecoration(
                                  counterText: '',
                                  contentPadding: EdgeInsets.zero,
                                  filled: true,
                                  fillColor:
                                      theme.colorScheme.surfaceContainerHigh,
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    borderSide: BorderSide(
                                      color: theme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    borderSide: BorderSide(
                                      color: theme.colorScheme.primary,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                  if (_notice case final notice?) ...[
                    const SizedBox(height: 14),
                    Text(
                      notice,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      semanticsLabel: notice,
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 56,
                    child: FilledButton(
                      onPressed: _busy || _code.length != 6
                          ? null
                          : _verifyCode,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(t.verifyOtp),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: _busy || _resendSeconds > 0 ? null : _resendCode,
                    child: Text(
                      _resendSeconds > 0
                          ? t.resendOtpIn(_resendSeconds)
                          : t.resendOtp,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuccessCheckPainter extends CustomPainter {
  const _SuccessCheckPainter({
    required this.progress,
    required this.fill,
    required this.check,
  });

  final double progress;
  final Color fill;
  final Color check;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      center,
      size.width * .48 * Curves.easeOutBack.transform(progress),
      Paint()..color = fill,
    );
    final path = Path()
      ..moveTo(size.width * .29, size.height * .52)
      ..lineTo(size.width * .44, size.height * .66)
      ..lineTo(size.width * .73, size.height * .36);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final drawn = metrics.first.extractPath(0, metrics.first.length * progress);
    canvas.drawPath(
      drawn,
      Paint()
        ..color = check
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SuccessCheckPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.fill != fill ||
      oldDelegate.check != check;
}

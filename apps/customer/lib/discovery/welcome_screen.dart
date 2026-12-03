import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../brand/saha_brand_lockup.dart';
import 'glass_welcome.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../l10n/app_localizations.dart';
import '../theme/palette.dart';
import 'repository.dart';

enum _AuthStep { actions, phone, email }

const _customerPhoneOtpEnabled = false;

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.language,
    required this.themeMode,
    required this.authConfigured,
    required this.onLanguageChanged,
    required this.onThemeChanged,
    required this.onBrowseGuest,
    required this.onSignedIn,
    required this.onOtpRequested,
    this.initialCountryCode = '+964',
  });

  final String language;
  final ThemeMode themeMode;
  final bool authConfigured;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onBrowseGuest;
  final VoidCallback onSignedIn;
  final void Function(String phone, bool shouldCreateUser) onOtpRequested;
  final String initialCountryCode;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  String? _signedInAs;
  String? _authNotice;
  bool _authBusy = false;
  bool _showingSuccess = false;
  bool _passwordVisible = false;
  _AuthStep _step = _AuthStep.actions;
  late String _countryCode = widget.initialCountryCode;
  late ThemeMode _activeThemeMode = widget.themeMode;

  @override
  void initState() {
    super.initState();
    _phone.addListener(_phoneChanged);
    if (widget.authConfigured) {
      _signedInAs = Supabase.instance.client.auth.currentUser?.email;
    }
  }

  @override
  void didUpdateWidget(covariant WelcomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeMode != widget.themeMode) {
      _activeThemeMode = widget.themeMode;
    }
  }

  @override
  void dispose() {
    _phone.removeListener(_phoneChanged);
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _phoneChanged() {
    if (!mounted) return;
    setState(() {
      if (_authNotice != null) _authNotice = null;
    });
  }

  Future<void> _clearPendingSocialSignIn() async {
    final preferences = SharedPreferencesAsync();
    await preferences.remove('pending_social_provider');
    await preferences.remove('pending_social_display_name');
  }

  Future<void> _signInWithOAuth(OAuthProvider provider) async {
    final t = AppLocalizations.of(context)!;
    if (!widget.authConfigured) {
      setState(() => _authNotice = t.authTemporarilyUnavailable);
      return;
    }
    setState(() {
      _authBusy = true;
      _authNotice = null;
    });
    try {
      final preferences = SharedPreferencesAsync();
      await preferences.setString('pending_social_provider', provider.name);
      await preferences.remove('pending_social_display_name');
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        provider,
        redirectTo: 'saha://login-callback/',
      );
      if (!launched) {
        await preferences.remove('pending_social_provider');
        if (mounted) {
          setState(() {
            _authBusy = false;
            _authNotice = t.socialSignInFailed;
          });
        }
      } else if (mounted) {
        setState(() => _authBusy = false);
      }
    } catch (_) {
      await _clearPendingSocialSignIn();
      if (mounted) {
        setState(() {
          _authBusy = false;
          _authNotice = t.socialSignInFailed;
        });
      }
    }
  }

  Future<void> _signInWithEmail() async {
    final t = AppLocalizations.of(context)!;
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@') || _password.text.isEmpty) {
      setState(() => _authNotice = t.emailCredentialsRequired);
      HapticFeedback.mediumImpact();
      return;
    }
    if (!widget.authConfigured) {
      setState(() => _authNotice = t.authTemporarilyUnavailable);
      return;
    }
    setState(() {
      _authBusy = true;
      _authNotice = null;
    });
    try {
      await _clearPendingSocialSignIn();
      final auth = Supabase.instance.client.auth;
      final response = await auth.signInWithPassword(
        email: email,
        password: _password.text,
      );
      if (!mounted) return;
      final hasSession = response.session != null;
      setState(() {
        _signedInAs = hasSession ? response.user?.email ?? email : null;
        _authNotice = response.user == null || !hasSession
            ? t.emailSignInFailed
            : null;
        _showingSuccess = response.user != null && hasSession;
      });
      if (response.user != null && hasSession) {
        HapticFeedback.selectionClick();
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (mounted) widget.onSignedIn();
      }
    } on AuthException {
      if (mounted) setState(() => _authNotice = t.emailSignInFailed);
    } catch (_) {
      if (mounted) setState(() => _authNotice = t.emailSignInFailed);
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  String? get _normalizedPhone {
    var digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    final prefixDigits = _countryCode.replaceAll('+', '');
    if (digits.startsWith(prefixDigits)) {
      digits = digits.substring(prefixDigits.length);
    }
    if (digits.startsWith('0')) digits = digits.substring(1);
    if (digits.length < 7 || digits.length > 12) return null;
    return '$_countryCode$digits';
  }

  Future<void> _requestPhoneCode() async {
    if (!_customerPhoneOtpEnabled) return;
    final t = AppLocalizations.of(context)!;
    final phone = _normalizedPhone;
    if (phone == null) {
      setState(() => _authNotice = t.phoneInvalid);
      HapticFeedback.mediumImpact();
      return;
    }
    if (!widget.authConfigured) {
      setState(() => _authNotice = t.authTemporarilyUnavailable);
      return;
    }
    setState(() {
      _authBusy = true;
      _authNotice = null;
    });
    try {
      await _clearPendingSocialSignIn();
      await Supabase.instance.client.auth.signInWithOtp(
        phone: phone,
        shouldCreateUser: true,
      );
      if (!mounted) return;
      HapticFeedback.selectionClick();
      widget.onOtpRequested(phone, true);
    } on AuthException {
      if (mounted) {
        setState(() => _authNotice = t.otpRequestFailed);
        HapticFeedback.mediumImpact();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _authNotice = t.otpRequestFailed);
        HapticFeedback.mediumImpact();
      }
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _signOut() async {
    if (widget.authConfigured) {
      await Supabase.instance.client.auth.signOut();
    }
    if (!mounted) return;
    setState(() {
      _signedInAs = null;
      _authNotice = null;
    });
  }

  void _setStep(_AuthStep step) {
    HapticFeedback.selectionClick();
    setState(() {
      _step = step;
      _authNotice = null;
    });
  }

  void _showUnavailableNotice() {
    final t = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t.profileFeatureComingSoon)));
  }

  Future<void> _showLanguagePicker() async {
    final locale = Localizations.localeOf(context).languageCode;
    final language = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 28),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          children: [
            for (final entry in const {
              'en': 'EN',
              'tr': 'TR',
              'ar': 'ع',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: locale == entry.key,
                onSelected: (_) => Navigator.of(context).pop(entry.key),
              ),
          ],
        ),
      ),
    );
    if (language != null) {
      HapticFeedback.selectionClick();
      widget.onLanguageChanged(language);
    }
  }

  Future<void> _showCountryPicker() async {
    final t = AppLocalizations.of(context)!;
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.countryCode,
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            for (final option in [('+964', t.iraq), ('+90', t.turkiye)])
              SizedBox(
                height: 52,
                child: ListTile(
                  title: Text('${option.$1} · ${option.$2}'),
                  trailing: _countryCode == option.$1
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(option.$1),
                ),
              ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() {
        _countryCode = selected;
        _authNotice = null;
      });
    }
  }

  Widget _termsLine(AppLocalizations t, ThemeData theme) {
    final terms = t.terms_label;
    final privacy = t.privacy_label;
    final line = t.terms_line(terms, privacy);
    final matches = <({int start, String value})>[];
    final termsIndex = line.indexOf(terms);
    final privacyIndex = line.indexOf(privacy);
    if (termsIndex >= 0) matches.add((start: termsIndex, value: terms));
    if (privacyIndex >= 0) matches.add((start: privacyIndex, value: privacy));
    matches.sort((a, b) => a.start.compareTo(b.start));
    if (matches.length != 2) {
      return Text(
        line,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontSize: 12,
        ),
      );
    }
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in matches) {
      if (match.start < cursor) continue;
      spans.add(TextSpan(text: line.substring(cursor, match.start)));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Semantics(
            link: true,
            label: match.value,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _showUnavailableNotice,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(
                  match.value,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontSize: 12,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      cursor = match.start + match.value.length;
    }
    spans.add(TextSpan(text: line.substring(cursor)));
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontSize: 12,
        height: 1.4,
      ),
    );
  }

  Widget _errorText(ThemeData theme, String? message) {
    if (message == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 4, top: 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _filledInputDecoration(
    ThemeData theme, {
    required String hint,
    Widget? suffixIcon,
  }) {
    final scheme = theme.colorScheme;
    final shape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: 18,
        vertical: 17,
      ),
      border: shape,
      enabledBorder: shape,
      disabledBorder: shape,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    );
  }

  ButtonStyle _filledPillStyle(
    ThemeData theme, {
    required Color background,
    required Color foreground,
    bool primary = false,
  }) {
    final scheme = theme.colorScheme;
    return ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(56)),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return background.withValues(alpha: .45);
        }
        if (states.contains(WidgetState.pressed)) {
          return primary
              ? scheme.primary.withValues(alpha: .88)
              : scheme.surfaceContainerHighest;
        }
        if (states.contains(WidgetState.focused)) {
          return primary
              ? scheme.primary.withValues(alpha: .9)
              : scheme.surfaceContainerHighest;
        }
        return background;
      }),
      foregroundColor: WidgetStatePropertyAll(foreground),
      overlayColor: WidgetStatePropertyAll(
        (primary ? scheme.onPrimary : scheme.onSurface).withValues(alpha: .08),
      ),
      side: const WidgetStatePropertyAll(BorderSide.none),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
  }

  Widget _primaryButton(
    ThemeData theme, {
    required String label,
    required VoidCallback? onPressed,
    bool loading = false,
    Widget? leading,
  }) {
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: _filledPillStyle(
          theme,
          background: scheme.primary,
          foreground: scheme.onPrimary,
          primary: true,
        ),
        child: loading
            ? SizedBox.square(
                dimension: 21,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.onPrimary,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 10)],
                  Flexible(child: Text(label, textAlign: TextAlign.center)),
                  if (leading == null) ...[
                    const SizedBox(width: 10),
                    const Icon(Icons.arrow_forward_rounded),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _providerButton(
    ThemeData theme, {
    required String label,
    required Widget icon,
    required VoidCallback onPressed,
    bool apple = false,
  }) {
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: _authBusy ? null : onPressed,
        icon: icon,
        label: Text(label, textAlign: TextAlign.center),
        style: _filledPillStyle(
          theme,
          background: apple ? Colors.black : Colors.white,
          foreground: apple ? Colors.white : Colors.black,
        ),
      ),
    );
  }

  Widget _linkButton(
    ThemeData theme, {
    required String label,
    required VoidCallback onPressed,
    required Color color,
  }) => SizedBox(
    height: 44,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size.fromHeight(44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        shape: const StadiumBorder(),
        overlayColor: color.withValues(alpha: .08),
        textStyle: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label, textAlign: TextAlign.center),
    ),
  );

  Widget _buildActions(AppLocalizations t, ThemeData theme) {
    final scheme = theme.colorScheme;
    final showApple = defaultTargetPlatform == TargetPlatform.iOS;
    return Column(
      key: const ValueKey(_AuthStep.actions),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_customerPhoneOtpEnabled)
          _primaryButton(
            theme,
            label: t.continue_phone,
            onPressed: _authBusy ? null : () => _setStep(_AuthStep.phone),
            leading: const Icon(Icons.phone_iphone_rounded, size: 20),
          ),
        _providerButton(
          theme,
          label: t.continue_google,
          icon: SvgPicture.asset(
            'assets/brand/google-mark.svg',
            width: 21,
            height: 21,
          ),
          onPressed: () => _signInWithOAuth(OAuthProvider.google),
        ),
        if (showApple) ...[
          const SizedBox(height: 10),
          _providerButton(
            theme,
            label: t.continue_apple,
            icon: const Icon(Icons.apple_rounded, size: 23),
            apple: true,
            onPressed: () => _signInWithOAuth(OAuthProvider.apple),
          ),
        ],
        const SizedBox(height: 2),
        _linkButton(
          theme,
          label: t.browse_guest,
          onPressed: widget.onBrowseGuest,
          color: scheme.onSurfaceVariant,
        ),
        if (_authNotice != null) _errorText(theme, _authNotice),
        const SizedBox(height: 2),
        _termsLine(t, theme),
      ],
    );
  }

  Widget _backButton(AppLocalizations t, ThemeData theme) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: _authBusy ? null : () => _setStep(_AuthStep.actions),
      icon: const Icon(Icons.arrow_back_rounded),
      label: Text(t.back),
      style: TextButton.styleFrom(
        foregroundColor: theme.colorScheme.onSurfaceVariant,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsetsDirectional.only(start: 4, end: 10),
        shape: const StadiumBorder(),
      ),
    ),
  );

  Widget _buildPhoneStep(AppLocalizations t, ThemeData theme) {
    final scheme = theme.colorScheme;
    final validPhone = _normalizedPhone != null;
    return Column(
      key: const ValueKey(_AuthStep.phone),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backButton(t, theme),
        const SizedBox(height: 4),
        Text(
          t.your_number,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: t.countryCode,
              child: Semantics(
                button: true,
                label:
                    '${_countryCode == '+90' ? t.turkiye : t.iraq} $_countryCode',
                child: SizedBox(
                  height: 56,
                  child: FilledButton.tonal(
                    onPressed: _authBusy ? null : _showCountryPicker,
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHigh,
                      foregroundColor: scheme.onSurface,
                      minimumSize: const Size(88, 56),
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      side: BorderSide.none,
                    ),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _countryCode,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.expand_more_rounded, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 56,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _phone,
                    enabled: !_authBusy,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.left,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    onSubmitted: (_) =>
                        validPhone && !_authBusy ? _requestPhoneCode() : null,
                    decoration: _filledInputDecoration(
                      theme,
                      hint: t.phoneNumber,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        _errorText(theme, _authNotice),
        const SizedBox(height: 10),
        _primaryButton(
          theme,
          label: t.continueLabel,
          loading: _authBusy,
          onPressed: validPhone && !_authBusy ? _requestPhoneCode : null,
        ),
        const SizedBox(height: 10),
        _termsLine(t, theme),
      ],
    );
  }

  Widget _buildEmailStep(AppLocalizations t, ThemeData theme) {
    final scheme = theme.colorScheme;
    return Column(
      key: const ValueKey(_AuthStep.email),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backButton(t, theme),
        const SizedBox(height: 4),
        Text(
          t.your_email,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 56,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _email,
              enabled: !_authBusy,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email,
              ],
              decoration: _filledInputDecoration(theme, hint: t.emailAddress),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 56,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _password,
              enabled: !_authBusy,
              obscureText: !_passwordVisible,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _authBusy ? null : _signInWithEmail(),
              decoration: _filledInputDecoration(
                theme,
                hint: t.password,
                suffixIcon: IconButton(
                  tooltip: _passwordVisible ? t.hide_password : t.show_password,
                  onPressed: () =>
                      setState(() => _passwordVisible = !_passwordVisible),
                  icon: Icon(
                    _passwordVisible
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                  ),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: _showUnavailableNotice,
            style: TextButton.styleFrom(
              foregroundColor: scheme.primary,
              minimumSize: const Size(44, 44),
              shape: const StadiumBorder(),
            ),
            child: Text(t.forgot_password),
          ),
        ),
        _errorText(theme, _authNotice),
        const SizedBox(height: 8),
        _primaryButton(
          theme,
          label: t.continueLabel,
          loading: _authBusy,
          onPressed: _authBusy ? null : _signInWithEmail,
        ),
        const SizedBox(height: 10),
        _termsLine(t, theme),
      ],
    );
  }

  Widget _buildSignedIn(AppLocalizations t, ThemeData theme) {
    final scheme = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.emailSignedInAs(_signedInAs ?? ''),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        _primaryButton(theme, label: t.home, onPressed: widget.onSignedIn),
        const SizedBox(height: 8),
        _linkButton(
          theme,
          label: t.signOut,
          onPressed: _signOut,
          color: scheme.onSurfaceVariant,
        ),
      ],
    );
  }

  Widget _buildHero(ThemeData theme, AppLocalizations t) {
    final colors = theme.brightness == Brightness.dark
        ? SahaColors.dark
        : SahaColors.light;
    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: _HeroDecoration(
                colors: [
                  colors['dashboard-blue']!,
                  colors['dashboard-lilac']!,
                  colors['dashboard-mint']!,
                ],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.login_headline,
                      textAlign: TextAlign.start,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: constraints.maxWidth < 340 ? 34 : 36,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t.login_subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 15,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations t, ThemeData theme) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(
      SahaMetrics.spacing5,
      SahaMetrics.spacing3,
      SahaMetrics.spacing5,
      0,
    ),
    child: Row(
      children: [
        const SahaBrandLockup(width: 94),
        const Spacer(),
        _RoundHeaderAction(
          tooltip: t.language,
          onPressed: _showLanguagePicker,
          icon: Icons.language_rounded,
          color: theme.colorScheme.onSurface,
          background: theme.colorScheme.surfaceContainerHigh,
        ),
        const SizedBox(width: 10),
        _RoundHeaderAction(
          tooltip: t.theme,
          onPressed: () {
            final next = switch (_activeThemeMode) {
              ThemeMode.system => ThemeMode.light,
              ThemeMode.light => ThemeMode.dark,
              ThemeMode.dark => ThemeMode.system,
            };
            setState(() => _activeThemeMode = next);
            widget.onThemeChanged(next);
          },
          icon: theme.brightness == Brightness.dark
              ? Icons.dark_mode_rounded
              : Icons.light_mode_rounded,
          color: theme.colorScheme.onSurface,
          background: theme.colorScheme.surfaceContainerHigh,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    if (_showingSuccess && _signedInAs != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 52,
                  backgroundColor: theme.colorScheme.primary,
                  child: Icon(
                    Icons.check_rounded,
                    size: 48,
                    color: theme.colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  t.authSuccessTitle,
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

    if (_step == _AuthStep.actions) {
      return GlassWelcome(
        header: _buildHeader(t, theme),
        skipIntro: _signedInAs != null,
        actions: _signedInAs != null
            ? _buildSignedIn(t, theme)
            : _buildActions(t, theme),
      );
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, viewport) {
            final minHeroHeight = keyboardOpen ? 48.0 : 0.0;
            final maxSheetHeight = keyboardOpen
                ? math.max(0.0, viewport.maxHeight - 64 - minHeroHeight)
                : viewport.maxHeight;
            final bottomPadding = keyboardOpen
                ? 12.0
                : math.max(22.0, MediaQuery.viewPaddingOf(context).bottom);

            Widget content;
            if (_signedInAs != null) {
              content = _buildSignedIn(t, theme);
            } else {
              final key = _step;
              final stepContent = switch (_step) {
                _AuthStep.actions => _buildActions(t, theme),
                _AuthStep.phone => _buildPhoneStep(t, theme),
                _AuthStep.email => _buildEmailStep(t, theme),
              };
              content = AnimatedSize(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: AlignmentDirectional.topCenter,
                child: AnimatedSwitcher(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  reverseDuration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, .025),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(key: ValueKey(key), child: stepContent),
                ),
              );
              if (keyboardOpen) {
                content = SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: content,
                );
              }
            }

            return Column(
              children: [
                _buildHeader(t, theme),
                Expanded(child: _buildHero(theme, t)),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxSheetHeight),
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsetsDirectional.fromSTEB(
                      22,
                      22,
                      22,
                      bottomPadding,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(36),
                      ),
                    ),
                    child: content,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HeroDecoration extends StatefulWidget {
  const _HeroDecoration({required this.colors});

  final List<Color> colors;

  @override
  State<_HeroDecoration> createState() => _HeroDecorationState();
}

class _HeroDecorationState extends State<_HeroDecoration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _HeroDecoration oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  void _syncMotion() {
    if (MediaQuery.of(context).disableAnimations) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  Widget _tile({
    required Color color,
    required double width,
    required double height,
    required double rotation,
    required double phase,
  }) => AnimatedBuilder(
    animation: _motion,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        0,
        MediaQuery.of(context).disableAnimations
            ? 0
            : math.sin((_motion.value + phase) * math.pi) * 7,
      ),
      child: Transform.rotate(angle: rotation, child: child),
    ),
    child: ExcludeSemantics(
      child: IgnorePointer(
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .35),
            borderRadius: BorderRadius.circular(32),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      PositionedDirectional(
        top: 8,
        end: -24,
        child: _tile(
          color: widget.colors[0],
          width: 120,
          height: 120,
          rotation: .24,
          phase: .08,
        ),
      ),
      PositionedDirectional(
        top: 54,
        start: -34,
        child: _tile(
          color: widget.colors[1],
          width: 100,
          height: 100,
          rotation: -.2,
          phase: .42,
        ),
      ),
      PositionedDirectional(
        top: 18,
        start: 34,
        child: _tile(
          color: widget.colors[2],
          width: 82,
          height: 82,
          rotation: .14,
          phase: .72,
        ),
      ),
    ],
  );
}

class _RoundHeaderAction extends StatelessWidget {
  const _RoundHeaderAction({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 52,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: background,
        foregroundColor: color,
        minimumSize: const Size(52, 52),
        maximumSize: const Size(52, 52),
      ),
      icon: Icon(icon, size: 23),
    ),
  );
}

class CustomerNameScreen extends StatefulWidget {
  const CustomerNameScreen({
    super.key,
    required this.repository,
    required this.onSaved,
  });

  final SupabaseDiscoveryRepository repository;
  final VoidCallback onSaved;

  @override
  State<CustomerNameScreen> createState() => _CustomerNameScreenState();
}

class _CustomerNameScreenState extends State<CustomerNameScreen> {
  final _name = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context)!;
    final name = _name.text.trim();
    if (name.length < 2 || name.length > 80) {
      setState(() => _error = t.profileNameInvalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.saveCustomerDisplayName(name);
      if (mounted) widget.onSaved();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t.profileNameSaveError;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.first_name_prompt,
                    textAlign: TextAlign.start,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 56,
                    child: TextField(
                      controller: _name,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      maxLength: 80,
                      onSubmitted: (_) => _saving ? null : _save(),
                      decoration: InputDecoration(
                        hintText: t.first_name,
                        counterText: '',
                        filled: true,
                        fillColor: scheme.surfaceContainerHigh,
                        contentPadding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 18,
                          vertical: 17,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(
                            color: scheme.primary,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 4,
                        top: 8,
                      ),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 56,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        shape: const StadiumBorder(),
                        side: BorderSide.none,
                      ),
                      child: _saving
                          ? SizedBox.square(
                              dimension: 21,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: scheme.onPrimary,
                              ),
                            )
                          : Text(t.continueLabel),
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'theme/saha_theme.dart';
import 'theme/palette.dart';
import 'discovery/customer_shell.dart';
import 'discovery/field_screen.dart';
import 'discovery/market_language_screen.dart';
import 'discovery/market_preferences.dart';
import 'discovery/repository.dart';
import 'discovery/preview_repository.dart';
import 'discovery/launch_splash_screen.dart';
import 'discovery/welcome_screen.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:saha_customer/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final discoveryRepositoryProvider = Provider<DiscoveryRepository?>(
  (ref) => null,
);

CustomTransitionPage<void> _softPage(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        if (MediaQuery.of(context).disableAnimations) {
          return FadeTransition(opacity: fade, child: child);
        }
        return FadeTransition(
          opacity: fade,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(.04, 0),
              end: Offset.zero,
            ).animate(fade),
            child: child,
          ),
        );
      },
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  const previewSample = bool.fromEnvironment('SAHA_PREVIEW_SAMPLE');
  const allowDevelopmentProject = bool.fromEnvironment(
    'SAHA_ALLOW_DEV_SUPABASE',
  );
  const approvedSupabaseUrl = 'https://bifarfiannbergjsgkzz.supabase.co';
  const developmentSupabaseUrl = 'https://aqoqjretewnlmigaeqnf.supabase.co';
  if (previewSample && supabaseUrl.isNotEmpty) {
    throw StateError('SAHA_PREVIEW_SAMPLE must not be used with Supabase.');
  }
  final isAllowedProject =
      supabaseUrl == approvedSupabaseUrl ||
      (allowDevelopmentProject && supabaseUrl == developmentSupabaseUrl);
  if (supabaseUrl.isNotEmpty && !isAllowedProject) {
    throw StateError('This build must use the approved SAHA Supabase project.');
  }
  if (publishableKey.isNotEmpty &&
      !publishableKey.startsWith('sb_publishable_')) {
    throw StateError(
      'Only modern publishable credentials are allowed in the customer app.',
    );
  }
  if (supabaseUrl.isNotEmpty && publishableKey.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: publishableKey);
  }
  final repository = previewSample
      ? PreviewDiscoveryRepository()
      : supabaseUrl.isNotEmpty && publishableKey.isNotEmpty
      ? SupabaseDiscoveryRepository(Supabase.instance.client)
      : null;
  runApp(
    ProviderScope(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
      child: SahaApp(
        supabaseConfigured: supabaseUrl.isNotEmpty && publishableKey.isNotEmpty,
      ),
    ),
  );
}

class SahaApp extends ConsumerStatefulWidget {
  const SahaApp({super.key, required this.supabaseConfigured});

  final bool supabaseConfigured;

  @override
  ConsumerState<SahaApp> createState() => _SahaAppState();
}

class _SahaAppState extends ConsumerState<SahaApp> with WidgetsBindingObserver {
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  Locale? _locale;
  ThemeMode _themeMode = ThemeMode.system;
  GoRouter? _router;
  StreamSubscription<AuthState>? _authSubscription;
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  bool _preferencesReady = false;
  bool _handlingSocialCallback = false;
  String _market = 'IQ';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.supabaseConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange
          .listen((state) {
            if (state.event == AuthChangeEvent.signedIn &&
                state.session?.user != null) {
              unawaited(_loadPreferences());
              unawaited(_completePendingSocialSignIn(state.session!.user));
            }
          });
    }
    _loadPreferences();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _router?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.supabaseConfigured) {
      unawaited(_routeExistingSessionAfterResume());
    }
  }

  Future<void> _routeExistingSessionAfterResume() async {
    final auth = Supabase.instance.client.auth;
    final userId = auth.currentUser?.id;
    final router = _router;
    if (auth.currentSession == null || userId == null || router == null) return;

    final currentPath = router.routeInformationProvider.value.uri.path;
    if (currentPath != '/auth' && currentPath != '/splash') return;

    router.go(await _authDestination(userId));
  }

  OAuthProvider? _socialProviderForName(String? name) => switch (name) {
    'google' => OAuthProvider.google,
    'apple' => OAuthProvider.apple,
    _ => null,
  };

  Future<void> _clearPendingSocialSignIn() async {
    await _preferences.remove('pending_social_provider');
    await _preferences.remove('pending_social_display_name');
  }

  Future<void> _completePendingSocialSignIn(User user) async {
    if (_handlingSocialCallback) return;
    _handlingSocialCallback = true;
    final auth = Supabase.instance.client.auth;
    try {
      final providerName = await _preferences.getString(
        'pending_social_provider',
      );
      if (_socialProviderForName(providerName) == null) {
        if (providerName != null) await _clearPendingSocialSignIn();
        return;
      }

      final client = Supabase.instance.client;
      final displayName = (await _preferences.getString(
        'pending_social_display_name',
      ))?.trim();
      if (displayName != null && displayName.length >= 2) {
        await auth.updateUser(
          UserAttributes(
            data: {'display_name': displayName, 'full_name': displayName},
          ),
        );
        await client
            .from('profiles')
            .upsert({
              'user_id': user.id,
              'display_name': displayName,
            }, onConflict: 'user_id')
            .select('user_id')
            .single();
      }

      await _clearPendingSocialSignIn();
      _router?.go(await _authDestination(user.id));
    } catch (_) {
      try {
        await _clearPendingSocialSignIn();
      } catch (_) {}
      if (!mounted) return;
      final stillSignedIn = auth.currentSession != null;
      if (stillSignedIn) {
        _router?.go(await _authDestination(auth.currentUser?.id));
        return;
      }
      _router?.go('/auth');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _scaffoldMessengerKey.currentContext;
        final message = context == null
            ? null
            : AppLocalizations.of(context)?.socialSignInFailed;
        if (message != null) {
          _scaffoldMessengerKey.currentState?.showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
      });
    } finally {
      _handlingSocialCallback = false;
    }
  }

  Future<void> _loadPreferences() async {
    final language = await _preferences.getString('language');
    final theme = await _preferences.getString('theme');
    final userId = widget.supabaseConfigured
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    final market = userId == null
        ? await _preferences.getString('market')
        : await _preferences.getString(marketPreferenceKey(userId));
    const previewLocale = String.fromEnvironment('SAHA_PREVIEW_LOCALE');
    const previewTheme = String.fromEnvironment('SAHA_PREVIEW_THEME');
    final selectedLanguage = previewLocale.isNotEmpty
        ? previewLocale
        : language;
    final selectedTheme = previewTheme.isNotEmpty ? previewTheme : theme;
    if (!mounted) return;
    setState(() {
      _locale = switch (selectedLanguage) {
        'ar' || 'tr' || 'en' => Locale(selectedLanguage!),
        _ => null,
      };
      _themeMode = switch (selectedTheme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      _market = market == 'TR' ? 'TR' : 'IQ';
      _preferencesReady = true;
    });
  }

  Future<void> _setLocale(String language) async {
    setState(() => _locale = language == 'system' ? null : Locale(language));
    if (language == 'system') {
      await _preferences.remove('language');
    } else {
      await _preferences.setString('language', language);
    }
  }

  Future<void> _setTheme(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    await _preferences.setString('theme', mode.name);
  }

  Future<String> _authDestination(String? userId) async {
    if (userId == null) return '/';
    await _loadPreferences();
    final setupComplete =
        await _preferences.getBool(marketSetupCompletedKey(userId)) ?? false;
    return setupComplete ? '/' : '/setup';
  }

  String? _authDisplayName() {
    if (!widget.supabaseConfigured) return null;
    final metadata = Supabase.instance.client.auth.currentUser?.userMetadata;
    for (final key in const [
      'display_name',
      'full_name',
      'first_name',
      'name',
    ]) {
      final value = metadata?[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  Future<void> _routeAfterAuthentication(BuildContext context) async {
    final userId = widget.supabaseConfigured
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    final destination = await _authDestination(userId);
    if (context.mounted) context.go(destination);
  }

  GoRouter _createRouter() {
    final repository = ref.read(discoveryRepositoryProvider);
    const previewTab = String.fromEnvironment('SAHA_PREVIEW_TAB');
    return GoRouter(
      initialLocation: previewTab == 'setup'
          ? '/setup'
          : previewTab.isEmpty
          ? '/splash'
          : '/',
      routes: [
        GoRoute(
          path: '/splash',
          builder: (context, state) =>
              LaunchSplashScreen(onFinished: () => _finishSplash(context)),
        ),
        GoRoute(
          path: '/auth',
          pageBuilder: (context, state) => _softPage(
            state,
            WelcomeScreen(
              language: _locale?.languageCode ?? 'system',
              themeMode: _themeMode,
              authConfigured: widget.supabaseConfigured,
              initialCountryCode: _market == 'TR' ? '+90' : '+964',
              onLanguageChanged: _setLocale,
              onThemeChanged: _setTheme,
              onBrowseGuest: () => context.go('/'),
              onSignedIn: () => unawaited(_routeAfterAuthentication(context)),
              onOtpRequested: (phone, shouldCreateUser) => context.push(
                '/otp',
                extra: {'phone': phone, 'shouldCreateUser': shouldCreateUser},
              ),
            ),
          ),
        ),
        GoRoute(path: '/otp', redirect: (context, state) => '/auth'),
        GoRoute(
          path: '/auth/first-name',
          builder: (context, state) {
            if (repository is! SupabaseDiscoveryRepository) {
              return const Scaffold(body: SizedBox.shrink());
            }
            return CustomerNameScreen(
              repository: repository,
              onSaved: () => unawaited(_routeAfterAuthentication(context)),
            );
          },
        ),
        GoRoute(
          path: '/setup',
          builder: (context, state) => MarketLanguageScreen(
            repository: repository,
            language: _locale?.languageCode ?? 'system',
            initialDisplayName: _authDisplayName(),
            onLanguageChanged: _setLocale,
            onContinue: (market, city, displayName) async {
              final userId = widget.supabaseConfigured
                  ? Supabase.instance.client.auth.currentUser?.id
                  : null;
              if (repository is SupabaseDiscoveryRepository &&
                  displayName != null &&
                  displayName.trim().isNotEmpty) {
                await repository.saveCustomerDisplayName(displayName);
              }
              await _preferences.setString(marketPreferenceKey(userId), market);
              final cityKey = cityPreferenceKey(userId, market);
              if (city == null) {
                await _preferences.remove(cityKey);
              } else {
                await _preferences.setString(cityKey, city);
              }
              if (userId != null) {
                await _preferences.setBool(
                  marketSetupCompletedKey(userId),
                  true,
                );
              }
              if (!mounted) return;
              setState(() => _market = market);
              if (!context.mounted) return;
              context.go(userId == null ? '/auth' : '/');
            },
          ),
        ),
        GoRoute(
          path: '/',
          builder: (context, state) => CustomerShell(
            repository: repository,
            authConfigured: widget.supabaseConfigured,
            language: _locale?.languageCode ?? 'system',
            themeMode: _themeMode,
            initialMarket: _market,
            onLanguageChanged: _setLocale,
            onThemeChanged: _setTheme,
            initialTab: previewTab == 'explore'
                ? 1
                : previewTab == 'bookings'
                ? 2
                : 0,
            previewFieldDetails: previewTab == 'details',
            onOpenField: (field) =>
                context.push('/field/${field.id}', extra: field),
            onOpenAuth: (createAccount) =>
                context.push(createAccount ? '/auth?mode=create' : '/auth'),
          ),
        ),
        GoRoute(
          path: '/field/:id',
          builder: (context, state) {
            final field = state.extra;
            if (field is Field && repository != null) {
              return FieldScreen(field: field, repository: repository);
            }
            return const Scaffold(
              body: Center(child: Text('Field details are unavailable.')),
            );
          },
        ),
      ],
    );
  }

  Future<void> _finishSplash(BuildContext context) async {
    var hasSession = false;
    var sessionRejected = false;
    String? userId;
    if (widget.supabaseConfigured) {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession != null) {
        try {
          final user = (await auth.getUser()).user;
          if (user == null) {
            sessionRejected = true;
            await auth.signOut();
          } else {
            // Supabase Auth validates customer sessions. The app heartbeat is
            // reserved for staff roles and rejects ordinary customer users.
            hasSession = true;
            userId = user.id;
          }
        } on AuthException {
          sessionRejected = true;
          await auth.signOut();
        } catch (_) {
          // Keep a cached session during a transient network outage so the
          // customer can still reach public discovery and retry later.
          hasSession = !sessionRejected && auth.currentSession != null;
          userId = hasSession ? auth.currentUser?.id : null;
        }
      }
    }
    if (!mounted || !context.mounted) return;
    context.go(hasSession ? await _authDestination(userId) : '/auth');
  }

  @override
  Widget build(BuildContext context) {
    if (!_preferencesReady) {
      return MaterialApp(
        theme: SahaTheme.light,
        darkTheme: SahaTheme.dark,
        themeMode: ThemeMode.dark,
        home: Scaffold(
          backgroundColor: SahaColors.light['ink'],
          body: Center(
            child: CircularProgressIndicator(
              color: SahaColors.light['dashboard-neon'],
            ),
          ),
        ),
      );
    }
    final router = _router ??= _createRouter();
    return MaterialApp.router(
      title: 'SAHA',
      debugShowCheckedModeBanner: false,
      locale: _locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        final language = deviceLocale?.languageCode;
        return supportedLocales
                .where((locale) => locale.languageCode == language)
                .firstOrNull ??
            const Locale('en');
      },
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: SahaTheme.light,
      darkTheme: SahaTheme.dark,
      themeMode: _themeMode,
      builder: (context, child) {
        final language =
            _locale?.languageCode ??
            WidgetsBinding.instance.platformDispatcher.locale.languageCode;
        final theme = Theme.of(context);
        final text = theme.textTheme;
        TextStyle? noTracking(TextStyle? style) =>
            style?.copyWith(letterSpacing: 0);
        return Theme(
          data: language == 'ar'
              ? theme.copyWith(
                  textTheme: text.copyWith(
                    displayLarge: noTracking(text.displayLarge),
                    displayMedium: noTracking(text.displayMedium),
                    displaySmall: noTracking(text.displaySmall),
                    headlineLarge: noTracking(text.headlineLarge),
                    headlineMedium: noTracking(text.headlineMedium),
                    headlineSmall: noTracking(text.headlineSmall),
                    titleLarge: noTracking(text.titleLarge),
                    titleMedium: noTracking(text.titleMedium),
                    titleSmall: noTracking(text.titleSmall),
                    bodyLarge: noTracking(text.bodyLarge),
                    bodyMedium: noTracking(text.bodyMedium),
                    bodySmall: noTracking(text.bodySmall),
                    labelLarge: noTracking(text.labelLarge),
                    labelMedium: noTracking(text.labelMedium),
                    labelSmall: noTracking(text.labelSmall),
                  ),
                )
              : theme,
          child: child ?? const SizedBox.shrink(),
        );
      },
      routerConfig: router,
      scaffoldMessengerKey: _scaffoldMessengerKey,
    );
  }
}

class FoundationScreen extends StatelessWidget {
  const FoundationScreen({
    super.key,
    required this.language,
    required this.supabaseConfigured,
    required this.themeMode,
    required this.onLanguageChanged,
    required this.onThemeChanged,
  });

  final String language;
  final bool supabaseConfigured;
  final ThemeMode themeMode;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: const Text('SAHA')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    copy.title,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 16),
                  Text(copy.foundation),
                  const SizedBox(height: 8),
                  Text(copy.noData),
                  const SizedBox(height: 24),
                  CustomerAuthPanel(configured: supabaseConfigured),
                  const SizedBox(height: 32),
                  DropdownButtonFormField<String>(
                    initialValue: language,
                    decoration: InputDecoration(labelText: copy.language),
                    items: [
                      DropdownMenuItem(
                        value: 'system',
                        child: Text(copy.system),
                      ),
                      const DropdownMenuItem(
                        value: 'ar',
                        child: Text('العربية'),
                      ),
                      const DropdownMenuItem(
                        value: 'tr',
                        child: Text('Türkçe'),
                      ),
                      const DropdownMenuItem(
                        value: 'en',
                        child: Text('English'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) onLanguageChanged(value);
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<ThemeMode>(
                    initialValue: themeMode,
                    decoration: InputDecoration(labelText: copy.theme),
                    items: [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text(copy.system),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text(copy.light),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text(copy.dark),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) onThemeChanged(value);
                    },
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

class CustomerAuthPanel extends StatefulWidget {
  const CustomerAuthPanel({super.key, required this.configured});

  final bool configured;

  @override
  State<CustomerAuthPanel> createState() => _CustomerAuthPanelState();
}

class _CustomerAuthPanelState extends State<CustomerAuthPanel> {
  // Remains false until authoritative phone controls and delivery are verified.
  static const _phoneAuthEnabled = false;
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  bool _codeRequested = false;
  bool _busy = false;
  String? _notice;
  String? _authenticatedPhone;

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  bool _validMarketPhone(String value) =>
      RegExp(r'^\+(964|90)\d{7,12}$').hasMatch(value);

  Future<void> _requestCode() async {
    final copy = AppLocalizations.of(context)!;
    final phone = _phoneController.text.trim();
    if (!_validMarketPhone(phone)) {
      setState(() => _notice = copy.phoneInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: phone,
        shouldCreateUser: true,
      );
      if (!mounted) return;
      setState(() {
        _codeRequested = true;
        _notice = copy.otpDeliveryConditional;
      });
    } on AuthException {
      if (mounted) setState(() => _notice = copy.otpRequestFailed);
    } catch (_) {
      if (mounted) setState(() => _notice = copy.otpRequestFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    final copy = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        phone: _phoneController.text.trim(),
        token: _codeController.text.trim(),
        type: OtpType.sms,
      );
      if (!mounted) return;
      setState(() {
        _authenticatedPhone = response.user?.phone;
        _notice = response.user == null
            ? copy.otpVerificationFailed
            : copy.signedIn;
      });
    } on AuthException {
      if (mounted) setState(() => _notice = copy.otpVerificationFailed);
    } catch (_) {
      if (mounted) setState(() => _notice = copy.otpVerificationFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    if (mounted) {
      setState(() {
        _authenticatedPhone = null;
        _codeRequested = false;
        _codeController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context)!;
    if (!_phoneAuthEnabled) return Text(copy.phoneUnavailable);
    if (!widget.configured) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(copy.customerSignIn),
          const SizedBox(height: 8),
          Text(copy.authConfigurationMissing),
        ],
      );
    }
    if (_authenticatedPhone != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(copy.signedInAs(_authenticatedPhone!)),
          OutlinedButton(onPressed: _signOut, child: Text(copy.signOut)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(copy.customerSignIn),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneController,
          enabled: !_codeRequested && !_busy,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          decoration: InputDecoration(
            labelText: copy.phoneNumber,
            hintText: '+964… / +90…',
          ),
        ),
        if (_codeRequested) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _codeController,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: InputDecoration(labelText: copy.otpCode),
          ),
        ],
        const SizedBox(height: 8),
        FilledButton(
          onPressed: !_phoneAuthEnabled || _busy
              ? null
              : (_codeRequested ? _verifyCode : _requestCode),
          child: Text(
            _busy
                ? copy.pleaseWait
                : (_codeRequested ? copy.verifyOtp : copy.requestOtp),
          ),
        ),
        if (_notice != null) ...[
          const SizedBox(height: 8),
          Text(_notice!, textAlign: TextAlign.center, semanticsLabel: _notice),
        ],
      ],
    );
  }
}

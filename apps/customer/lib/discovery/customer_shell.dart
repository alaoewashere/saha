import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../brand/saha_brand_lockup.dart';
import '../l10n/app_localizations.dart';
import '../theme/palette.dart';
import '../theme/saha_theme.dart';
import 'avatar_selection_screen.dart';
import 'booking_flow.dart';
import 'bookings_tab_widgets.dart';
import 'floating_bottom_nav.dart';
import 'customer_avatars.dart';
import 'field_screen.dart';
import 'market_preferences.dart';
import 'repository.dart';
import 'widgets.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({
    super.key,
    required this.repository,
    this.authConfigured = false,
    required this.language,
    required this.themeMode,
    this.initialMarket = 'IQ',
    required this.onLanguageChanged,
    required this.onThemeChanged,
    this.initialTab = 0,
    this.previewFieldDetails = false,
    this.bookingNow,
    this.onOpenField,
    this.onOpenAuth,
  });

  final DiscoveryRepository? repository;
  final bool authConfigured;
  final String language;
  final ThemeMode themeMode;
  final String initialMarket;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<ThemeMode> onThemeChanged;
  final int initialTab;
  final bool previewFieldDetails;
  final DateTime? bookingNow;
  final ValueChanged<Field>? onOpenField;
  final ValueChanged<bool>? onOpenAuth;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell>
    with SingleTickerProviderStateMixin {
  final prefs = SharedPreferencesAsync();
  final search = TextEditingController();
  late final AnimationController _profileRing;
  StreamSubscription<dynamic>? _authSubscription;
  RealtimeChannel? _bookingListChannel;
  SupabaseDiscoveryRepository? _bookingListRepository;
  String? _bookingListOwnerId;
  VoidCallback? _profileSheetRefresh;
  String? _customerAvatarId;
  String? _avatarOwnerId;
  String? _profileDisplayName;
  String? _marketOwnerId;
  int _avatarRequest = 0;
  int _profileNameRequest = 0;
  bool? _ringMotionEnabled;
  String market = 'IQ';
  String? city;
  String query = '';
  bool pricedOnly = false;
  int tab = 0;
  Set<String> favorites = {};
  List<Market> markets = [];
  List<City> cities = [];
  List<Field> fields = [];
  bool loading = true;
  bool failed = false;
  int request = 0;
  Future<List<Map<String, dynamic>>>? bookingRows;
  int bookingSegment = 0;
  Timer? _bookingClock;
  bool _previewedFieldDetails = false;
  late ThemeMode _activeAppearance = widget.themeMode;

  @override
  void didUpdateWidget(covariant CustomerShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMarket != widget.initialMarket) {
      market = widget.initialMarket;
      city = null;
      unawaited(_restore());
    }
    if (oldWidget.repository != widget.repository) {
      _authSubscription?.cancel();
      _authSubscription = null;
      _listenForAuthUpdates();
      _listenForBookingListUpdates();
      _refreshCustomerAvatar();
      _refreshCustomerDisplayName();
      _marketOwnerId = _currentUserId;
      unawaited(_restore());
    }
    if (oldWidget.themeMode != widget.themeMode) {
      _activeAppearance = widget.themeMode;
    }
  }

  @override
  void initState() {
    super.initState();
    _profileRing = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    );
    tab = widget.initialTab.clamp(0, 3);
    if (tab == 2 && widget.repository?.signedIn == true) {
      bookingRows = widget.repository!.bookings();
    }
    _syncBookingClock();
    market = widget.initialMarket;
    _marketOwnerId = _currentUserId;
    _listenForAuthUpdates();
    _listenForBookingListUpdates();
    _refreshCustomerAvatar();
    _refreshCustomerDisplayName();
    _restore();
  }

  void _listenForAuthUpdates() {
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository) return;
    _authSubscription = repository.client.auth.onAuthStateChange.listen((_) {
      _refreshCustomerAvatar();
      _refreshCustomerDisplayName();
      _listenForBookingListUpdates();
      if (_marketOwnerId != _currentUserId) {
        _marketOwnerId = _currentUserId;
        unawaited(_restore());
      }
      if (mounted) {
        setState(() {
          if (tab == 2 && repository.signedIn) {
            bookingRows = repository.bookings();
          }
        });
      }
    });
  }

  void _listenForBookingListUpdates() {
    final repository = widget.repository;
    final userId =
        repository is SupabaseDiscoveryRepository && repository.signedIn
        ? repository.client.auth.currentUser?.id
        : null;
    if (_bookingListOwnerId == userId) return;

    final previousRepository = _bookingListRepository;
    final previousChannel = _bookingListChannel;
    _bookingListRepository = null;
    _bookingListChannel = null;
    _bookingListOwnerId = userId;
    if (previousRepository != null && previousChannel != null) {
      unawaited(previousRepository.client.removeChannel(previousChannel));
    }
    if (userId == null || repository is! SupabaseDiscoveryRepository) return;

    _bookingListRepository = repository;
    _bookingListChannel = repository.client
        .channel('customer-booking-list-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'customer_id',
            value: userId,
          ),
          callback: (_) => _refreshVisibleBookings(repository),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'customer_id',
            value: userId,
          ),
          callback: (_) => _refreshVisibleBookings(repository),
        )
        .subscribe();
  }

  void _refreshVisibleBookings(SupabaseDiscoveryRepository repository) {
    if (mounted && tab == 2) {
      setState(() => bookingRows = repository.bookings());
    }
  }

  Future<void> _refreshBookings() async {
    final repository = widget.repository;
    if (repository?.signedIn != true) return;
    final future = repository!.bookings();
    if (mounted) setState(() => bookingRows = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder presents the localized retry state.
    }
  }

  void _syncBookingClock() {
    _bookingClock?.cancel();
    _bookingClock = null;
    if (tab == 2 && widget.bookingNow == null) {
      _bookingClock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && tab == 2) setState(() {});
      });
    }
  }

  void _selectTab(int value) {
    final repository = widget.repository;
    setState(() {
      tab = value;
      if (value == 2 && repository?.signedIn == true) {
        bookingRows = repository!.bookings();
      }
    });
    _syncBookingClock();
  }

  String? get _currentUserId => widget.repository is SupabaseDiscoveryRepository
      ? (widget.repository as SupabaseDiscoveryRepository)
            .client
            .auth
            .currentUser
            ?.id
      : null;

  Future<void> _refreshCustomerAvatar() async {
    final loadRequest = ++_avatarRequest;
    final repository = widget.repository;
    if (repository == null || !repository.signedIn) {
      _avatarOwnerId = null;
      if (mounted) setState(() => _customerAvatarId = null);
      _profileSheetRefresh?.call();
      return;
    }

    final authUserId = repository is SupabaseDiscoveryRepository
        ? repository.client.auth.currentUser?.id
        : null;
    if (repository is SupabaseDiscoveryRepository &&
        _avatarOwnerId != authUserId) {
      _avatarOwnerId = authUserId;
      if (mounted) setState(() => _customerAvatarId = null);
      _profileSheetRefresh?.call();
    }
    try {
      final avatarId = await repository.customerAvatarId();
      if (!mounted || loadRequest != _avatarRequest) return;
      if (repository is SupabaseDiscoveryRepository &&
          repository.client.auth.currentUser?.id != authUserId) {
        return;
      }
      _avatarOwnerId = authUserId;
      setState(() => _customerAvatarId = avatarId);
      _profileSheetRefresh?.call();
    } catch (_) {
      if (!mounted || loadRequest != _avatarRequest) return;
      setState(() => _customerAvatarId = null);
      _profileSheetRefresh?.call();
    }
  }

  Future<void> _refreshCustomerDisplayName() async {
    final request = ++_profileNameRequest;
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository || !repository.signedIn) {
      if (mounted) setState(() => _profileDisplayName = null);
      _profileSheetRefresh?.call();
      return;
    }

    final user = repository.client.auth.currentUser;
    if (user == null) return;
    final metadata = user.userMetadata;
    String? metadataName;
    for (final key in const [
      'display_name',
      'full_name',
      'first_name',
      'name',
    ]) {
      final value = metadata?[key];
      if (value is String && value.trim().isNotEmpty) {
        metadataName = value.trim();
        break;
      }
    }

    String? displayName;
    try {
      displayName = await repository.customerDisplayName();
      if (displayName == null && metadataName != null) {
        await repository.saveCustomerDisplayName(metadataName);
        displayName = metadataName;
      }
    } catch (_) {
      // Auth metadata keeps the greeting available if profile sync is offline.
      displayName = metadataName;
    }
    if (!mounted ||
        request != _profileNameRequest ||
        repository.client.auth.currentUser?.id != user.id) {
      return;
    }
    setState(() => _profileDisplayName = displayName);
    _profileSheetRefresh?.call();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motionEnabled = !MediaQuery.of(context).disableAnimations;
    if (_ringMotionEnabled == motionEnabled) return;
    _ringMotionEnabled = motionEnabled;
    if (motionEnabled) {
      _profileRing.repeat();
    } else {
      _profileRing.stop();
    }
  }

  @override
  void dispose() {
    _bookingClock?.cancel();
    _authSubscription?.cancel();
    final bookingRepository = _bookingListRepository;
    final bookingChannel = _bookingListChannel;
    if (bookingRepository != null && bookingChannel != null) {
      unawaited(bookingRepository.client.removeChannel(bookingChannel));
    }
    _profileRing.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final initialRequest = request;
    try {
      final userId = widget.repository is SupabaseDiscoveryRepository
          ? (widget.repository as SupabaseDiscoveryRepository)
                .client
                .auth
                .currentUser
                ?.id
          : null;
      final saved = userId == null
          ? await prefs.getString(marketPreferenceKey(null))
          : await prefs.getString(marketPreferenceKey(userId));
      final restoredMarket = saved == 'TR' ? 'TR' : 'IQ';
      final restoredCity = userId == null
          ? await prefs.getString(cityPreferenceKey(null, restoredMarket))
          : await prefs.getString(cityPreferenceKey(userId, restoredMarket));
      final restoredFavorites =
          (await prefs.getStringList('favorite-fields') ?? []).toSet();
      if (!mounted || request != initialRequest) return;
      market = restoredMarket;
      city = restoredCity;
      favorites = restoredFavorites;
    } catch (_) {
      // Discovery remains useful if local preference storage is unavailable.
    }
    if (mounted && request == initialRequest) await _load();
  }

  Future<void> _load() async {
    final current = ++request;
    final repo = widget.repository;
    if (repo == null) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = false;
        });
      }
      return;
    }
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final availableMarkets = await repo.markets();
      final activeMarket = availableMarkets.any((entry) => entry.id == market)
          ? market
          : availableMarkets.firstOrNull?.id;
      if (activeMarket == null) {
        if (!mounted || current != request) return;
        setState(() {
          markets = availableMarkets;
          cities = [];
          fields = [];
          loading = false;
        });
        return;
      }
      final result = await Future.wait<Object>([
        repo.cities(activeMarket),
        repo.fields(activeMarket),
      ]);
      if (!mounted || current != request) return;
      setState(() {
        market = activeMarket;
        markets = availableMarkets;
        cities = result[0] as List<City>;
        fields = result[1] as List<Field>;
        if (city != null &&
            !cities.any((entry) => entry.id == city && entry.isEnabled)) {
          city = null;
        }
        loading = false;
      });
      try {
        final userId = widget.repository is SupabaseDiscoveryRepository
            ? (widget.repository as SupabaseDiscoveryRepository)
                  .client
                  .auth
                  .currentUser
                  ?.id
            : null;
        final key = cityPreferenceKey(userId, activeMarket);
        if (city == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, city!);
        }
      } catch (_) {}
      if (widget.previewFieldDetails &&
          fields.isNotEmpty &&
          !_previewedFieldDetails) {
        _previewedFieldDetails = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _open(fields.first);
        });
      }
    } catch (_) {
      if (mounted && current == request) {
        setState(() {
          failed = true;
          loading = false;
        });
      }
    }
  }

  Future<void> _market(String value) async {
    if (value == market) return;
    setState(() {
      market = value;
      city = null;
      fields = [];
      cities = [];
      query = '';
      search.clear();
    });
    request++;
    final selected = value;
    try {
      final userId = widget.repository is SupabaseDiscoveryRepository
          ? (widget.repository as SupabaseDiscoveryRepository)
                .client
                .auth
                .currentUser
                ?.id
          : null;
      await prefs.setString(marketPreferenceKey(userId), value);
      final remembered = userId == null
          ? await prefs.getString(cityPreferenceKey(null, value))
          : await prefs.getString(cityPreferenceKey(userId, value));
      if (!mounted || market != selected) return;
      city = remembered;
    } catch (_) {}
    if (mounted && market == selected) await _load();
  }

  Future<void> _setCity(String? value) async {
    setState(() => city = value == '' ? null : value);
    try {
      final userId = widget.repository is SupabaseDiscoveryRepository
          ? (widget.repository as SupabaseDiscoveryRepository)
                .client
                .auth
                .currentUser
                ?.id
          : null;
      final key = cityPreferenceKey(userId, market);
      if (city == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, city!);
      }
    } catch (_) {}
  }

  void _open(Field field) {
    final repo = widget.repository;
    if (repo == null) return;
    final openField = widget.onOpenField;
    if (openField != null) {
      openField(field);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/field/${field.id}'),
        builder: (_) => FieldScreen(field: field, repository: repo),
      ),
    );
  }

  void _openBooking(Map<String, dynamic> booking) {
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingFlowScreen(
          repository: repository,
          bookingId: booking['id'] as String,
        ),
      ),
    );
  }

  Future<void> _openBookingDirections(Field field) async {
    final hasCoordinates =
        field.latitude != null &&
        field.longitude != null &&
        field.latitude!.isFinite &&
        field.longitude!.isFinite &&
        field.latitude!.abs() <= 90 &&
        field.longitude!.abs() <= 180;
    if (!hasCoordinates) return;
    final coordinates = '${field.latitude},${field.longitude}';
    final uri = defaultTargetPlatform == TargetPlatform.iOS
        ? Uri.https('maps.apple.com', '/', {'q': coordinates})
        : Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': coordinates,
          });
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Keep navigation in the app if no maps handler is available.
    }
  }

  String _cityName(AppLocalizations t, Field field) =>
      cities
          .where((entry) => entry.id == field.cityId)
          .firstOrNull
          ?.localized(Localizations.localeOf(context).languageCode) ??
      (markets
              .where((entry) => entry.id == market)
              .firstOrNull
              ?.localized(Localizations.localeOf(context).languageCode) ??
          (market == 'IQ' ? t.iraq : t.turkiye));

  String _marketName(AppLocalizations t) =>
      markets
          .where((entry) => entry.id == market)
          .firstOrNull
          ?.localized(Localizations.localeOf(context).languageCode) ??
      (market == 'IQ' ? t.iraq : t.turkiye);

  String get _customerName {
    final savedName = _profileDisplayName?.trim();
    if (savedName != null && savedName.isNotEmpty) return savedName;
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository) return '';
    final metadata = repository.client.auth.currentUser?.userMetadata;
    for (final key in const [
      'first_name',
      'full_name',
      'name',
      'display_name',
    ]) {
      final value = metadata?[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return '';
  }

  String get _firstName =>
      _customerName
          .split(RegExp(r'\s+'))
          .where((part) => part.isNotEmpty)
          .firstOrNull ??
      '';

  String get _customerInitials {
    final parts = _customerName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    return parts
        .take(2)
        .map((part) => String.fromCharCode(part.runes.first))
        .join();
  }

  Future<String?> _editProfileName(AppLocalizations t, ThemeData theme) async {
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository || !repository.signedIn) {
      return null;
    }
    return showDialog<String>(
      context: context,
      builder: (_) => _ProfileNameDialog(
        repository: repository,
        initialName: _customerName,
        localization: t,
        theme: theme,
      ),
    );
  }

  Future<void> _showCityPicker(AppLocalizations t) async {
    final theme = Theme.of(context);
    var citySearch = '';
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final filter = citySearch.trim().toLowerCase();
          final visibleCities = cities.where((entry) {
            if (filter.isEmpty) return true;
            return [entry.name, entry.nameAr, entry.nameTr]
                .whereType<String>()
                .any((name) => name.toLowerCase().contains(filter));
          }).toList();
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * .76,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
              children: [
                Text(t.chooseCity, style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                if (markets.isNotEmpty)
                  SegmentedButton<String>(
                    segments: markets
                        .map(
                          (entry) => ButtonSegment(
                            value: entry.id,
                            label: Text(
                              entry.localized(
                                Localizations.localeOf(context).languageCode,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    selected: {market},
                    onSelectionChanged: (selection) async {
                      citySearch = '';
                      await _market(selection.first);
                      if (sheetContext.mounted) setSheetState(() {});
                    },
                  ),
                const SizedBox(height: 12),
                TextField(
                  key: ValueKey('city-search-$market'),
                  onChanged: (value) {
                    citySearch = value;
                    setSheetState(() {});
                  },
                  decoration: InputDecoration(
                    hintText: t.searchCity,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.allCities),
                  selected: city == null,
                  trailing: city == null
                      ? Icon(
                          Icons.check_rounded,
                          color: theme.colorScheme.primary,
                        )
                      : null,
                  onTap: () async {
                    await _setCity(null);
                    if (sheetContext.mounted) {
                      Navigator.of(sheetContext).pop();
                    }
                  },
                ),
                for (final entry in visibleCities)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    minVerticalPadding: 8,
                    title: Text(
                      entry.localized(
                        Localizations.localeOf(context).languageCode,
                      ),
                    ),
                    subtitle: entry.isEnabled ? null : Text(t.comingSoon),
                    enabled: entry.isEnabled,
                    selected: entry.id == city,
                    trailing: entry.id == city
                        ? Icon(
                            Icons.check_rounded,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                    onTap: entry.isEnabled
                        ? () async {
                            await _setCity(entry.id);
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop();
                            }
                          }
                        : null,
                  ),
                if (visibleCities.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text(t.cityListEmpty)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showProfileSheet() async {
    var signedIn = widget.repository?.signedIn ?? false;
    var openAvatarPicker = false;
    var authUser = widget.repository is SupabaseDiscoveryRepository
        ? (widget.repository as SupabaseDiscoveryRepository)
              .client
              .auth
              .currentUser
        : null;
    var selectedLanguage = Localizations.localeOf(context).languageCode;
    var selectedAppearance = _activeAppearance;
    var profileName = _customerName;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Localizations.override(
          context: sheetContext,
          locale: Locale(selectedLanguage),
          child: Builder(
            builder: (localizedContext) {
              _profileSheetRefresh = () {
                signedIn = widget.repository?.signedIn ?? false;
                authUser = widget.repository is SupabaseDiscoveryRepository
                    ? (widget.repository as SupabaseDiscoveryRepository)
                          .client
                          .auth
                          .currentUser
                    : null;
                profileName = _customerName;
                if (sheetContext.mounted) setSheetState(() {});
              };
              final t = AppLocalizations.of(localizedContext)!;
              final brightness = selectedAppearance == ThemeMode.system
                  ? MediaQuery.platformBrightnessOf(localizedContext)
                  : selectedAppearance == ThemeMode.dark
                  ? Brightness.dark
                  : Brightness.light;
              final theme = brightness == Brightness.dark
                  ? SahaTheme.dark
                  : SahaTheme.light;
              final scheme = theme.colorScheme;
              final palette = brightness == Brightness.dark
                  ? SahaColors.dark
                  : SahaColors.light;
              return Theme(
                data: theme,
                child: Material(
                  color: scheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          MediaQuery.sizeOf(localizedContext).height * .88,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        24,
                        12,
                        24,
                        28,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: .45,
                              ),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _profileAvatar(theme, signedIn: signedIn, size: 56),
                          const SizedBox(height: 12),
                          Text(
                            signedIn && profileName.isNotEmpty
                                ? profileName
                                : signedIn
                                ? t.profile
                                : t.profileGuestTitle,
                            style: theme.textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            signedIn
                                ? (authUser?.phone ?? authUser?.email ?? '')
                                : t.profileGuestBody,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          if (signedIn) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: _ProfileQuickTile(
                                    icon: Icons.calendar_month_outlined,
                                    label: t.myBookings,
                                    color: palette['dashboard-mint']!,
                                    foreground: palette['dashboard-mint-ink']!,
                                    onTap: () {
                                      Navigator.of(sheetContext).pop();
                                      _selectTab(2);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _ProfileQuickTile(
                                    icon: Icons.star_outline_rounded,
                                    label: t.reviews,
                                    color: palette['dashboard-lilac']!,
                                    foreground: palette['dashboard-lilac-ink']!,
                                    onTap: () => ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                          SnackBar(
                                            content: Text(t.reviewsAfterGame),
                                          ),
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Divider(color: scheme.outlineVariant),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.account_circle_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: Text(t.profilePicture),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () async {
                                final repository = widget.repository;
                                if (repository == null ||
                                    !repository.signedIn) {
                                  return;
                                }
                                openAvatarPicker = true;
                                Navigator.of(sheetContext).pop();
                              },
                            ),
                            Divider(color: scheme.outlineVariant),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.edit_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: Text(t.editProfile),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () async {
                                final updatedName = await _editProfileName(
                                  t,
                                  theme,
                                );
                                if (!mounted ||
                                    !sheetContext.mounted ||
                                    updatedName == null) {
                                  return;
                                }
                                _profileNameRequest++;
                                setState(
                                  () => _profileDisplayName = updatedName,
                                );
                                profileName = updatedName;
                                setSheetState(() {});
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(t.profileNameSaved)),
                                );
                              },
                            ),
                            Divider(color: scheme.outlineVariant),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.notifications_none_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: Text(t.notifications),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () {
                                Navigator.of(sheetContext).pop();
                                setState(() => tab = 3);
                              },
                            ),
                            Divider(color: scheme.outlineVariant),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.help_outline_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: Text(t.support),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () =>
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(t.profileFeatureComingSoon),
                                    ),
                                  ),
                            ),
                            Divider(color: scheme.outlineVariant),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.shield_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: Text(t.privacyAndTerms),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () =>
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(t.profileFeatureComingSoon),
                                    ),
                                  ),
                            ),
                            Divider(color: scheme.outlineVariant),
                            _preferencesControls(
                              t,
                              theme,
                              scheme,
                              selectedAppearance,
                              selectedLanguage,
                              onAppearanceChanged: (mode) {
                                setSheetState(() => selectedAppearance = mode);
                                setState(() => _activeAppearance = mode);
                                widget.onThemeChanged(mode);
                              },
                              onLanguageChanged: (language) {
                                setSheetState(
                                  () => selectedLanguage = language,
                                );
                                widget.onLanguageChanged(language);
                              },
                            ),
                            Divider(color: scheme.outlineVariant),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  Navigator.of(sheetContext).pop();
                                  final repository = widget.repository;
                                  if (repository
                                      is SupabaseDiscoveryRepository) {
                                    await repository.client.auth.signOut();
                                  }
                                  if (mounted) setState(() {});
                                },
                                icon: const Icon(Icons.logout_rounded),
                                label: Text(t.signOut),
                              ),
                            ),
                          ] else ...[
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: () {
                                  Navigator.of(sheetContext).pop();
                                  widget.onOpenAuth?.call(false);
                                },
                                child: Text(t.signInWithEmail),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: scheme.onSurface,
                                  side: BorderSide(color: scheme.outline),
                                ),
                                onPressed: () {
                                  Navigator.of(sheetContext).pop();
                                  widget.onOpenAuth?.call(true);
                                },
                                child: Text(t.createAccount),
                              ),
                            ),
                            const SizedBox(height: 10),
                            _preferencesControls(
                              t,
                              theme,
                              scheme,
                              selectedAppearance,
                              selectedLanguage,
                              onAppearanceChanged: (mode) {
                                setSheetState(() => selectedAppearance = mode);
                                setState(() => _activeAppearance = mode);
                                widget.onThemeChanged(mode);
                              },
                              onLanguageChanged: (language) {
                                setSheetState(
                                  () => selectedLanguage = language,
                                );
                                widget.onLanguageChanged(language);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    _profileSheetRefresh = null;
    if (!openAvatarPicker || !mounted) return;

    final repository = widget.repository;
    if (repository == null || !repository.signedIn) return;
    final avatarId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => AvatarSelectionScreen(
          repository: repository,
          initialAvatarId: _customerAvatarId,
        ),
      ),
    );
    if (!mounted || avatarId == null) return;
    _avatarRequest++;
    if (repository is SupabaseDiscoveryRepository) {
      _avatarOwnerId = repository.client.auth.currentUser?.id;
    }
    setState(() => _customerAvatarId = avatarId);
  }

  Widget _preferencesControls(
    AppLocalizations t,
    ThemeData theme,
    ColorScheme scheme,
    ThemeMode selectedAppearance,
    String selectedLanguage, {
    required ValueChanged<ThemeMode> onAppearanceChanged,
    required ValueChanged<String> onLanguageChanged,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _preferenceSectionTitle(
        theme,
        scheme,
        icon: Icons.wb_sunny_outlined,
        label: t.theme,
      ),
      const SizedBox(height: 8),
      for (final option in [
        (ThemeMode.system, t.system, Icons.brightness_auto_rounded),
        (ThemeMode.light, t.light, Icons.light_mode_rounded),
        (ThemeMode.dark, t.dark, Icons.dark_mode_rounded),
      ]) ...[
        _preferenceOption(
          theme,
          scheme,
          icon: option.$3,
          label: option.$2,
          selected: selectedAppearance == option.$1,
          onTap: () => onAppearanceChanged(option.$1),
        ),
        const SizedBox(height: 6),
      ],
      const SizedBox(height: 12),
      _preferenceSectionTitle(
        theme,
        scheme,
        icon: Icons.translate_rounded,
        label: t.language,
      ),
      const SizedBox(height: 8),
      for (final option in const [
        ('en', 'English'),
        ('tr', 'Türkçe'),
        ('ar', 'العربية'),
      ]) ...[
        _preferenceOption(
          theme,
          scheme,
          icon: Icons.language_rounded,
          label: option.$2,
          selected: selectedLanguage == option.$1,
          onTap: () => onLanguageChanged(option.$1),
        ),
        const SizedBox(height: 6),
      ],
    ],
  );

  Widget _preferenceSectionTitle(
    ThemeData theme,
    ColorScheme scheme, {
    required IconData icon,
    required String label,
  }) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 2, bottom: 2),
    child: Row(
      children: [
        Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Text(label, style: theme.textTheme.titleSmall),
      ],
    ),
  );

  Widget _preferenceOption(
    ThemeData theme,
    ColorScheme scheme, {
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? foreground : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded, size: 20, color: foreground),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _removeBookingFromHistory(
    SupabaseDiscoveryRepository repository,
    String bookingId,
    AppLocalizations t,
  ) async {
    try {
      await repository.hideBooking(bookingId);
      if (!mounted) return true;
      setState(() => bookingRows = repository.bookings());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.bookingRemoved)));
      return true;
    } catch (_) {
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.bookingRemoveError)));
      return false;
    }
  }

  List<Field> _visible({bool favoritesOnly = false}) {
    final needle = query.trim().toLowerCase();
    return fields.where((field) {
      final searchable = <String>[
        field.name,
        field.address ?? '',
        _cityName(AppLocalizations.of(context)!, field),
      ].join(' ').toLowerCase();
      return field.market.toUpperCase() == market.toUpperCase() &&
          (city == null || field.cityId == city) &&
          (!pricedOnly || field.price != null) &&
          (needle.isEmpty || searchable.contains(needle)) &&
          (!favoritesOnly || favorites.contains(field.id));
    }).toList();
  }

  List<String> _cardPhotoUrls(Field field) {
    final photos = field.photoGallery;
    final repository = widget.repository;
    if (repository is SupabaseDiscoveryRepository) {
      return photos.map(repository.thumbnailUrl).toList();
    }
    return photos;
  }

  Widget _fieldGrid(List<Field> visible, {bool loadingCards = false}) =>
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: loadingCards ? 4 : visible.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 3 / 4.3,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemBuilder: (context, index) {
          if (loadingCards) return const FieldCardSkeleton();
          final field = visible[index];
          return FieldCard(
            field: field,
            city: _cityName(AppLocalizations.of(context)!, field),
            photoUrls: _cardPhotoUrls(field),
            animationIndex: index,
            onOpen: () => _open(field),
          );
        },
      );

  Widget _noFields(AppLocalizations t) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(8, 18, 8, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.noFieldsTitle,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          t.noFieldsHelp,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );

  Future<void> _showFilters(AppLocalizations t) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t.filters, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                if (markets.isNotEmpty)
                  SegmentedButton<String>(
                    segments: markets
                        .map(
                          (entry) => ButtonSegment(
                            value: entry.id,
                            label: Text(
                              entry.localized(
                                Localizations.localeOf(context).languageCode,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    selected: {market},
                    onSelectionChanged: (selection) async {
                      await _market(selection.first);
                      if (sheetContext.mounted) setSheetState(() {});
                    },
                  )
                else
                  StateMessage(message: t.loadFailed, retry: _load),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('$market-$city-${cities.length}'),
                  initialValue: city ?? '',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t.city,
                    prefixIcon: const Icon(Icons.location_on_outlined),
                  ),
                  items: [
                    DropdownMenuItem(value: '', child: Text(t.allCities)),
                    ...cities.map(
                      (entry) => DropdownMenuItem(
                        value: entry.id,
                        enabled: entry.isEnabled,
                        child: Text(
                          entry.isEnabled
                              ? entry.localized(
                                  Localizations.localeOf(context).languageCode,
                                )
                              : '${entry.localized(Localizations.localeOf(context).languageCode)} · ${t.comingSoon}',
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) async {
                    await _setCity(value);
                    if (sheetContext.mounted) setSheetState(() {});
                  },
                ),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.availableOnly),
                  value: pricedOnly,
                  onChanged: (value) {
                    setState(() => pricedOnly = value);
                    setSheetState(() {});
                  },
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t.viewAll),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AppLocalizations t, ThemeData theme) {
    final signedIn = widget.repository?.signedIn ?? false;
    final greeting = signedIn && _firstName.isNotEmpty
        ? t.homeGreetingNamed(_firstName)
        : t.homeGreetingGuest;
    final languageCode = Localizations.localeOf(context).languageCode;
    final currentCity = city == null
        ? t.allCities
        : cities
                  .where((entry) => entry.id == city)
                  .firstOrNull
                  ?.localized(languageCode) ??
              t.allCities;
    final currentLocation = '${_marketName(t)} · $currentCity';
    final neon = SahaColors.light['dashboard-neon']!;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final avatar = CustomerAvatars.byId(_customerAvatarId);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 8),
      child: Row(
        textDirection: Directionality.of(context),
        children: [
          Semantics(
            button: true,
            label: t.profile,
            child: InkWell(
              key: const ValueKey('home-profile-button'),
              borderRadius: BorderRadius.circular(40),
              onTap: _showProfileSheet,
              child: SizedBox.square(
                dimension: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _profileRing,
                      builder: (context, child) => Transform.rotate(
                        angle: reduceMotion
                            ? 0
                            : _profileRing.value * math.pi * 2,
                        child: child,
                      ),
                      child: CustomPaint(
                        size: const Size.square(58),
                        painter: _DashedRingPainter(
                          theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: .7,
                          ),
                        ),
                      ),
                    ),
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: avatar == null
                          ? signedIn
                                ? theme.colorScheme.primary
                                : theme.colorScheme.primaryContainer
                          : theme.brightness == Brightness.dark
                          ? Colors.white
                          : Colors.black,
                      child: avatar == null
                          ? _headerAvatarFallback(theme, signedIn)
                          : ExcludeSemantics(
                              child: ClipOval(
                                child: Image.asset(
                                  avatar.assetPath,
                                  key: const ValueKey('home-selected-avatar'),
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) =>
                                      _headerAvatarFallback(theme, signedIn),
                                ),
                              ),
                            ),
                    ),
                    if (!signedIn)
                      PositionedDirectional(
                        top: 3,
                        end: 3,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: neon,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.colorScheme.surface,
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: neon.withValues(alpha: .55),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _WordRevealGreeting(
                  text: greeting,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                Semantics(
                  button: true,
                  label: '$currentLocation, ${t.changeLocation}',
                  child: InkWell(
                    onTap: () => _showCityPicker(t),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        textDirection: Directionality.of(context),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 17,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              currentLocation,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const SahaBrandLockup(width: 100, showLatin: false),
        ],
      ),
    );
  }

  Widget _headerAvatarFallback(ThemeData theme, bool signedIn) => Icon(
    Icons.person_outline_rounded,
    color: signedIn ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
    size: 24,
  );

  Widget _profileAvatar(
    ThemeData theme, {
    required bool signedIn,
    required double size,
  }) {
    final avatar = CustomerAvatars.byId(_customerAvatarId);
    final avatarBackdrop = theme.brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: avatar == null
          ? signedIn
                ? theme.colorScheme.primary
                : theme.colorScheme.primaryContainer
          : avatarBackdrop,
      child: avatar == null
          ? _customerInitials.isEmpty
                ? Icon(
                    Icons.person_outline_rounded,
                    size: size * .48,
                    color: signedIn
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
                  )
                : Text(
                    _customerInitials,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  )
          : ClipOval(
              child: Image.asset(
                avatar.assetPath,
                key: const ValueKey('profile-selected-avatar'),
                width: size,
                height: size,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Icon(
                  Icons.person_outline_rounded,
                  color: theme.brightness == Brightness.dark
                      ? Colors.black
                      : Colors.white,
                ),
              ),
            ),
    );
  }

  Widget _search(AppLocalizations t) => Row(
    children: [
      Expanded(
        child: SearchBar(
          controller: search,
          hintText: t.searchFields,
          leading: const Icon(Icons.search_rounded),
          trailing: query.isEmpty
              ? null
              : [
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).deleteButtonTooltip,
                    onPressed: () => setState(() {
                      search.clear();
                      query = '';
                    }),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
          onChanged: (value) => setState(() => query = value),
        ),
      ),
      const SizedBox(width: 10),
      SizedBox(
        width: SahaMetrics.touchTarget,
        height: SahaMetrics.touchTarget,
        child: FilledButton(
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(const StadiumBorder()),
          ),
          onPressed: () => _showFilters(t),
          child: Icon(Icons.tune_rounded, semanticLabel: t.filters),
        ),
      ),
    ],
  );

  Widget _home(AppLocalizations t, ThemeData theme) {
    final recommended = _visible().take(8).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
        children: [
          _header(t, theme),
          SahaHero(
            title: t.fieldsForYou,
            body: t.heroBody,
            actionLabel: t.browseFields,
            onAction: () => setState(() => tab = 1),
          ),
          const SizedBox(height: 14),
          _search(t),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  t.recommendedFields,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: Text(t.viewAll),
              ),
            ],
          ),
          if (loading)
            _fieldGrid(const [], loadingCards: true)
          else if (widget.repository == null)
            StateMessage(message: t.authConfigurationMissing)
          else if (failed)
            StateMessage(message: t.loadFailed, retry: _load)
          else if (recommended.isEmpty)
            _noFields(t)
          else
            _fieldGrid(recommended),
        ],
      ),
    );
  }

  Widget _explore(
    AppLocalizations t,
    ThemeData theme, {
    bool favoritesOnly = false,
  }) {
    final visible = _visible(favoritesOnly: favoritesOnly);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
        children: [
          _header(t, theme),
          const SizedBox(height: 8),
          Text(
            favoritesOnly ? t.favorites : t.explore,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          _search(t),
          const SizedBox(height: 18),
          if (loading)
            _fieldGrid(const [], loadingCards: true)
          else if (widget.repository == null)
            StateMessage(message: t.authConfigurationMissing)
          else if (failed)
            StateMessage(message: t.loadFailed, retry: _load)
          else if (visible.isEmpty)
            favoritesOnly ? StateMessage(message: t.noFavorites) : _noFields(t)
          else
            _fieldGrid(visible),
        ],
      ),
    );
  }

  Widget _bookings(AppLocalizations t, ThemeData theme) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: widget.repository?.signedIn == true ? bookingRows : null,
      builder: (context, snapshot) {
        final signedIn = widget.repository?.signedIn == true;
        final allBookings = snapshot.data ?? const <Map<String, dynamic>>[];
        final now = widget.bookingNow?.toUtc() ?? DateTime.now().toUtc();
        final segmentBookings =
            allBookings
                .where(
                  (booking) =>
                      _bookingSegmentFor(booking, now) == bookingSegment,
                )
                .toList()
              ..sort((left, right) {
                final leftStart =
                    _bookingDate(left['slot_start']) ??
                    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
                final rightStart =
                    _bookingDate(right['slot_start']) ??
                    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
                return bookingSegment == 0
                    ? leftStart.compareTo(rightStart)
                    : rightStart.compareTo(leftStart);
              });

        return RefreshIndicator(
          onRefresh: _refreshBookings,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
            children: [
              _header(t, theme),
              const SizedBox(height: 8),
              Text(
                t.bookingsTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              if (!signedIn)
                _bookingGuestPrompt(t, theme)
              else ...[
                BookingSegmentControl(
                  selectedIndex: bookingSegment,
                  onChanged: (index) => setState(() => bookingSegment = index),
                ),
                const SizedBox(height: 12),
                if (snapshot.connectionState != ConnectionState.done) ...[
                  const BookingSkeletonCard(index: 0),
                  const BookingSkeletonCard(index: 1),
                ] else if (snapshot.hasError)
                  _bookingError(t, theme)
                else if (segmentBookings.isEmpty)
                  _bookingEmpty(t, theme)
                else
                  ..._bookingCards(segmentBookings, t, theme, now),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _bookingGuestPrompt(AppLocalizations t, ThemeData theme) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 18),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        Icon(
          Icons.calendar_month_outlined,
          size: 36,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(t.customerSignIn, textAlign: TextAlign.center),
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: () => widget.onOpenAuth?.call(false),
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
          child: Text(
            t.signIn,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bookingError(AppLocalizations t, ThemeData theme) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 18),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        Icon(
          Icons.cloud_off_outlined,
          size: 36,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 12),
        Text(t.bookingsLoadError, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _refreshBookings,
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: Text(
            t.retry,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bookingEmpty(AppLocalizations t, ThemeData theme) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 18),
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.sports_soccer_rounded,
            color: theme.colorScheme.onPrimaryContainer,
            size: 30,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          switch (bookingSegment) {
            0 => t.noUpcomingBookings,
            1 => t.noPastBookings,
            _ => t.noCancelledBookings,
          },
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (bookingSegment == 0) ...[
          const SizedBox(height: 6),
          Text(t.noUpcomingBookingsBody, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => _selectTab(1),
            style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(
              t.explorePitches,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    ),
  );

  List<Widget> _bookingCards(
    List<Map<String, dynamic>> bookings,
    AppLocalizations t,
    ThemeData theme,
    DateTime now,
  ) {
    final repository = widget.repository;
    return bookings.map((booking) {
      final bookingId = booking['id'] as String;
      final cardState = _bookingCardState(booking, now);
      final field = booking['field'] as Field?;
      final card = BookingCardWidget(
        booking: booking,
        state: cardState,
        now: now,
        onOpen: () => _openBooking(booking),
        onUpload: () => _openBooking(booking),
        onDirections: field == null
            ? null
            : () => _openBookingDirections(field),
        onBookAgain: field == null ? null : () => _open(field),
      );
      final canRemove =
          cardState == BookingCardState.expired ||
          cardState == BookingCardState.cancelled ||
          cardState == BookingCardState.rejectedFinal ||
          cardState == BookingCardState.completed;
      if (!canRemove || repository is! SupabaseDiscoveryRepository) {
        return card;
      }
      return Dismissible(
        key: ValueKey<String>('booking-history-$bookingId'),
        direction: DismissDirection.endToStart,
        background: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsetsDirectional.only(end: 20),
          alignment: AlignmentDirectional.centerEnd,
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.delete_outline_rounded,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Text(
                t.removeBooking,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        confirmDismiss: (_) =>
            _removeBookingFromHistory(repository, bookingId, t),
        child: card,
      );
    }).toList();
  }

  int _bookingSegmentFor(Map<String, dynamic> booking, DateTime now) {
    final status = booking['status'] as String?;
    final start = _bookingDate(booking['slot_start']);
    final end = _bookingDate(booking['slot_end']);
    if (status == 'cancelled' || status == 'expired') return 2;
    if (status == 'rejected') {
      final deadline = _bookingDate(booking['retry_deadline']);
      if (deadline == null || !deadline.isAfter(now)) return 2;
      return 0;
    }
    if (status == 'held') {
      final expiry = _bookingDate(booking['hold_expires_at']);
      if (expiry != null && !expiry.isAfter(now)) return 2;
    }
    if (status == 'confirmed' && end != null && !end.isAfter(now)) return 1;
    if (status == 'held' ||
        status == 'receipt_submitted' ||
        status == 'confirmed') {
      if ((start != null && start.isAfter(now)) ||
          (end != null && end.isAfter(now))) {
        return 0;
      }
      return 1;
    }
    return 2;
  }

  BookingCardState _bookingCardState(
    Map<String, dynamic> booking,
    DateTime now,
  ) {
    switch (booking['status'] as String?) {
      case 'held':
        final expiry = _bookingDate(booking['hold_expires_at']);
        return expiry != null && !expiry.isAfter(now)
            ? BookingCardState.expired
            : BookingCardState.awaitingReceipt;
      case 'receipt_submitted':
        return BookingCardState.reviewing;
      case 'rejected':
        final deadline = _bookingDate(booking['retry_deadline']);
        return deadline != null && deadline.isAfter(now)
            ? BookingCardState.retryReceipt
            : BookingCardState.rejectedFinal;
      case 'confirmed':
        final end = _bookingDate(booking['slot_end']);
        return end != null && !end.isAfter(now)
            ? BookingCardState.completed
            : BookingCardState.confirmed;
      case 'cancelled':
        return BookingCardState.cancelled;
      case 'expired':
        return BookingCardState.expired;
      default:
        return BookingCardState.unavailable;
    }
  }

  DateTime? _bookingDate(Object? value) => value is String
      ? DateTime.tryParse(value)?.toUtc()
      : value is DateTime
      ? value.toUtc()
      : null;

  Widget _notifications(AppLocalizations t, ThemeData theme) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
    children: [
      _header(t, theme),
      const SizedBox(height: 8),
      Text(
        t.notifications,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 20),
      StateMessage(message: t.noNotifications),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final pages = [
      _home(t, theme),
      _explore(t, theme),
      _bookings(t, theme),
      _notifications(t, theme),
    ];
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: IndexedStack(index: tab, children: pages),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 0, 26, 18),
          child: SizedBox(
            height: 50,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: SahaFloatingBottomNav(
                  selectedIndex: tab,
                  labels: [t.home, t.explore, t.myBookings, t.notifications],
                  onDestinationSelected: _selectTab,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileQuickTile extends StatelessWidget {
  const _ProfileQuickTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: SizedBox(
        height: 112,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: foreground, size: 22),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DashedRingPainter extends CustomPainter {
  const _DashedRingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const dashCount = 24;
    const dashFraction = .52;
    final cycle = math.pi * 2 / dashCount;
    final radius = math.min(size.width, size.height) / 2 - 1;
    final bounds = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var index = 0; index < dashCount; index++) {
      canvas.drawArc(
        bounds,
        -math.pi / 2 + index * cycle,
        cycle * dashFraction,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _WordRevealGreeting extends StatefulWidget {
  const _WordRevealGreeting({required this.text, required this.style});

  final String text;
  final TextStyle? style;

  @override
  State<_WordRevealGreeting> createState() => _WordRevealGreetingState();
}

class _WordRevealGreetingState extends State<_WordRevealGreeting>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant _WordRevealGreeting oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _entrance
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.text.split(RegExp(r'\s+'));
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      return Semantics(
        label: widget.text,
        child: Text(widget.text, style: widget.style),
      );
    }
    return Semantics(
      label: widget.text,
      child: Wrap(
        textDirection: Directionality.of(context),
        spacing: 5,
        children: [
          for (var index = 0; index < words.length; index++)
            FadeTransition(
              opacity: CurvedAnimation(
                parent: _entrance,
                curve: Interval(
                  math.min(index * .12, .55),
                  math.min(index * .12 + .65, 1),
                  curve: Curves.easeOutCubic,
                ),
              ),
              child: SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(0, .28),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: _entrance,
                        curve: Interval(
                          math.min(index * .12, .55),
                          math.min(index * .12 + .65, 1),
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                    ),
                child: Text(words[index], style: widget.style),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProfileNameDialog extends StatefulWidget {
  const _ProfileNameDialog({
    required this.repository,
    required this.initialName,
    required this.localization,
    required this.theme,
  });

  final SupabaseDiscoveryRepository repository;
  final String initialName;
  final AppLocalizations localization;
  final ThemeData theme;

  @override
  State<_ProfileNameDialog> createState() => _ProfileNameDialogState();
}

class _ProfileNameDialogState extends State<_ProfileNameDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _controller.text.trim();
    final localization = widget.localization;
    if (name.length < 2 || name.length > 80) {
      setState(() => _error = localization.profileNameInvalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.saveCustomerDisplayName(name);
      if (mounted) Navigator.of(context).pop(name);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = localization.profileNameSaveError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final localization = widget.localization;
    return Theme(
      data: widget.theme,
      child: AlertDialog(
        title: Text(localization.editProfile),
        content: TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          maxLength: 80,
          onSubmitted: _saving ? null : (_) => _save(),
          decoration: InputDecoration(
            labelText: localization.fullName,
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(localization.cancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(localization.save),
          ),
        ],
      ),
    );
  }
}

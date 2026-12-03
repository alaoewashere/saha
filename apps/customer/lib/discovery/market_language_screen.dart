import 'dart:async';

import 'package:flutter/material.dart';

import '../brand/saha_brand_lockup.dart';
import '../l10n/app_localizations.dart';
import 'repository.dart';

enum _SetupStep { language, country, city, name, complete }

class MarketLanguageScreen extends StatefulWidget {
  const MarketLanguageScreen({
    super.key,
    required this.repository,
    required this.language,
    required this.initialDisplayName,
    required this.onLanguageChanged,
    required this.onContinue,
  });

  final DiscoveryRepository? repository;
  final String language;
  final String? initialDisplayName;
  final ValueChanged<String> onLanguageChanged;
  final Future<void> Function(String market, String? city, String? displayName)
  onContinue;

  @override
  State<MarketLanguageScreen> createState() => _MarketLanguageScreenState();
}

class _MarketLanguageScreenState extends State<MarketLanguageScreen> {
  final _citySearch = TextEditingController();
  final _name = TextEditingController();
  List<Market> _markets = [];
  List<City> _cities = [];
  late String _language;
  String? _market;
  String? _city;
  String? _displayName;
  bool _allCitiesSelected = false;
  bool _loadingMarkets = true;
  bool _loadingCities = false;
  bool _saving = false;
  bool _manualNameStepVisited = false;
  String? _error;
  String? _completionError;
  _SetupStep _step = _SetupStep.language;
  int _cityRequest = 0;
  late final Future<void> _profileNameLoad;

  @override
  void initState() {
    super.initState();
    _language = widget.language;
    _displayName = _cleanName(widget.initialDisplayName);
    _name.text = _displayName ?? '';
    _profileNameLoad = _loadProfileName();
    unawaited(_loadMarkets());
  }

  @override
  void dispose() {
    _citySearch.dispose();
    _name.dispose();
    super.dispose();
  }

  String? _cleanName(String? value) {
    final name = value?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  Future<void> _loadProfileName() async {
    final repository = widget.repository;
    if (repository is! SupabaseDiscoveryRepository) {
      return;
    }
    try {
      final profileName = await repository.customerDisplayName();
      if (!mounted) return;
      setState(() {
        _displayName = _cleanName(profileName) ?? _displayName;
        _name.value = TextEditingValue(
          text: _displayName ?? '',
          selection: TextSelection.collapsed(
            offset: (_displayName ?? '').length,
          ),
        );
      });
    } catch (_) {
      // OAuth metadata remains available as a fallback if the profile row
      // cannot be read yet.
    }
  }

  Future<void> _loadMarkets() async {
    final repository = widget.repository;
    if (repository == null) {
      if (!mounted) return;
      setState(() {
        _loadingMarkets = false;
        _error = 'configuration';
      });
      return;
    }
    setState(() {
      _loadingMarkets = true;
      _error = null;
    });
    try {
      final markets = await repository.markets();
      if (!mounted) return;
      setState(() {
        _markets = markets;
        _loadingMarkets = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMarkets = false;
        _error = 'network';
      });
    }
  }

  void _selectLanguage(String language) {
    setState(() {
      _language = language;
      _step = _SetupStep.country;
    });
    widget.onLanguageChanged(language);
  }

  Future<void> _selectCountry(String market) async {
    final request = ++_cityRequest;
    setState(() {
      _market = market;
      _city = null;
      _allCitiesSelected = false;
      _citySearch.clear();
      _cities = [];
      _loadingCities = true;
      _error = null;
      _step = _SetupStep.city;
    });
    await _loadCities(market, request: request);
  }

  Future<void> _loadCities(String market, {int? request}) async {
    final repository = widget.repository;
    if (repository == null) return;
    final cityRequest = request ?? ++_cityRequest;
    if (request == null) {
      setState(() {
        _loadingCities = true;
        _error = null;
      });
    }
    try {
      final cities = await repository.cities(market);
      if (!mounted || cityRequest != _cityRequest || _market != market) return;
      setState(() {
        _cities = cities;
        _loadingCities = false;
      });
    } catch (_) {
      if (!mounted || cityRequest != _cityRequest) return;
      setState(() {
        _cities = [];
        _loadingCities = false;
        _error = 'network';
      });
    }
  }

  Future<void> _selectCity({String? city, required bool allCities}) async {
    setState(() {
      _city = city;
      _allCitiesSelected = allCities;
    });
    await Future<void>.delayed(const Duration(milliseconds: 320));
    await _profileNameLoad;
    if (!mounted) return;
    final needsName = _displayName == null;
    setState(() {
      _manualNameStepVisited = needsName;
      _step = needsName ? _SetupStep.name : _SetupStep.complete;
    });
  }

  void _continueWithName() {
    final t = AppLocalizations.of(context)!;
    final value = _name.text.trim();
    if (value.length < 2 || value.length > 80) {
      setState(() => _error = t.profileNameInvalid);
      return;
    }
    setState(() {
      _displayName = value;
      _manualNameStepVisited = true;
      _error = null;
      _step = _SetupStep.complete;
    });
  }

  void _goBack() {
    setState(() {
      _error = null;
      _completionError = null;
      _step = switch (_step) {
        _SetupStep.language => _SetupStep.language,
        _SetupStep.country => _SetupStep.language,
        _SetupStep.city => _SetupStep.country,
        _SetupStep.name => _SetupStep.city,
        _SetupStep.complete =>
          _manualNameStepVisited ? _SetupStep.name : _SetupStep.city,
      };
    });
  }

  Future<void> _finishSetup() async {
    final market = _market;
    if (market == null || _saving) return;
    setState(() {
      _saving = true;
      _completionError = null;
    });
    try {
      await widget.onContinue(
        market,
        _allCitiesSelected ? null : _city,
        _cleanName(_name.text) ?? _displayName,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _completionError = AppLocalizations.of(context)!.profileNameSaveError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final stepNumber = switch (_step) {
      _SetupStep.language => 1,
      _SetupStep.country => 2,
      _SetupStep.city => 3,
      _SetupStep.name => 4,
      _SetupStep.complete => 4,
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 20),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox.square(
                        dimension: 44,
                        child: _step == _SetupStep.language
                            ? const SizedBox.shrink()
                            : IconButton(
                                tooltip: t.back,
                                onPressed: _saving ? null : _goBack,
                                icon: const Icon(Icons.arrow_back_rounded),
                              ),
                      ),
                      const Spacer(),
                      const SahaBrandLockup(width: 102),
                      const Spacer(),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '$stepNumber / 4',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: List.generate(4, (index) {
                      final active = index < stepNumber;
                      return Expanded(
                        child: AnimatedContainer(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          height: 5,
                          margin: EdgeInsetsDirectional.only(
                            end: index == 3 ? 0 : 7,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? theme.colorScheme.primary
                                : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, .035),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: SingleChildScrollView(
                        key: ValueKey(_step),
                        child: _stepContent(
                          context,
                          t,
                          languageCode,
                          reduceMotion: reduceMotion,
                        ),
                      ),
                    ),
                  ),
                  if (_step == _SetupStep.name) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        onPressed: _continueWithName,
                        child: Text(t.continueLabel),
                      ),
                    ),
                  ],
                  if (_step == _SetupStep.complete) ...[
                    if (_completionError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _completionError!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _finishSetup,
                        icon: _saving
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sports_soccer_rounded),
                        label: Text(t.setupStart),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepContent(
    BuildContext context,
    AppLocalizations t,
    String languageCode, {
    required bool reduceMotion,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final contentWidth =
        (MediaQuery.sizeOf(context).width.clamp(320.0, 560.0) - 52).toDouble();

    switch (_step) {
      case _SetupStep.language:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _intro(context, t.setupLanguageTitle, t.setupLanguageBody),
            const SizedBox(height: 22),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _languageCard(
                  context,
                  width: contentWidth / 2,
                  value: 'system',
                  label: t.system,
                  detail: t.setupSystemLanguage,
                  icon: Icons.settings_suggest_rounded,
                ),
                _languageCard(
                  context,
                  width: contentWidth / 2,
                  value: 'en',
                  label: 'English',
                  detail: 'English',
                  icon: Icons.language_rounded,
                ),
                _languageCard(
                  context,
                  width: contentWidth / 2,
                  value: 'tr',
                  label: 'Türkçe',
                  detail: 'Türkçe',
                  icon: Icons.translate_rounded,
                ),
                _languageCard(
                  context,
                  width: contentWidth / 2,
                  value: 'ar',
                  label: 'العربية',
                  detail: 'العربية',
                  icon: Icons.translate_rounded,
                ),
              ],
            ),
          ],
        );
      case _SetupStep.country:
        final markets = _markets;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _intro(context, t.setupCountryTitle, t.setupCountryBody),
            const SizedBox(height: 24),
            if (_loadingMarkets)
              const SizedBox(
                height: 150,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _loadError(context, t)
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final market in markets)
                    _countryCard(
                      context,
                      market,
                      width: (contentWidth - 12) / 2,
                      languageCode: languageCode,
                      prices: market.id == 'IQ' ? t.pricesIqd : t.pricesTry,
                    ),
                ],
              ),
          ],
        );
      case _SetupStep.city:
        final query = _citySearch.text.trim().toLowerCase();
        final visibleCities = _cities.where((city) {
          if (query.isEmpty) return true;
          return [city.name, city.nameAr, city.nameTr].whereType<String>().any(
            (name) => name.toLowerCase().contains(query),
          );
        }).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _intro(context, t.setupCityTitle, t.setupCityBody),
            const SizedBox(height: 18),
            TextField(
              controller: _citySearch,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: t.searchCity,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _citySearch.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: t.retry,
                        onPressed: () {
                          _citySearch.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: _loadingCities
                  ? const SizedBox(
                      height: 170,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(18),
                      child: _loadError(context, t),
                    )
                  : visibleCities.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(22),
                      child: Text(
                        t.cityListEmpty,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: visibleCities.length + 1,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: scheme.outlineVariant.withValues(alpha: .55),
                      ),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return _cityOption(
                            context,
                            label: t.allCities,
                            selected: _allCitiesSelected,
                            onTap: () =>
                                unawaited(_selectCity(allCities: true)),
                          );
                        }
                        final entry = visibleCities[index - 1];
                        return _cityOption(
                          context,
                          label: entry.localized(languageCode),
                          selected: entry.id == _city,
                          comingSoon: !entry.isEnabled,
                          comingSoonLabel: t.comingSoon,
                          onTap: entry.isEnabled
                              ? () => unawaited(
                                  _selectCity(city: entry.id, allCities: false),
                                )
                              : null,
                        );
                      },
                    ),
            ),
            if (_error != null && !_loadingCities) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _market == null
                    ? null
                    : () => unawaited(_loadCities(_market!)),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(t.retry),
              ),
            ],
          ],
        );
      case _SetupStep.name:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _intro(context, t.first_name_prompt, t.setupNameBody),
            const SizedBox(height: 24),
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              maxLength: 80,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _continueWithName(),
              decoration: InputDecoration(
                labelText: t.fullName,
                hintText: t.first_name,
                prefixIcon: const Icon(Icons.person_outline_rounded),
                counterText: '',
                errorText: _error,
              ),
            ),
            if (_displayName != null) ...[
              const SizedBox(height: 8),
              Text(
                _displayName!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        );
      case _SetupStep.complete:
        final market = _markets.where((item) => item.id == _market).firstOrNull;
        final cityName = _allCitiesSelected
            ? t.allCities
            : _cities
                      .where((item) => item.id == _city)
                      .firstOrNull
                      ?.localized(languageCode) ??
                  t.allCities;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: .45, end: 1),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 650),
                curve: Curves.elasticOut,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primary,
                    boxShadow: [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: .25),
                        blurRadius: 28,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 64,
                    color: scheme.onPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            Text(
              t.setupCompleteTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              t.setupCompleteBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            if (_displayName != null) ...[
              const SizedBox(height: 12),
              Text(
                _displayName!,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ],
            const SizedBox(height: 24),
            _summaryRow(
              context,
              Icons.flag_rounded,
              market?.localized(languageCode) ?? '',
            ),
            const SizedBox(height: 10),
            _summaryRow(context, Icons.location_on_outlined, cityName),
            const SizedBox(height: 10),
            _summaryRow(context, Icons.language_rounded, _languageLabel(t)),
          ],
        );
    }
  }

  Widget _intro(BuildContext context, String title, String subtitle) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.12,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _languageCard(
    BuildContext context, {
    required double width,
    required String value,
    required String label,
    required String detail,
    required IconData icon,
  }) {
    final selected = _language == value;
    return _choiceCard(
      context,
      width: width,
      selected: selected,
      onTap: () => _selectLanguage(value),
      icon: Icon(icon, size: 24),
      title: label,
      subtitle: detail,
    );
  }

  Widget _countryCard(
    BuildContext context,
    Market market, {
    required double width,
    required String languageCode,
    required String prices,
  }) {
    final selected = market.id == _market;
    final flag = market.id == 'IQ' ? '🇮🇶' : '🇹🇷';
    return _choiceCard(
      context,
      width: width,
      selected: selected,
      onTap: () => unawaited(_selectCountry(market.id)),
      icon: Text(flag, style: const TextStyle(fontSize: 27)),
      title: market.localized(languageCode),
      subtitle: prices,
    );
  }

  Widget _choiceCard(
    BuildContext context, {
    required double width,
    required bool selected,
    required VoidCallback onTap,
    required Widget icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: SizedBox(
        width: width,
        child: Material(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 126),
              padding: const EdgeInsetsDirectional.fromSTEB(15, 14, 12, 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 1.6 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? scheme.surface.withValues(alpha: .72)
                              : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: icon,
                      ),
                      const Spacer(),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: selected
                            ? Icon(
                                Icons.check_circle_rounded,
                                key: const ValueKey('selected'),
                                color: scheme.primary,
                              )
                            : const SizedBox(
                                key: ValueKey('unselected'),
                                width: 20,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected
                          ? scheme.onPrimaryContainer.withValues(alpha: .78)
                          : scheme.onSurfaceVariant,
                      height: 1.25,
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

  Widget _cityOption(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback? onTap,
    bool comingSoon = false,
    String? comingSoonLabel,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      minVerticalPadding: 10,
      title: Text(
        label,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: selected ? scheme.primary : scheme.onSurface,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      subtitle: comingSoon ? Text(comingSoonLabel ?? '') : null,
      enabled: onTap != null,
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.elasticOut),
          child: child,
        ),
        child: selected
            ? Container(
                key: ValueKey('selected-$label'),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: scheme.onPrimary,
                ),
              )
            : const SizedBox(
                key: ValueKey('not-selected'),
                width: 30,
                height: 30,
              ),
      ),
      onTap: onTap,
    );
  }

  Widget _loadError(BuildContext context, AppLocalizations t) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          _error == 'configuration' ? t.authConfigurationMissing : t.loadFailed,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        TextButton.icon(
          onPressed: _step == _SetupStep.country
              ? () => unawaited(_loadMarkets())
              : _market == null
              ? null
              : () => unawaited(_loadCities(_market!)),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(t.retry),
        ),
      ],
    );
  }

  Widget _summaryRow(BuildContext context, IconData icon, String value) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 15,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _languageLabel(AppLocalizations t) => switch (_language) {
    'system' => t.system,
    'tr' => 'Türkçe',
    'ar' => 'العربية',
    _ => 'English',
  };
}

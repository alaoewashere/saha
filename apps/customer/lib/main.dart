import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:saha_customer/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const SahaApp());

class SahaApp extends StatefulWidget {
  const SahaApp({super.key});

  @override
  State<SahaApp> createState() => _SahaAppState();
}

class _SahaAppState extends State<SahaApp> {
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  Locale? _locale;
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final language = await _preferences.getString('language');
    final theme = await _preferences.getString('theme');
    if (!mounted) return;
    setState(() {
      _locale = switch (language) {
        'ar' || 'tr' || 'en' => Locale(language!),
        _ => null,
      };
      _themeMode = switch (theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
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

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF17664D);
    return MaterialApp(
      title: 'SAHA',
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: _themeMode,
      home: FoundationScreen(
        language: _locale?.languageCode ?? 'system',
        themeMode: _themeMode,
        onLanguageChanged: _setLocale,
        onThemeChanged: _setTheme,
      ),
    );
  }
}

class FoundationScreen extends StatelessWidget {
  const FoundationScreen({
    super.key,
    required this.language,
    required this.themeMode,
    required this.onLanguageChanged,
    required this.onThemeChanged,
  });

  final String language;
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

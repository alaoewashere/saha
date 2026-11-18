// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get title => 'SAHA müşteri uygulaması';

  @override
  String get foundation => 'Proje temeli hazır.';

  @override
  String get noData =>
      'Güvenli kayıt tamamlandıktan sonra saha keşfi kullanılabilecek.';

  @override
  String get language => 'Dil';

  @override
  String get theme => 'Görünüm';

  @override
  String get system => 'Sistem';

  @override
  String get light => 'Açık';

  @override
  String get dark => 'Koyu';
}

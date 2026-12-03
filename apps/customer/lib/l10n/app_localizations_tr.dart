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

  @override
  String get authConfigurationMissing =>
      'Oturum açma şu anda kullanılamıyor. Misafir olarak gezmeye devam edebilirsin.';

  @override
  String get authTemporarilyUnavailable =>
      'Oturum açma şu anda kullanılamıyor. Misafir olarak gezmeye devam edebilirsin.';

  @override
  String get accountCreationUnavailable =>
      'Hesap oluşturma henüz kullanılamıyor. Misafir olarak gezmeye devam edebilirsin.';

  @override
  String get fullName => 'Ad soyad';

  @override
  String get termsAndPrivacy =>
      'Devam ederek Kullanım Koşulları ve Gizlilik Politikası\'nı kabul edersiniz.';

  @override
  String get customerSignIn =>
      'Sahaları giriş yapmadan keşfedin. Rezervasyon için e-posta veya bağlı bir hesapla giriş yapın.';

  @override
  String get phoneNumber => 'Telefon numarası';

  @override
  String get otpCode => 'Doğrulama kodu';

  @override
  String get requestOtp => 'Doğrulama kodu gönder';

  @override
  String get verifyOtp => 'Doğrula ve devam et';

  @override
  String get pleaseWait => 'Lütfen bekleyin…';

  @override
  String get phoneInvalid =>
      'Uluslararası biçimde Irak (+964) veya Türkiye (+90) telefon numarası girin.';

  @override
  String get otpDeliveryConditional =>
      'İstek alındı. SMS teslimatı sağlayıcı ayarlarına ve ülke doğrulamasına bağlıdır.';

  @override
  String get otpRequestFailed =>
      'Doğrulama kodu istenemedi. Daha sonra tekrar deneyin.';

  @override
  String get otpVerificationFailed => 'Doğrulama kodu doğrulanamadı.';

  @override
  String get signedIn => 'Telefon doğrulandı ve oturum açıldı.';

  @override
  String signedInAs(String phone) {
    return '$phone olarak oturum açıldı';
  }

  @override
  String get signOut => 'Oturumu kapat';

  @override
  String get explore => 'Keşfet';

  @override
  String get home => 'Ana sayfa';

  @override
  String get favorites => 'Favoriler';

  @override
  String get myBookings => 'Rezervasyonlar';

  @override
  String get profile => 'Profil';

  @override
  String get settings => 'Ayarlar';

  @override
  String get notifications => 'Bildirimler';

  @override
  String get noNotifications =>
      'Şimdilik yeni bildirim yok. Rezervasyon güncellemeleri burada görünür.';

  @override
  String get setupTitle => 'SAHA’yı kendine göre ayarla';

  @override
  String get setupBody =>
      'Bir ülke ve şehir seç. O ülkedeki tüm tesisleri görmek için Tüm şehirler\'i seç.';

  @override
  String get setupLanguageTitle => 'Dilini seç';

  @override
  String get setupLanguageBody => 'SAHA’da kullanmak istediğin dili seç.';

  @override
  String get setupSystemLanguage => 'Cihaz dilini kullan';

  @override
  String get setupCountryTitle => 'Nerede oynamak istersin?';

  @override
  String get setupCountryBody =>
      'Seçtiğin ülkeye göre şehirleri, sahaları ve fiyatları gösteririz.';

  @override
  String get setupCityTitle => 'Şehrini seç';

  @override
  String get setupCityBody =>
      'Bir şehir seç veya ülkenin tamamındaki sahaları gör.';

  @override
  String get setupNameBody => 'Bu ad SAHA profilinde görünür.';

  @override
  String get setupCompleteTitle => 'Hazırsın!';

  @override
  String get setupCompleteBody =>
      'SAHA’n hazır. Ülkeni ve şehrini istediğin zaman değiştirebilirsin.';

  @override
  String get setupStart => 'Keşfetmeye başla';

  @override
  String get continueLabel => 'Devam et';

  @override
  String get recommendedFields => 'Önerilen sahalar';

  @override
  String get viewAll => 'Tümünü gör';

  @override
  String get filters => 'Filtreler';

  @override
  String get changeLocation => 'Konumu değiştir';

  @override
  String get welcomeTitle => 'SAHA\'ya hoş geldin';

  @override
  String get welcomeBody => 'Bir saha bul, saatini seç ve takımını topla.';

  @override
  String get authHeadline => 'Sahaya çıkmaya hazır ol.';

  @override
  String get authSubtitle =>
      'Rezervasyon yapmak için giriş yap veya hesap oluştur.';

  @override
  String get orLabel => 'veya';

  @override
  String get continueWithEmail => 'E-posta ile devam et';

  @override
  String get continueWithGoogle => 'Google ile devam et';

  @override
  String get continueWithApple => 'Apple ile devam et';

  @override
  String get socialSignInFailed =>
      'Oturum açılamadı. Sağlayıcı ayarlarını kontrol edip tekrar deneyin.';

  @override
  String get signIn => 'Giriş yap';

  @override
  String get reviews => 'Değerlendirmeler';

  @override
  String get mapUnavailable => 'Harita kullanılamıyor';

  @override
  String get editProfile => 'Profili düzenle';

  @override
  String get support => 'Destek';

  @override
  String get privacyAndTerms => 'Gizlilik ve koşullar';

  @override
  String get reviewsAfterGame =>
      'Değerlendirmelerin tamamlanan maçlardan sonra burada görünür.';

  @override
  String get profileFeatureComingSoon => 'Bu bölüm yakında kullanıma açılacak.';

  @override
  String get authSuccessTitle => 'Giriş yaptın!';

  @override
  String get nameRequired => 'Hesap oluşturmak için adını gir.';

  @override
  String get profileNameInvalid => '2 ile 80 karakter arasında bir ad girin.';

  @override
  String get profileNameSaveError =>
      'Adın kaydedilemedi. Bağlantını kontrol edip tekrar dene.';

  @override
  String get profileNameSaved => 'Adın güncellendi.';

  @override
  String get save => 'Kaydet';

  @override
  String get cancel => 'İptal';

  @override
  String get checkEmailToFinish =>
      'Hesabın hazır. Giriş yapmayı tamamlamak için e-postanı kontrol et.';

  @override
  String get otpTitle => 'Kodu gir';

  @override
  String otpSentTo(String phone) {
    return '$phone numarasına 6 haneli kod gönderdik.';
  }

  @override
  String otpDigitLabel(int digit) {
    return '$digit. hane';
  }

  @override
  String get resendOtp => 'Yeni kod gönder';

  @override
  String resendOtpIn(int seconds) {
    return 'Yeni kod $seconds sn sonra gönderilebilir';
  }

  @override
  String get otpSuccessTitle => 'Telefonun doğrulandı!';

  @override
  String get back => 'Geri';

  @override
  String get continueWithPhone => 'Telefonla devam et';

  @override
  String get browseAsGuest => 'Misafir olarak keşfet';

  @override
  String get countryCode => 'Ülke kodu';

  @override
  String get phoneAuthUnavailable =>
      'Telefon doğrulaması henüz kullanılamıyor. Sahaları misafir olarak keşfedebilirsin.';

  @override
  String get emailAddress => 'E-posta adresi';

  @override
  String get password => 'Şifre';

  @override
  String get orContinueWithEmail => 'veya e-posta ile giriş yap';

  @override
  String get signInWithEmail => 'E-posta ile giriş yap';

  @override
  String get emailCredentialsRequired =>
      'Geçerli bir e-posta adresi ve şifre girin.';

  @override
  String get emailSignInFailed =>
      'Giriş yapılamadı. Bilgilerinizi kontrol edip tekrar deneyin.';

  @override
  String emailSignedInAs(String identity) {
    return '$identity olarak giriş yapıldı';
  }

  @override
  String get phoneVerificationStillRequired =>
      'Rezervasyonu tamamlamadan önce giriş yapın.';

  @override
  String get heroTitle => 'Sahan seni bekliyor.';

  @override
  String get heroBody => 'Sahanı seç, saatini ayır.';

  @override
  String get browseFields => 'Sahaları keşfet';

  @override
  String get searchFields => 'Saha ara';

  @override
  String get allCities => 'Tüm şehirler';

  @override
  String get iraq => 'Irak';

  @override
  String get turkiye => 'Türkiye';

  @override
  String get market => 'Ülke';

  @override
  String get city => 'Şehir';

  @override
  String get fieldsForYou => 'Sahanı bul';

  @override
  String get homeGreetingGuest => 'Merhaba';

  @override
  String homeGreetingNamed(String name) {
    return 'Merhaba, $name';
  }

  @override
  String get baghdad => 'Bağdat';

  @override
  String get istanbul => 'İstanbul';

  @override
  String get chooseCity => 'Şehrini seç';

  @override
  String get cityListEmpty =>
      'Şehir seçenekleri hazır olduğunda burada görünür.';

  @override
  String get searchCity => 'Şehir ara';

  @override
  String get comingSoon => 'Yakında';

  @override
  String get pricesIqd => 'Fiyatlar Irak dinarı · IQD';

  @override
  String get pricesTry => 'Fiyatlar Türk lirası · TRY';

  @override
  String get profileGuestTitle => 'Misafir olarak hoş geldin';

  @override
  String get profileGuestBody =>
      'Rezervasyonlarını ve güncellemelerini bir arada tutmak için giriş yap.';

  @override
  String get profilePicture => 'Profil fotoğrafı';

  @override
  String get chooseAvatar => 'Bir avatar seç';

  @override
  String get chooseAvatarDescription =>
      'Profilini temsil edecek bir avatar seç.';

  @override
  String get avatarPreview => 'Önizleme';

  @override
  String get avatarLoading => 'Kaydedilen avatarın yükleniyor…';

  @override
  String get avatarLoadError =>
      'Kaydedilen avatar yüklenemedi. Yine de seçim yapabilirsin.';

  @override
  String get avatarSaveError =>
      'Avatarın kaydedilemedi. Bağlantını kontrol edip tekrar dene.';

  @override
  String get saveAvatar => 'Avatarı kaydet';

  @override
  String get createAccount => 'Hesap oluştur';

  @override
  String get splashTagline => 'Sahanı bul. Oyunun keyfini çıkar.';

  @override
  String get noFields =>
      'Henüz bu filtrelere uyan yayınlanmış saha yok. Başka bir şehir veya ülke deneyin.';

  @override
  String get noFieldsTitle => 'Burada henüz saha yok';

  @override
  String get noFieldsHelp =>
      'Başka bir şehir dene. Yeni sahalar yakında geliyor.';

  @override
  String get loadFailed =>
      'Veriler yüklenemedi. Bağlantını kontrol edip tekrar dene.';

  @override
  String get bookingHoldRestriction =>
      'Son 24 saat içinde 3 geçici rezervasyon süreniz dolduğu için yeni rezervasyon engellendi.';

  @override
  String get retry => 'Tekrar dene';

  @override
  String get noReviews => 'Henüz doğrulanmış yorum yok';

  @override
  String get priceUnavailable => 'Fiyat belirlenmedi';

  @override
  String get perHour => 'saat başı';

  @override
  String get details => 'Saha detayları';

  @override
  String get bookNow => 'Hemen ayır';

  @override
  String get bookNowLabel => 'Hemen ayır';

  @override
  String get seeAvailableTimes => 'Uygun saatleri gör';

  @override
  String get aboutVenue => 'Saha hakkında';

  @override
  String get readMore => 'Devamını oku';

  @override
  String get readLess => 'Daha az';

  @override
  String get chooseTime => 'Saat seç';

  @override
  String get openInMaps => 'Haritada aç';

  @override
  String get timesError => 'Saatler yüklenemedi. Bağlantını kontrol et.';

  @override
  String get tryAgain => 'Tekrar dene';

  @override
  String get noSlotsDay => 'Bu gün için saat kalmadı';

  @override
  String get facilityScoreboard => 'Skor tabelası';

  @override
  String get facilitySpectators => 'Tribün';

  @override
  String get facilityToilets => 'Tuvalet';

  @override
  String get slotBooked => 'Dolu';

  @override
  String get slotAvailable => 'Müsait';

  @override
  String get slotSelected => 'Seçildi';

  @override
  String timeRangeTo(Object date, Object start, Object end) {
    return '$date · $start – $end';
  }

  @override
  String photoCounter(Object current, Object total) {
    return '$total fotoğraftan $current.';
  }

  @override
  String get shareVenue => 'Sahayı paylaş';

  @override
  String get parking => 'Otopark';

  @override
  String get lights => 'Aydınlatma';

  @override
  String get facilityTurf => 'Çim';

  @override
  String get facilityLights => 'Işık';

  @override
  String get showers => 'Duşlar';

  @override
  String get location => 'Konum';

  @override
  String get locationUnavailable => 'Adres henüz belirtilmedi';

  @override
  String get features => 'Olanaklar';

  @override
  String get featuresUnavailable => 'Olanaklar henüz listelenmedi';

  @override
  String get availability => 'Müsait saatler';

  @override
  String get chooseDate => 'Tarih seç';

  @override
  String get noSlots => 'Bu gün için uygun saat yok. Başka bir tarih dene.';

  @override
  String get bookingSummary => 'Rezervasyon özeti';

  @override
  String get oneHour => 'Bir saat';

  @override
  String get notReserved =>
      'Saat seçmek rezervasyon oluşturmaz. Saat size ayrılmadan önce sunucunun bekletmeyi onaylaması gerekir.';

  @override
  String get deposit => '%50 kapora';

  @override
  String get fullPayment => 'Tam ödeme';

  @override
  String get ownerTransfer => 'Doğrudan saha sahibine banka havalesi';

  @override
  String get checkoutBlocked =>
      'Rezervasyon henüz kullanılamıyor. Saha sahibi doğrulanmış banka bilgilerini eklemeli ve rezervasyon uygunluğu sağlanmalı.';

  @override
  String get verifyPhone => 'Devam etmek için giriş yapın';

  @override
  String get phoneUnavailable =>
      'Rezervasyonlarınızı görmek için giriş yapın. E-posta, Google veya Apple kullanabilirsiniz.';

  @override
  String get noFavorites =>
      'Kalp simgesine dokunarak saha kaydet. Favoriler bu cihazda saklanır.';

  @override
  String get noBookings =>
      'Yaptığınız rezervasyonlar burada görünür. Durumları, işletmeci dekontunuzu inceledikten sonra güncellenir.';

  @override
  String get savedField => 'Sahayı kaydet';

  @override
  String get removeFavorite => 'Favorilerden kaldır';

  @override
  String get photoUnavailable => 'Saha fotoğrafı eklenmedi';

  @override
  String get paymentStatus => 'Ödeme durumu';

  @override
  String get holdStatus => 'Dekont bekleniyor';

  @override
  String get reviewStatus => 'İşletmeci doğrulaması bekleniyor';

  @override
  String get retryStatus => 'Yeni dekont istendi';

  @override
  String get confirmedStatus => 'İşletmeci onayladı';

  @override
  String get completedStatus => 'Tamamlandı';

  @override
  String get expiredStatus => 'Süresi doldu';

  @override
  String get cancelledStatus => 'İptal edildi';

  @override
  String get unknownStatus => 'Durum kullanılamıyor';

  @override
  String get removeBooking => 'Rezervasyonu kaldır';

  @override
  String get removeBookingConfirm =>
      'Bu rezervasyonu geçmişinizden kaldırmak istiyor musunuz? Rezervasyon ve ödeme kayıtları saklanır.';

  @override
  String get bookingRemoved => 'Rezervasyon geçmişinizden kaldırıldı.';

  @override
  String get receiptBlocked =>
      'Güvenli dosya taraması ve rezervasyon yapılandırılana kadar dekont yüklenemez.';

  @override
  String get paymentTitle => 'Ödeme';

  @override
  String get holdingTime => 'Bu saati sizin için ayırıyoruz';

  @override
  String get howMuchPayNow => 'Şimdi ne kadar ödemek istersiniz?';

  @override
  String get depositSubtitle => 'Kalanı sahada ödeyin';

  @override
  String get fullPaymentSubtitle => 'Ödenecek başka tutar yok';

  @override
  String get sendMoneyTo => 'Ödemeyi gönderin';

  @override
  String get accountHolder => 'Hesap sahibi';

  @override
  String get bankName => 'Banka';

  @override
  String get ibanLabel => 'IBAN';

  @override
  String get amountToSend => 'Gönderilecek tutar';

  @override
  String get copy => 'Kopyala';

  @override
  String get copied => 'Kopyalandı';

  @override
  String get transferTrust =>
      'Para doğrudan saha sahibine gider. SAHA parayı tutmaz. Tam tutarı gönderin ve dekontunuzu saklayın.';

  @override
  String get ownerBankMissing =>
      'Saha sahibi henüz banka bilgilerini eklemedi.';

  @override
  String get bookingEligibilityMissing =>
      'Bu saha için rezervasyon henüz kullanılamıyor.';

  @override
  String get paySent => 'Parayı gönderdim';

  @override
  String get uploadReceiptTitle => 'Dekontu yükle';

  @override
  String get transferConfirmation =>
      'Havale onayının ekran görüntüsünü, fotoğrafını veya PDF’ini ekleyin.';

  @override
  String get choosePhoto => 'Fotoğraf seç';

  @override
  String get changePhoto => 'Fotoğrafı değiştir';

  @override
  String get sendReceipt => 'Dekontu gönder';

  @override
  String get uploadHint =>
      'Havale onayının ekran görüntüsünü, fotoğrafını veya PDF’ini ekleyin.';

  @override
  String get dropTitle => 'Dekontu buraya bırak';

  @override
  String get dropHelp =>
      'veya seçmek için dokun · fotoğraf veya PDF · en fazla 10 MB';

  @override
  String get dropRelease => 'Eklemek için bırak';

  @override
  String get changeFile => 'Dosyayı değiştir';

  @override
  String get removeFile => 'Kaldır';

  @override
  String get sending => 'Gönderiliyor…';

  @override
  String get errorFileType => 'Fotoğraf (JPG, PNG, HEIC) veya PDF kullan.';

  @override
  String get errorFileSize => 'Bu dosya 10 MB’tan büyük.';

  @override
  String get sheetPhotoLibrary => 'Fotoğraf arşivi';

  @override
  String get sheetCamera => 'Kamera';

  @override
  String get sheetFiles => 'Dosyalar';

  @override
  String get chooseFileFirst => 'Önce bir dosya seç';

  @override
  String get receiptFileAccessibility =>
      'En fazla 10 MB boyutunda dekont dosyası, fotoğraf veya PDF seç';

  @override
  String get receiptUploadFailed => 'Dekont gönderilemedi. Tekrar deneyin.';

  @override
  String get receiptScanBlocked =>
      'Bu dekont görseli güvenlik taramasında engellendi. Başka bir görsel seçin.';

  @override
  String get receiptScanUnavailable =>
      'Dekont taranamadığı için gönderilmedi. Daha sonra tekrar deneyin.';

  @override
  String get waitingOwner => 'Saha sahibini bekleyin';

  @override
  String get waitingOwnerBody =>
      'Saha sahibi dekontunuzu inceliyor. Rezervasyonunuz kabul ettiğinde onaylanır.';

  @override
  String get receiptSent => 'Dekont gönderildi';

  @override
  String get ownerVerifying => 'Saha sahibi doğruluyor';

  @override
  String get bookingConfirmed => 'Rezervasyon onaylandı';

  @override
  String get confirmedBody => 'Bu saat artık sizin. Sahada görüşürüz.';

  @override
  String get timeRanOut => 'Süre doldu';

  @override
  String get timeRanOutBody =>
      'Bu saati başkalarının ayırtabilmesi için serbest bıraktık.';

  @override
  String get chooseAnotherTime => 'Başka bir saat seç';

  @override
  String get receiptRejected => 'Dekont kabul edilmedi';

  @override
  String get receiptRejectedBody =>
      'Saha sahibi bu transferi doğrulayamadı. Rezervasyonunuzu korumak için yeni bir dekont yükleyin.';

  @override
  String get uploadNewReceipt => 'Yeni dekont yükle';

  @override
  String get ownerReason => 'Saha sahibinin notu';

  @override
  String get paid => 'Ödenen';

  @override
  String get leftToPay => 'Sahada ödenecek kalan';

  @override
  String get freeCancellation =>
      'Başlangıca 3 saat kalana kadar ücretsiz iptal.';

  @override
  String get viewBookings => 'Rezervasyonlarımı görüntüle';

  @override
  String get dateLabel => 'Tarih';

  @override
  String get timeLabel => 'Saat';

  @override
  String get bookingNo => 'Rezervasyon no.';

  @override
  String get paidBy => 'Ödeme';

  @override
  String get bankTransfer => 'Banka havalesi';

  @override
  String get statusLabel => 'Durum';

  @override
  String get ownerConfirmed => 'Saha sahibi onayladı';

  @override
  String get totalPaid => 'Toplam ödenen';

  @override
  String get printAgain => 'Tekrar yazdır';

  @override
  String receiptItem(String pitchSize) {
    return '$pitchSize saha · 1 saat';
  }

  @override
  String get photoLibrary => 'Fotoğraf arşivi';

  @override
  String get camera => 'Kamera';

  @override
  String get receiptBackConfirm =>
      'Bu ekrandan çıkılsın mı? Seçilen dekont silinecek.';

  @override
  String get signInToBook =>
      'Rezervasyon yapmak için e-posta veya bağlı bir hesapla giriş yapın.';

  @override
  String get availableOnly => 'Yalnızca fiyatı belirlenmiş';

  @override
  String get receivingDetails =>
      'İşletmecinin alıcı bilgileri yapılandırılmadı. Henüz para göndermeyin.';

  @override
  String get login_headline => 'Sahanı saniyeler içinde ayır';

  @override
  String get login_subtitle => 'Yakınındaki sahayı bul, bu akşam oyna.';

  @override
  String get continue_phone => 'Telefonla devam et';

  @override
  String get continue_apple => 'Apple ile devam et';

  @override
  String get continue_google => 'Google ile devam et';

  @override
  String get continue_email => 'E-posta ile devam et';

  @override
  String get browse_guest => 'Misafir olarak göz at';

  @override
  String terms_line(String terms, String privacy) {
    return 'Devam ederek $terms ve $privacy\'nı kabul edersin.';
  }

  @override
  String get terms_label => 'Kullanım Koşulları';

  @override
  String get privacy_label => 'Gizlilik Politikası';

  @override
  String get your_number => 'Numaran';

  @override
  String get your_email => 'E-postan';

  @override
  String get forgot_password => 'Şifremi unuttum?';

  @override
  String get first_name_prompt => 'Sana nasıl hitap edelim?';

  @override
  String get first_name => 'Adın';

  @override
  String get show_password => 'Şifreyi göster';

  @override
  String get hide_password => 'Şifreyi gizle';

  @override
  String get bookingsTitle => 'Rezervasyonlarım';

  @override
  String get bookingUpcoming => 'Yaklaşan';

  @override
  String get bookingPast => 'Geçmiş';

  @override
  String get bookingCancelled => 'İptal edilen';

  @override
  String get bookingOwnerReviewing => 'Saha sahibi dekontunuzu inceliyor';

  @override
  String get bookingUploadReceiptStatus => 'Dekontunuzu yükleyin';

  @override
  String get bookingRetryReceiptStatus =>
      'Dekont reddedildi. Yeni bir dekont yükleyin';

  @override
  String get bookingStatusConfirmed => 'Onaylandı';

  @override
  String get bookingStatusCompleted => 'Tamamlandı';

  @override
  String get bookingStatusCancelled => 'İptal edildi';

  @override
  String get bookingStatusExpired => 'Süreniz doldu';

  @override
  String get bookingStatusRejected => 'Reddedildi';

  @override
  String get bookingStatusUnavailable => 'Rezervasyon durumu görüntülenemiyor';

  @override
  String get bookingVenueUnavailable => 'Saha kullanılamıyor';

  @override
  String get bookingDateUnavailable => 'Tarih görüntülenemiyor';

  @override
  String get bookingApprovalNote =>
      'Saha sahibi onayladığında rezervasyonunuz kesinleşir.';

  @override
  String get bookingDepositLabel => '%50 kapora';

  @override
  String get bookingPaidInFull => 'Tamamı ödendi';

  @override
  String get bookingUploadReceipt => 'Dekont yükle';

  @override
  String get bookingUploadNewReceipt => 'Yeni dekont yükle';

  @override
  String get bookingViewReceipt => 'Dekontu görüntüle';

  @override
  String get bookingDirections => 'Yol tarifi';

  @override
  String get bookingPaidLabel => 'Ödenen';

  @override
  String get bookingBookAgain => 'Yeniden rezervasyon yap';

  @override
  String get bookingReceipt => 'Dekont';

  @override
  String bookingTimeLeft(String hours, String minutes) {
    return '$hours sa $minutes dk kaldı';
  }

  @override
  String get noUpcomingBookings => 'Yaklaşan rezervasyon yok';

  @override
  String get noUpcomingBookingsBody =>
      'Bir saha bulun ve saniyeler içinde rezervasyon yapın.';

  @override
  String get noPastBookings => 'Henüz geçmiş rezervasyon yok';

  @override
  String get noCancelledBookings => 'İptal edilmiş rezervasyon yok';

  @override
  String get bookingsLoadError =>
      'Rezervasyonlarınız yüklenemedi. Tekrar deneyin.';

  @override
  String get bookingRemoveError =>
      'Bu rezervasyon kaldırılamadı. Tekrar deneyin.';

  @override
  String get explorePitches => 'Sahaları keşfet';

  @override
  String get glassIntroEyebrow => 'OYUN BURADA BAŞLAR';

  @override
  String get glassIntroTitle => 'Sıradaki maçın.\nBir kaydırma uzakta.';

  @override
  String get glassIntroSubtitle =>
      'Sahanı bul. Arkadaşlarını topla.\nBu akşam sahada buluşun.';

  @override
  String get glassSwipe => 'Girmek için yukarı kaydır';

  @override
  String get glassTap => 'veya başlamak için dokun';

  @override
  String get glassMeet => 'SAHA ile tanış.';

  @override
  String get glassMeetSubtitle =>
      'Güzel maçlar, güzel bir sahada başlar.\nSeninkini bul.';

  @override
  String get glassMoveBubble =>
      'Cam balonu sürükleyin veya ok tuşlarıyla hareket ettirin.';
}

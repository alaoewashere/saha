// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get title => 'تطبيق ساحة';

  @override
  String get foundation => 'أساس المشروع جاهز.';

  @override
  String get noData => 'سيصبح اكتشاف الملاعب متاحًا بعد تنفيذ التسجيل الآمن.';

  @override
  String get language => 'اللغة';

  @override
  String get theme => 'المظهر';

  @override
  String get system => 'النظام';

  @override
  String get light => 'فاتح';

  @override
  String get dark => 'داكن';

  @override
  String get authConfigurationMissing =>
      'تسجيل الدخول غير متاح مؤقتًا. يمكنك المتابعة كضيف.';

  @override
  String get authTemporarilyUnavailable =>
      'تسجيل الدخول غير متاح مؤقتًا. يمكنك المتابعة كضيف.';

  @override
  String get accountCreationUnavailable =>
      'إنشاء الحساب غير متاح بعد. يمكنك المتابعة كضيف.';

  @override
  String get fullName => 'الاسم الكامل';

  @override
  String get termsAndPrivacy =>
      'بالمتابعة، أنت توافق على الشروط وسياسة الخصوصية.';

  @override
  String get customerSignIn =>
      'تصفّح الملاعب دون تسجيل الدخول. سجّل الدخول بالبريد الإلكتروني أو بحساب مرتبط للحجز.';

  @override
  String get phoneNumber => 'رقم الهاتف';

  @override
  String get otpCode => 'رمز التحقق';

  @override
  String get requestOtp => 'إرسال رمز التحقق';

  @override
  String get verifyOtp => 'تحقق ومتابعة';

  @override
  String get pleaseWait => 'يرجى الانتظار…';

  @override
  String get phoneInvalid =>
      'أدخل رقم هاتف عراقي (+964) أو تركي (+90) بالصيغة الدولية.';

  @override
  String get otpDeliveryConditional =>
      'تم قبول الطلب. يعتمد وصول الرسالة على إعداد المزوّد والتحقق في البلد.';

  @override
  String get otpRequestFailed => 'تعذر طلب رمز التحقق. حاول لاحقًا.';

  @override
  String get otpVerificationFailed => 'تعذر التحقق من الرمز.';

  @override
  String get signedIn => 'تم التحقق من الهاتف وتسجيل الدخول.';

  @override
  String signedInAs(String phone) {
    return 'تم تسجيل الدخول باسم $phone';
  }

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get explore => 'استكشف';

  @override
  String get home => 'الرئيسية';

  @override
  String get favorites => 'المفضلة';

  @override
  String get myBookings => 'حجوزاتي';

  @override
  String get profile => 'حسابي';

  @override
  String get settings => 'الإعدادات';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get noNotifications =>
      'لا توجد إشعارات جديدة الآن. ستظهر تحديثات الحجز هنا.';

  @override
  String get setupTitle => 'خصّص ساحة لك';

  @override
  String get setupBody =>
      'اختر البلد والمدينة. اختر كل المدن لعرض جميع الملاعب في البلد.';

  @override
  String get setupLanguageTitle => 'اختر لغتك';

  @override
  String get setupLanguageBody => 'اختر اللغة التي تريد استخدامها في ساحة.';

  @override
  String get setupSystemLanguage => 'استخدام لغة الجهاز';

  @override
  String get setupCountryTitle => 'أين تريد أن تلعب؟';

  @override
  String get setupCountryBody =>
      'تحدد الدولة المدن والملاعب والأسعار التي تظهر لك.';

  @override
  String get setupCityTitle => 'اختر مدينتك';

  @override
  String get setupCityBody =>
      'اختر مدينة واحدة أو استعرض الملاعب في كل مدن الدولة.';

  @override
  String get setupNameBody => 'سيظهر هذا الاسم في ملفك الشخصي على ساحة.';

  @override
  String get setupCompleteTitle => 'أنت جاهز!';

  @override
  String get setupCompleteBody =>
      'ساحة جاهزة لك. يمكنك تغيير الدولة والمدينة في أي وقت.';

  @override
  String get setupStart => 'ابدأ الاستكشاف';

  @override
  String get continueLabel => 'متابعة';

  @override
  String get recommendedFields => 'ملاعب مقترحة لك';

  @override
  String get viewAll => 'عرض الكل';

  @override
  String get filters => 'الفلاتر';

  @override
  String get changeLocation => 'تغيير الموقع';

  @override
  String get welcomeTitle => 'أهلًا بك في SAHA';

  @override
  String get welcomeBody => 'اكتشف ملعبًا واختر وقتك واجمع فريقك.';

  @override
  String get authHeadline => 'هيا بنا إلى الملعب.';

  @override
  String get authSubtitle => 'سجّل الدخول أو أنشئ حسابًا للحجز.';

  @override
  String get orLabel => 'أو';

  @override
  String get continueWithEmail => 'المتابعة بالبريد الإلكتروني';

  @override
  String get continueWithGoogle => 'المتابعة باستخدام Google';

  @override
  String get continueWithApple => 'المتابعة باستخدام Apple';

  @override
  String get socialSignInFailed =>
      'تعذر تسجيل الدخول. تحقق من إعداد المزوّد وحاول مجددًا.';

  @override
  String get signIn => 'دخول';

  @override
  String get reviews => 'تقييماتي';

  @override
  String get mapUnavailable => 'الخريطة غير متاحة';

  @override
  String get editProfile => 'تعديل الملف الشخصي';

  @override
  String get support => 'الدعم';

  @override
  String get privacyAndTerms => 'الخصوصية والشروط';

  @override
  String get reviewsAfterGame => 'ستظهر تقييماتك هنا بعد إكمال مباراة.';

  @override
  String get profileFeatureComingSoon => 'سيصبح هذا القسم متاحًا قريبًا.';

  @override
  String get authSuccessTitle => 'تم تسجيل الدخول!';

  @override
  String get nameRequired => 'أدخل اسمك لإنشاء الحساب.';

  @override
  String get profileNameInvalid => 'أدخل اسمًا يتكوّن من حرفين إلى 80 حرفًا.';

  @override
  String get profileNameSaveError =>
      'تعذر حفظ اسمك. تحقق من الاتصال وحاول مجددًا.';

  @override
  String get profileNameSaved => 'تم تحديث اسمك.';

  @override
  String get save => 'حفظ';

  @override
  String get cancel => 'إلغاء';

  @override
  String get checkEmailToFinish =>
      'حسابك جاهز. تحقق من بريدك لإكمال تسجيل الدخول.';

  @override
  String get otpTitle => 'أدخل الرمز';

  @override
  String otpSentTo(String phone) {
    return 'أرسلنا رمزًا من ٦ أرقام إلى $phone.';
  }

  @override
  String otpDigitLabel(int digit) {
    return 'الرقم $digit';
  }

  @override
  String get resendOtp => 'إرسال رمز جديد';

  @override
  String resendOtpIn(int seconds) {
    return 'يمكنك طلب رمز جديد بعد $seconds ثانية';
  }

  @override
  String get otpSuccessTitle => 'تم التحقق من هاتفك!';

  @override
  String get back => 'رجوع';

  @override
  String get continueWithPhone => 'المتابعة بالهاتف';

  @override
  String get browseAsGuest => 'تصفح كضيف';

  @override
  String get countryCode => 'رمز الدولة';

  @override
  String get phoneAuthUnavailable =>
      'توثيق الهاتف غير متاح بعد. يمكنك تصفح الملاعب كضيف.';

  @override
  String get emailAddress => 'البريد الإلكتروني';

  @override
  String get password => 'كلمة المرور';

  @override
  String get orContinueWithEmail => 'أو سجّل الدخول بالبريد الإلكتروني';

  @override
  String get signInWithEmail => 'تسجيل الدخول بالبريد الإلكتروني';

  @override
  String get emailCredentialsRequired =>
      'أدخل بريدًا إلكترونيًا صالحًا وكلمة المرور.';

  @override
  String get emailSignInFailed =>
      'تعذر تسجيل الدخول. تحقق من بياناتك وحاول مجددًا.';

  @override
  String emailSignedInAs(String identity) {
    return 'تم تسجيل الدخول باسم $identity';
  }

  @override
  String get phoneVerificationStillRequired => 'سجّل الدخول قبل إكمال الحجز.';

  @override
  String get heroTitle => 'ملعبك بانتظارك!';

  @override
  String get heroBody => 'اختر ملعبك واحجز وقتك.';

  @override
  String get browseFields => 'تصفح الملاعب';

  @override
  String get searchFields => 'ابحث عن ملعب';

  @override
  String get allCities => 'كل المدن';

  @override
  String get iraq => 'العراق';

  @override
  String get turkiye => 'تركيا';

  @override
  String get market => 'الدولة';

  @override
  String get city => 'المدينة';

  @override
  String get fieldsForYou => 'اعثر على ملعبك';

  @override
  String get homeGreetingGuest => 'أهلاً بك';

  @override
  String homeGreetingNamed(String name) {
    return 'مرحباً، $name';
  }

  @override
  String get baghdad => 'بغداد';

  @override
  String get istanbul => 'إسطنبول';

  @override
  String get chooseCity => 'اختر مدينتك';

  @override
  String get cityListEmpty => 'ستظهر خيارات المدن هنا عند توفرها.';

  @override
  String get searchCity => 'ابحث عن مدينة';

  @override
  String get comingSoon => 'قريبًا';

  @override
  String get pricesIqd => 'الأسعار بالدينار العراقي · IQD';

  @override
  String get pricesTry => 'الأسعار بالليرة التركية · TRY';

  @override
  String get profileGuestTitle => 'أهلاً بك كضيف';

  @override
  String get profileGuestBody =>
      'سجّل الدخول لتجميع حجوزاتك وتحديثاتك في مكان واحد.';

  @override
  String get profilePicture => 'الصورة الشخصية';

  @override
  String get chooseAvatar => 'اختر صورة رمزية';

  @override
  String get chooseAvatarDescription => 'اختر صورة رمزية لملفك الشخصي.';

  @override
  String get avatarPreview => 'معاينة';

  @override
  String get avatarLoading => 'جارٍ تحميل الصورة الرمزية المحفوظة…';

  @override
  String get avatarLoadError =>
      'تعذر تحميل صورتك الرمزية المحفوظة. يمكنك اختيار صورة أخرى.';

  @override
  String get avatarSaveError =>
      'تعذر حفظ الصورة الرمزية. تحقق من اتصالك وحاول مجددًا.';

  @override
  String get saveAvatar => 'حفظ الصورة الرمزية';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get splashTagline => 'اعثر على ملعبك. واستمتع باللعب.';

  @override
  String get noFields =>
      'لا توجد ملاعب منشورة تطابق هذه الخيارات حاليًا. جرّب مدينة أو دولة أخرى.';

  @override
  String get noFieldsTitle => 'لا توجد ملاعب هنا بعد';

  @override
  String get noFieldsHelp => 'جرّب مدينة أخرى، سنضيف ملاعب جديدة قريباً.';

  @override
  String get loadFailed => 'تعذر تحميل البيانات. تحقق من الاتصال وحاول مجددًا.';

  @override
  String get bookingHoldRestriction =>
      'تم منع الحجز لأن مهلة 3 حجوزات مؤقتة انتهت خلال آخر 24 ساعة.';

  @override
  String get retry => 'حاول مجددًا';

  @override
  String get noReviews => 'لا توجد تقييمات موثقة بعد';

  @override
  String get priceUnavailable => 'السعر غير مُعد';

  @override
  String get perHour => 'للساعة';

  @override
  String get details => 'تفاصيل الملعب';

  @override
  String get bookNow => 'احجز الآن';

  @override
  String get bookNowLabel => 'احجز الآن';

  @override
  String get seeAvailableTimes => 'عرض الأوقات المتاحة';

  @override
  String get aboutVenue => 'عن الملعب';

  @override
  String get readMore => 'اقرأ المزيد';

  @override
  String get readLess => 'عرض أقل';

  @override
  String get chooseTime => 'اختر وقتاً';

  @override
  String get openInMaps => 'افتح في الخرائط';

  @override
  String get timesError => 'تعذّر تحميل الأوقات. تحقق من اتصالك.';

  @override
  String get tryAgain => 'حاول مرة أخرى';

  @override
  String get noSlotsDay => 'لا توجد أوقات متاحة في هذا اليوم';

  @override
  String get facilityScoreboard => 'لوحة نتائج';

  @override
  String get facilitySpectators => 'مدرجات';

  @override
  String get facilityToilets => 'مرافق صحية';

  @override
  String get slotBooked => 'محجوز';

  @override
  String get slotAvailable => 'متاح';

  @override
  String get slotSelected => 'محدد';

  @override
  String timeRangeTo(Object date, Object start, Object end) {
    return '$date · $start – $end';
  }

  @override
  String photoCounter(Object current, Object total) {
    return 'الصورة $current من $total';
  }

  @override
  String get shareVenue => 'مشاركة الملعب';

  @override
  String get parking => 'موقف سيارات';

  @override
  String get lights => 'الإضاءة';

  @override
  String get facilityTurf => 'عشب';

  @override
  String get facilityLights => 'الإضاءة';

  @override
  String get showers => 'دُشّ';

  @override
  String get location => 'الموقع';

  @override
  String get locationUnavailable => 'لم يُحدد العنوان بعد';

  @override
  String get features => 'المرافق';

  @override
  String get featuresUnavailable => 'لم تُدرج المرافق بعد';

  @override
  String get availability => 'الأوقات المتاحة';

  @override
  String get chooseDate => 'اختر التاريخ';

  @override
  String get noSlots => 'لا توجد ساعات متاحة لهذا اليوم. اختر تاريخًا آخر.';

  @override
  String get bookingSummary => 'ملخص الحجز';

  @override
  String get oneHour => 'ساعة واحدة';

  @override
  String get notReserved =>
      'اختيار الموعد لا يحجزه. يجب أن يؤكد الخادم الحجز المؤقت قبل أن يصبح الوقت لك.';

  @override
  String get deposit => 'عربون ٥٠٪';

  @override
  String get fullPayment => 'الدفع الكامل';

  @override
  String get ownerTransfer => 'تحويل بنكي مباشر إلى مالك الملعب';

  @override
  String get checkoutBlocked =>
      'إتمام الحجز غير متاح حاليًا. يجب على صاحب الملعب إضافة بيانات مصرفية موثقة واستيفاء شروط الحجز.';

  @override
  String get verifyPhone => 'سجّل الدخول للمتابعة';

  @override
  String get phoneUnavailable =>
      'سجّل الدخول لعرض حجوزاتك. يمكنك استخدام البريد الإلكتروني أو Google أو Apple.';

  @override
  String get noFavorites =>
      'احفظ الملاعب بزر القلب. تبقى المفضلة على هذا الجهاز.';

  @override
  String get noBookings =>
      'ستظهر الحجوزات التي تنشئها هنا، وستتحدث حالتها بعد مراجعة المالك للإيصال.';

  @override
  String get savedField => 'احفظ الملعب';

  @override
  String get removeFavorite => 'إزالة من المفضلة';

  @override
  String get photoUnavailable => 'لم تُضف صورة للملعب';

  @override
  String get paymentStatus => 'حالة الدفع';

  @override
  String get holdStatus => 'بانتظار الإيصال';

  @override
  String get reviewStatus => 'بانتظار تحقق المالك';

  @override
  String get retryStatus => 'مطلوب إيصال بديل';

  @override
  String get confirmedStatus => 'مؤكد من المالك';

  @override
  String get completedStatus => 'مكتمل';

  @override
  String get expiredStatus => 'منتهي الصلاحية';

  @override
  String get cancelledStatus => 'ملغى';

  @override
  String get unknownStatus => 'الحالة غير متاحة';

  @override
  String get removeBooking => 'إزالة الحجز';

  @override
  String get removeBookingConfirm =>
      'هل تريد إزالة هذا الحجز من السجل؟ ستظل سجلات الحجز والدفع محفوظة.';

  @override
  String get bookingRemoved => 'تمت إزالة الحجز من السجل.';

  @override
  String get receiptBlocked =>
      'رفع الإيصالات غير متاح حتى إعداد فحص الملفات الآمن وإتمام الحجز.';

  @override
  String get paymentTitle => 'الدفع';

  @override
  String get holdingTime => 'نحتفظ بهذا الوقت من أجلك';

  @override
  String get howMuchPayNow => 'كم تريد أن تدفع الآن؟';

  @override
  String get depositSubtitle => 'ادفع الباقي في الملعب';

  @override
  String get fullPaymentSubtitle => 'لا يوجد مبلغ متبقٍ للدفع';

  @override
  String get sendMoneyTo => 'أرسل المبلغ إلى';

  @override
  String get accountHolder => 'صاحب الحساب';

  @override
  String get bankName => 'المصرف';

  @override
  String get ibanLabel => 'IBAN';

  @override
  String get amountToSend => 'المبلغ المطلوب إرساله';

  @override
  String get copy => 'نسخ';

  @override
  String get copied => 'تم النسخ';

  @override
  String get transferTrust =>
      'يذهب المال مباشرةً إلى صاحب الملعب. لا تحتفظ SAHA بالأموال. أرسل المبلغ المحدد واحتفظ بالإيصال.';

  @override
  String get ownerBankMissing => 'لم يضف صاحب الملعب تفاصيله المصرفية بعد.';

  @override
  String get bookingEligibilityMissing => 'الحجز غير متاح لهذا الملعب بعد.';

  @override
  String get paySent => 'أرسلت المال';

  @override
  String get uploadReceiptTitle => 'ارفع الإيصال';

  @override
  String get transferConfirmation =>
      'أضف لقطة شاشة أو صورة أو ملف PDF لتأكيد التحويل.';

  @override
  String get choosePhoto => 'اختر صورة';

  @override
  String get changePhoto => 'غيّر الصورة';

  @override
  String get sendReceipt => 'إرسال الإيصال';

  @override
  String get uploadHint => 'أضف لقطة شاشة أو صورة أو ملف PDF لتأكيد التحويل.';

  @override
  String get dropTitle => 'أفلت الإيصال هنا';

  @override
  String get dropHelp => 'أو المس للاختيار · صورة أو PDF · حتى 10 ميغابايت';

  @override
  String get dropRelease => 'أفلت للإرفاق';

  @override
  String get changeFile => 'تغيير الملف';

  @override
  String get removeFile => 'إزالة';

  @override
  String get sending => 'جارٍ الإرسال…';

  @override
  String get errorFileType => 'استخدم صورة (JPG أو PNG أو HEIC) أو ملف PDF.';

  @override
  String get errorFileSize => 'حجم الملف أكبر من 10 ميغابايت.';

  @override
  String get sheetPhotoLibrary => 'مكتبة الصور';

  @override
  String get sheetCamera => 'الكاميرا';

  @override
  String get sheetFiles => 'الملفات';

  @override
  String get chooseFileFirst => 'اختر ملفًا أولًا';

  @override
  String get receiptFileAccessibility =>
      'اختر ملف إيصال أو صورة أو PDF حتى 10 ميغابايت';

  @override
  String get receiptUploadFailed => 'تعذّر إرسال الإيصال. حاول مرة أخرى.';

  @override
  String get receiptScanBlocked =>
      'تم حظر صورة الإيصال في فحص الأمان. اختر صورة أخرى.';

  @override
  String get receiptScanUnavailable =>
      'لم يتم إرسال الإيصال لأن فحصه لم يكتمل. حاول مرة أخرى لاحقاً.';

  @override
  String get waitingOwner => 'بانتظار صاحب الملعب';

  @override
  String get waitingOwnerBody =>
      'يراجع صاحب الملعب إيصالك. سيتم تأكيد حجزك بعد قبوله.';

  @override
  String get receiptSent => 'تم إرسال الإيصال';

  @override
  String get ownerVerifying => 'صاحب الملعب يتحقق';

  @override
  String get bookingConfirmed => 'تم تأكيد الحجز';

  @override
  String get confirmedBody => 'أصبح الوقت لك. نراك في الملعب.';

  @override
  String get timeRanOut => 'انتهى الوقت';

  @override
  String get timeRanOutBody => 'أتحنا هذا الوقت للآخرين للحجز.';

  @override
  String get chooseAnotherTime => 'اختر وقتاً آخر';

  @override
  String get receiptRejected => 'لم يُقبل الإيصال';

  @override
  String get receiptRejectedBody =>
      'لم يتمكن صاحب الملعب من التحقق من هذا التحويل. حمّل إيصالاً جديداً للاحتفاظ بحجزك.';

  @override
  String get uploadNewReceipt => 'حمّل إيصالاً جديداً';

  @override
  String get ownerReason => 'ملاحظة صاحب الملعب';

  @override
  String get paid => 'المدفوع';

  @override
  String get leftToPay => 'المتبقي للدفع في الملعب';

  @override
  String get freeCancellation => 'إلغاء مجاني حتى 3 ساعات قبل الموعد.';

  @override
  String get viewBookings => 'عرض حجوزاتي';

  @override
  String get dateLabel => 'التاريخ';

  @override
  String get timeLabel => 'الوقت';

  @override
  String get bookingNo => 'رقم الحجز';

  @override
  String get paidBy => 'طريقة الدفع';

  @override
  String get bankTransfer => 'تحويل مصرفي';

  @override
  String get statusLabel => 'الحالة';

  @override
  String get ownerConfirmed => 'أكّد صاحب الملعب';

  @override
  String get totalPaid => 'إجمالي المدفوع';

  @override
  String get printAgain => 'اطبع مرة أخرى';

  @override
  String receiptItem(String pitchSize) {
    return 'ساعة واحدة · ملعب $pitchSize';
  }

  @override
  String get photoLibrary => 'مكتبة الصور';

  @override
  String get camera => 'الكاميرا';

  @override
  String get receiptBackConfirm =>
      'هل تريد مغادرة هذه الشاشة؟ سيتم حذف الإيصال المحدد.';

  @override
  String get signInToBook =>
      'سجّل الدخول بالبريد الإلكتروني أو بحساب مرتبط لإجراء الحجز.';

  @override
  String get availableOnly => 'بأسعار مُعدة فقط';

  @override
  String get receivingDetails =>
      'بيانات الاستلام الخاصة بالمالك غير مُعدة. لا تحوّل أي أموال حاليًا.';

  @override
  String get login_headline => 'احجز ملعبك بثوانٍ';

  @override
  String get login_subtitle => 'اعثر على ملعب قريب والعب الليلة.';

  @override
  String get continue_phone => 'المتابعة بالهاتف';

  @override
  String get continue_apple => 'المتابعة بحساب Apple';

  @override
  String get continue_google => 'المتابعة بحساب Google';

  @override
  String get continue_email => 'المتابعة بالبريد الإلكتروني';

  @override
  String get browse_guest => 'تصفح كضيف';

  @override
  String terms_line(String terms, String privacy) {
    return 'بالمتابعة أنت توافق على $terms و$privacy.';
  }

  @override
  String get terms_label => 'الشروط';

  @override
  String get privacy_label => 'سياسة الخصوصية';

  @override
  String get your_number => 'رقمك';

  @override
  String get your_email => 'بريدك';

  @override
  String get forgot_password => 'هل نسيت كلمة المرور؟';

  @override
  String get first_name_prompt => 'ما الاسم الذي تفضّل أن نناديك به؟';

  @override
  String get first_name => 'الاسم الأول';

  @override
  String get show_password => 'إظهار كلمة المرور';

  @override
  String get hide_password => 'إخفاء كلمة المرور';

  @override
  String get bookingsTitle => 'حجوزاتي';

  @override
  String get bookingUpcoming => 'القادمة';

  @override
  String get bookingPast => 'السابقة';

  @override
  String get bookingCancelled => 'الملغاة';

  @override
  String get bookingOwnerReviewing => 'المالك يراجع إيصالك';

  @override
  String get bookingUploadReceiptStatus => 'أرسل إيصالك';

  @override
  String get bookingRetryReceiptStatus => 'رُفض الإيصال. أرسل إيصالًا جديدًا';

  @override
  String get bookingStatusConfirmed => 'تم التأكيد';

  @override
  String get bookingStatusCompleted => 'مكتمل';

  @override
  String get bookingStatusCancelled => 'ملغى';

  @override
  String get bookingStatusExpired => 'انتهت المهلة';

  @override
  String get bookingStatusRejected => 'مرفوض';

  @override
  String get bookingStatusUnavailable => 'حالة الحجز غير متاحة';

  @override
  String get bookingVenueUnavailable => 'الملعب غير متاح';

  @override
  String get bookingDateUnavailable => 'التاريخ غير متاح';

  @override
  String get bookingApprovalNote => 'يتأكد الحجز بعد موافقة المالك.';

  @override
  String get bookingDepositLabel => 'العربون ٥٠٪';

  @override
  String get bookingPaidInFull => 'مدفوع بالكامل';

  @override
  String get bookingUploadReceipt => 'رفع الإيصال';

  @override
  String get bookingUploadNewReceipt => 'رفع إيصال جديد';

  @override
  String get bookingViewReceipt => 'عرض الإيصال';

  @override
  String get bookingDirections => 'الاتجاهات';

  @override
  String get bookingPaidLabel => 'المدفوع';

  @override
  String get bookingBookAgain => 'احجز مرة أخرى';

  @override
  String get bookingReceipt => 'الإيصال';

  @override
  String bookingTimeLeft(String hours, String minutes) {
    return 'متبقٍ $hours ساعة و$minutes دقيقة';
  }

  @override
  String get noUpcomingBookings => 'لا توجد حجوزات قادمة';

  @override
  String get noUpcomingBookingsBody => 'ابحث عن ملعب واحجزه خلال ثوانٍ.';

  @override
  String get noPastBookings => 'لا توجد حجوزات سابقة بعد';

  @override
  String get noCancelledBookings => 'لا توجد حجوزات ملغاة';

  @override
  String get bookingsLoadError => 'تعذّر تحميل حجوزاتك. حاول مرة أخرى.';

  @override
  String get bookingRemoveError => 'تعذّر حذف هذا الحجز. حاول مرة أخرى.';

  @override
  String get explorePitches => 'استكشف الملاعب';

  @override
  String get glassIntroEyebrow => 'من هنا تبدأ المباراة';

  @override
  String get glassIntroTitle => 'مباراتك القادمة.\nعلى بُعد تمريرة.';

  @override
  String get glassIntroSubtitle =>
      'اختر ملعبك. واجمع أصحابك.\nخلّوا الليلة ليلة مباراة.';

  @override
  String get glassSwipe => 'اسحب للأعلى للدخول';

  @override
  String get glassTap => 'أو اضغط للبدء';

  @override
  String get glassMeet => 'تعرّف على ساحة.';

  @override
  String get glassMeetSubtitle =>
      'المباراة الحلوة تبدأ بملعب مناسب.\nاكتشف ملعبك.';

  @override
  String get glassMoveBubble =>
      'حرّك الفقاعة بالسحب أو باستخدام مفاتيح الأسهم.';
}

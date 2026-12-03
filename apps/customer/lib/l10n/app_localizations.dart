import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
    Locale('tr'),
  ];

  /// No description provided for @title.
  ///
  /// In en, this message translates to:
  /// **'SAHA customer app'**
  String get title;

  /// No description provided for @foundation.
  ///
  /// In en, this message translates to:
  /// **'Project foundation is ready.'**
  String get foundation;

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'Field discovery will be available after secure onboarding is implemented.'**
  String get noData;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get theme;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @authConfigurationMissing.
  ///
  /// In en, this message translates to:
  /// **'Sign-in is temporarily unavailable. You can still browse as a guest.'**
  String get authConfigurationMissing;

  /// No description provided for @authTemporarilyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign-in is temporarily unavailable. You can still browse as a guest.'**
  String get authTemporarilyUnavailable;

  /// No description provided for @accountCreationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account creation is not available yet. You can still browse as a guest.'**
  String get accountCreationUnavailable;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullName;

  /// No description provided for @termsAndPrivacy.
  ///
  /// In en, this message translates to:
  /// **'By continuing, you agree to our Terms and Privacy Policy.'**
  String get termsAndPrivacy;

  /// No description provided for @customerSignIn.
  ///
  /// In en, this message translates to:
  /// **'Browse fields without signing in. Sign in with email or a linked account to book.'**
  String get customerSignIn;

  /// No description provided for @phoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get phoneNumber;

  /// No description provided for @otpCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get otpCode;

  /// No description provided for @requestOtp.
  ///
  /// In en, this message translates to:
  /// **'Send verification code'**
  String get requestOtp;

  /// No description provided for @verifyOtp.
  ///
  /// In en, this message translates to:
  /// **'Verify and continue'**
  String get verifyOtp;

  /// No description provided for @pleaseWait.
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get pleaseWait;

  /// No description provided for @phoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an Iraq (+964) or Türkiye (+90) phone number in international format.'**
  String get phoneInvalid;

  /// No description provided for @otpDeliveryConditional.
  ///
  /// In en, this message translates to:
  /// **'Request accepted. SMS delivery depends on provider configuration and country verification.'**
  String get otpDeliveryConditional;

  /// No description provided for @otpRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not request a verification code. Try again later.'**
  String get otpRequestFailed;

  /// No description provided for @otpVerificationFailed.
  ///
  /// In en, this message translates to:
  /// **'The verification code could not be verified.'**
  String get otpVerificationFailed;

  /// No description provided for @signedIn.
  ///
  /// In en, this message translates to:
  /// **'Phone verified and signed in.'**
  String get signedIn;

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {phone}'**
  String signedInAs(String phone);

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @explore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get explore;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// No description provided for @myBookings.
  ///
  /// In en, this message translates to:
  /// **'My bookings'**
  String get myBookings;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @noNotifications.
  ///
  /// In en, this message translates to:
  /// **'You’re all caught up. Booking updates will appear here.'**
  String get noNotifications;

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'Make SAHA yours'**
  String get setupTitle;

  /// No description provided for @setupBody.
  ///
  /// In en, this message translates to:
  /// **'Choose a country and city. Select All cities to see every venue in that country.'**
  String get setupBody;

  /// No description provided for @setupLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your language'**
  String get setupLanguageTitle;

  /// No description provided for @setupLanguageBody.
  ///
  /// In en, this message translates to:
  /// **'Pick the language you want to use in SAHA.'**
  String get setupLanguageBody;

  /// No description provided for @setupSystemLanguage.
  ///
  /// In en, this message translates to:
  /// **'Use your device language'**
  String get setupSystemLanguage;

  /// No description provided for @setupCountryTitle.
  ///
  /// In en, this message translates to:
  /// **'Where do you want to play?'**
  String get setupCountryTitle;

  /// No description provided for @setupCountryBody.
  ///
  /// In en, this message translates to:
  /// **'Your country sets the cities, fields, and prices you see.'**
  String get setupCountryBody;

  /// No description provided for @setupCityTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your city'**
  String get setupCityTitle;

  /// No description provided for @setupCityBody.
  ///
  /// In en, this message translates to:
  /// **'Pick one city, or see fields across the whole country.'**
  String get setupCityBody;

  /// No description provided for @setupNameBody.
  ///
  /// In en, this message translates to:
  /// **'This name will appear on your SAHA profile.'**
  String get setupNameBody;

  /// No description provided for @setupCompleteTitle.
  ///
  /// In en, this message translates to:
  /// **'You’re all set!'**
  String get setupCompleteTitle;

  /// No description provided for @setupCompleteBody.
  ///
  /// In en, this message translates to:
  /// **'Your SAHA is ready. You can change your country and city any time.'**
  String get setupCompleteBody;

  /// No description provided for @setupStart.
  ///
  /// In en, this message translates to:
  /// **'Start exploring'**
  String get setupStart;

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @recommendedFields.
  ///
  /// In en, this message translates to:
  /// **'Recommended fields'**
  String get recommendedFields;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @filters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filters;

  /// No description provided for @changeLocation.
  ///
  /// In en, this message translates to:
  /// **'Change location'**
  String get changeLocation;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to SAHA'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Find a football field, choose a time, and bring your team.'**
  String get welcomeBody;

  /// No description provided for @authHeadline.
  ///
  /// In en, this message translates to:
  /// **'Let’s get you on the pitch.'**
  String get authHeadline;

  /// No description provided for @authSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in or create an account to book.'**
  String get authSubtitle;

  /// No description provided for @orLabel.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orLabel;

  /// No description provided for @continueWithEmail.
  ///
  /// In en, this message translates to:
  /// **'Continue with email'**
  String get continueWithEmail;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @continueWithApple.
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get continueWithApple;

  /// No description provided for @socialSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not sign in. Check the provider setup and try again.'**
  String get socialSignInFailed;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @reviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get reviews;

  /// No description provided for @mapUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Map unavailable'**
  String get mapUnavailable;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfile;

  /// No description provided for @support.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get support;

  /// No description provided for @privacyAndTerms.
  ///
  /// In en, this message translates to:
  /// **'Privacy and terms'**
  String get privacyAndTerms;

  /// No description provided for @reviewsAfterGame.
  ///
  /// In en, this message translates to:
  /// **'Your reviews will appear here after a completed game.'**
  String get reviewsAfterGame;

  /// No description provided for @profileFeatureComingSoon.
  ///
  /// In en, this message translates to:
  /// **'This section will be available soon.'**
  String get profileFeatureComingSoon;

  /// No description provided for @authSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'You’re in!'**
  String get authSuccessTitle;

  /// No description provided for @nameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your name to create an account.'**
  String get nameRequired;

  /// No description provided for @profileNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a name between 2 and 80 characters.'**
  String get profileNameInvalid;

  /// No description provided for @profileNameSaveError.
  ///
  /// In en, this message translates to:
  /// **'Your name could not be saved. Check your connection and try again.'**
  String get profileNameSaveError;

  /// No description provided for @profileNameSaved.
  ///
  /// In en, this message translates to:
  /// **'Your name was updated.'**
  String get profileNameSaved;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @checkEmailToFinish.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready. Check your email to finish signing in.'**
  String get checkEmailToFinish;

  /// No description provided for @otpTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the code'**
  String get otpTitle;

  /// No description provided for @otpSentTo.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to {phone}.'**
  String otpSentTo(String phone);

  /// No description provided for @otpDigitLabel.
  ///
  /// In en, this message translates to:
  /// **'Digit {digit}'**
  String otpDigitLabel(int digit);

  /// No description provided for @resendOtp.
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get resendOtp;

  /// No description provided for @resendOtpIn.
  ///
  /// In en, this message translates to:
  /// **'Send a new code in {seconds}s'**
  String resendOtpIn(int seconds);

  /// No description provided for @otpSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'You’re verified!'**
  String get otpSuccessTitle;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @continueWithPhone.
  ///
  /// In en, this message translates to:
  /// **'Continue with phone'**
  String get continueWithPhone;

  /// No description provided for @browseAsGuest.
  ///
  /// In en, this message translates to:
  /// **'Browse as guest'**
  String get browseAsGuest;

  /// No description provided for @countryCode.
  ///
  /// In en, this message translates to:
  /// **'Country code'**
  String get countryCode;

  /// No description provided for @phoneAuthUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Phone verification is not available yet. You can browse fields as a guest.'**
  String get phoneAuthUnavailable;

  /// No description provided for @emailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get emailAddress;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @orContinueWithEmail.
  ///
  /// In en, this message translates to:
  /// **'or sign in with email'**
  String get orContinueWithEmail;

  /// No description provided for @signInWithEmail.
  ///
  /// In en, this message translates to:
  /// **'Sign in with email'**
  String get signInWithEmail;

  /// No description provided for @emailCredentialsRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address and password.'**
  String get emailCredentialsRequired;

  /// No description provided for @emailSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not sign in. Check your details and try again.'**
  String get emailSignInFailed;

  /// No description provided for @emailSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {identity}'**
  String emailSignedInAs(String identity);

  /// No description provided for @phoneVerificationStillRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in before completing a booking.'**
  String get phoneVerificationStillRequired;

  /// No description provided for @heroTitle.
  ///
  /// In en, this message translates to:
  /// **'Your field awaits.'**
  String get heroTitle;

  /// No description provided for @heroBody.
  ///
  /// In en, this message translates to:
  /// **'Find a field. Pick a time.'**
  String get heroBody;

  /// No description provided for @browseFields.
  ///
  /// In en, this message translates to:
  /// **'Browse fields'**
  String get browseFields;

  /// No description provided for @searchFields.
  ///
  /// In en, this message translates to:
  /// **'Search fields'**
  String get searchFields;

  /// No description provided for @allCities.
  ///
  /// In en, this message translates to:
  /// **'All cities'**
  String get allCities;

  /// No description provided for @iraq.
  ///
  /// In en, this message translates to:
  /// **'Iraq'**
  String get iraq;

  /// No description provided for @turkiye.
  ///
  /// In en, this message translates to:
  /// **'Türkiye'**
  String get turkiye;

  /// No description provided for @market.
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get market;

  /// No description provided for @city.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get city;

  /// No description provided for @fieldsForYou.
  ///
  /// In en, this message translates to:
  /// **'Find your field'**
  String get fieldsForYou;

  /// No description provided for @homeGreetingGuest.
  ///
  /// In en, this message translates to:
  /// **'Hi there'**
  String get homeGreetingGuest;

  /// No description provided for @homeGreetingNamed.
  ///
  /// In en, this message translates to:
  /// **'Hi, {name}'**
  String homeGreetingNamed(String name);

  /// No description provided for @baghdad.
  ///
  /// In en, this message translates to:
  /// **'Baghdad'**
  String get baghdad;

  /// No description provided for @istanbul.
  ///
  /// In en, this message translates to:
  /// **'Istanbul'**
  String get istanbul;

  /// No description provided for @chooseCity.
  ///
  /// In en, this message translates to:
  /// **'Choose your city'**
  String get chooseCity;

  /// No description provided for @cityListEmpty.
  ///
  /// In en, this message translates to:
  /// **'City choices will appear here when available.'**
  String get cityListEmpty;

  /// No description provided for @searchCity.
  ///
  /// In en, this message translates to:
  /// **'Search city'**
  String get searchCity;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// No description provided for @pricesIqd.
  ///
  /// In en, this message translates to:
  /// **'Prices in Iraqi dinar · IQD'**
  String get pricesIqd;

  /// No description provided for @pricesTry.
  ///
  /// In en, this message translates to:
  /// **'Prices in Turkish lira · TRY'**
  String get pricesTry;

  /// No description provided for @profileGuestTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome, guest'**
  String get profileGuestTitle;

  /// No description provided for @profileGuestBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in to keep your bookings and updates together.'**
  String get profileGuestBody;

  /// No description provided for @profilePicture.
  ///
  /// In en, this message translates to:
  /// **'Profile picture'**
  String get profilePicture;

  /// No description provided for @chooseAvatar.
  ///
  /// In en, this message translates to:
  /// **'Choose an avatar'**
  String get chooseAvatar;

  /// No description provided for @chooseAvatarDescription.
  ///
  /// In en, this message translates to:
  /// **'Pick an avatar to represent your profile.'**
  String get chooseAvatarDescription;

  /// No description provided for @avatarPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get avatarPreview;

  /// No description provided for @avatarLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your saved avatar…'**
  String get avatarLoading;

  /// No description provided for @avatarLoadError.
  ///
  /// In en, this message translates to:
  /// **'Your saved avatar could not be loaded. You can still choose one.'**
  String get avatarLoadError;

  /// No description provided for @avatarSaveError.
  ///
  /// In en, this message translates to:
  /// **'Your avatar could not be saved. Check your connection and try again.'**
  String get avatarSaveError;

  /// No description provided for @saveAvatar.
  ///
  /// In en, this message translates to:
  /// **'Save avatar'**
  String get saveAvatar;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @splashTagline.
  ///
  /// In en, this message translates to:
  /// **'Find your field. Play your way.'**
  String get splashTagline;

  /// No description provided for @noFields.
  ///
  /// In en, this message translates to:
  /// **'No published fields match these filters yet. Try another city or country.'**
  String get noFields;

  /// No description provided for @noFieldsTitle.
  ///
  /// In en, this message translates to:
  /// **'No fields here yet'**
  String get noFieldsTitle;

  /// No description provided for @noFieldsHelp.
  ///
  /// In en, this message translates to:
  /// **'Try another city. New fields are coming soon.'**
  String get noFieldsHelp;

  /// No description provided for @loadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load data. Check your connection and try again.'**
  String get loadFailed;

  /// No description provided for @bookingHoldRestriction.
  ///
  /// In en, this message translates to:
  /// **'This booking was blocked because 3 of your booking holds expired in the last 24 hours.'**
  String get bookingHoldRestriction;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @noReviews.
  ///
  /// In en, this message translates to:
  /// **'No verified reviews yet'**
  String get noReviews;

  /// No description provided for @priceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Price not configured'**
  String get priceUnavailable;

  /// No description provided for @perHour.
  ///
  /// In en, this message translates to:
  /// **'per hour'**
  String get perHour;

  /// No description provided for @details.
  ///
  /// In en, this message translates to:
  /// **'Field details'**
  String get details;

  /// No description provided for @bookNow.
  ///
  /// In en, this message translates to:
  /// **'Book now'**
  String get bookNow;

  /// No description provided for @bookNowLabel.
  ///
  /// In en, this message translates to:
  /// **'Book now'**
  String get bookNowLabel;

  /// No description provided for @seeAvailableTimes.
  ///
  /// In en, this message translates to:
  /// **'See available times'**
  String get seeAvailableTimes;

  /// No description provided for @aboutVenue.
  ///
  /// In en, this message translates to:
  /// **'About this venue'**
  String get aboutVenue;

  /// No description provided for @readMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get readMore;

  /// No description provided for @readLess.
  ///
  /// In en, this message translates to:
  /// **'Read less'**
  String get readLess;

  /// No description provided for @chooseTime.
  ///
  /// In en, this message translates to:
  /// **'Choose a time'**
  String get chooseTime;

  /// No description provided for @openInMaps.
  ///
  /// In en, this message translates to:
  /// **'Open in Maps'**
  String get openInMaps;

  /// No description provided for @timesError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load times. Check your connection.'**
  String get timesError;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @noSlotsDay.
  ///
  /// In en, this message translates to:
  /// **'No times left on this day'**
  String get noSlotsDay;

  /// No description provided for @facilityScoreboard.
  ///
  /// In en, this message translates to:
  /// **'Scoreboard'**
  String get facilityScoreboard;

  /// No description provided for @facilitySpectators.
  ///
  /// In en, this message translates to:
  /// **'Spectator seating'**
  String get facilitySpectators;

  /// No description provided for @facilityToilets.
  ///
  /// In en, this message translates to:
  /// **'Toilets'**
  String get facilityToilets;

  /// No description provided for @slotBooked.
  ///
  /// In en, this message translates to:
  /// **'Booked'**
  String get slotBooked;

  /// No description provided for @slotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get slotAvailable;

  /// No description provided for @slotSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get slotSelected;

  /// No description provided for @timeRangeTo.
  ///
  /// In en, this message translates to:
  /// **'{date} · {start} – {end}'**
  String timeRangeTo(Object date, Object start, Object end);

  /// No description provided for @photoCounter.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total} photos'**
  String photoCounter(Object current, Object total);

  /// No description provided for @shareVenue.
  ///
  /// In en, this message translates to:
  /// **'Share venue'**
  String get shareVenue;

  /// No description provided for @parking.
  ///
  /// In en, this message translates to:
  /// **'Parking'**
  String get parking;

  /// No description provided for @lights.
  ///
  /// In en, this message translates to:
  /// **'Lights'**
  String get lights;

  /// No description provided for @facilityTurf.
  ///
  /// In en, this message translates to:
  /// **'Turf'**
  String get facilityTurf;

  /// No description provided for @facilityLights.
  ///
  /// In en, this message translates to:
  /// **'Lights'**
  String get facilityLights;

  /// No description provided for @showers.
  ///
  /// In en, this message translates to:
  /// **'Showers'**
  String get showers;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @locationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Address not provided yet'**
  String get locationUnavailable;

  /// No description provided for @features.
  ///
  /// In en, this message translates to:
  /// **'Facilities'**
  String get features;

  /// No description provided for @featuresUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Facilities not listed yet'**
  String get featuresUnavailable;

  /// No description provided for @availability.
  ///
  /// In en, this message translates to:
  /// **'Available times'**
  String get availability;

  /// No description provided for @chooseDate.
  ///
  /// In en, this message translates to:
  /// **'Choose date'**
  String get chooseDate;

  /// No description provided for @noSlots.
  ///
  /// In en, this message translates to:
  /// **'No available hours on this day. Try another date.'**
  String get noSlots;

  /// No description provided for @bookingSummary.
  ///
  /// In en, this message translates to:
  /// **'Booking summary'**
  String get bookingSummary;

  /// No description provided for @oneHour.
  ///
  /// In en, this message translates to:
  /// **'One hour'**
  String get oneHour;

  /// No description provided for @notReserved.
  ///
  /// In en, this message translates to:
  /// **'Selecting a time does not reserve it. The server must confirm a hold before the slot is yours.'**
  String get notReserved;

  /// No description provided for @deposit.
  ///
  /// In en, this message translates to:
  /// **'50% deposit'**
  String get deposit;

  /// No description provided for @fullPayment.
  ///
  /// In en, this message translates to:
  /// **'Full payment'**
  String get fullPayment;

  /// No description provided for @ownerTransfer.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer directly to the field owner'**
  String get ownerTransfer;

  /// No description provided for @checkoutBlocked.
  ///
  /// In en, this message translates to:
  /// **'Checkout is not available yet. The venue must add verified bank details and booking eligibility must be ready first.'**
  String get checkoutBlocked;

  /// No description provided for @verifyPhone.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue'**
  String get verifyPhone;

  /// No description provided for @phoneUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign in to see your bookings. You can use email, Google, or Apple.'**
  String get phoneUnavailable;

  /// No description provided for @noFavorites.
  ///
  /// In en, this message translates to:
  /// **'Save fields using the heart button. Favorites stay on this device.'**
  String get noFavorites;

  /// No description provided for @noBookings.
  ///
  /// In en, this message translates to:
  /// **'Bookings you make appear here. Their status updates after the owner reviews your receipt.'**
  String get noBookings;

  /// No description provided for @savedField.
  ///
  /// In en, this message translates to:
  /// **'Save field'**
  String get savedField;

  /// No description provided for @removeFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove favorite'**
  String get removeFavorite;

  /// No description provided for @photoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Field photo not provided'**
  String get photoUnavailable;

  /// No description provided for @paymentStatus.
  ///
  /// In en, this message translates to:
  /// **'Payment status'**
  String get paymentStatus;

  /// No description provided for @holdStatus.
  ///
  /// In en, this message translates to:
  /// **'Awaiting receipt'**
  String get holdStatus;

  /// No description provided for @reviewStatus.
  ///
  /// In en, this message translates to:
  /// **'Awaiting owner verification'**
  String get reviewStatus;

  /// No description provided for @retryStatus.
  ///
  /// In en, this message translates to:
  /// **'Replacement receipt requested'**
  String get retryStatus;

  /// No description provided for @confirmedStatus.
  ///
  /// In en, this message translates to:
  /// **'Confirmed by owner'**
  String get confirmedStatus;

  /// No description provided for @completedStatus.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completedStatus;

  /// No description provided for @expiredStatus.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get expiredStatus;

  /// No description provided for @cancelledStatus.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get cancelledStatus;

  /// No description provided for @unknownStatus.
  ///
  /// In en, this message translates to:
  /// **'Status unavailable'**
  String get unknownStatus;

  /// No description provided for @removeBooking.
  ///
  /// In en, this message translates to:
  /// **'Remove booking'**
  String get removeBooking;

  /// No description provided for @removeBookingConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this booking from your history? Booking and payment records will be kept.'**
  String get removeBookingConfirm;

  /// No description provided for @bookingRemoved.
  ///
  /// In en, this message translates to:
  /// **'Booking removed from your history.'**
  String get bookingRemoved;

  /// No description provided for @receiptBlocked.
  ///
  /// In en, this message translates to:
  /// **'Receipt upload is unavailable while secure upload scanning and checkout are not configured.'**
  String get receiptBlocked;

  /// No description provided for @paymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get paymentTitle;

  /// No description provided for @holdingTime.
  ///
  /// In en, this message translates to:
  /// **'We are holding this time for you'**
  String get holdingTime;

  /// No description provided for @howMuchPayNow.
  ///
  /// In en, this message translates to:
  /// **'How much do you want to pay now?'**
  String get howMuchPayNow;

  /// No description provided for @depositSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pay the rest at the venue'**
  String get depositSubtitle;

  /// No description provided for @fullPaymentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing left to pay'**
  String get fullPaymentSubtitle;

  /// No description provided for @sendMoneyTo.
  ///
  /// In en, this message translates to:
  /// **'Send the money to'**
  String get sendMoneyTo;

  /// No description provided for @accountHolder.
  ///
  /// In en, this message translates to:
  /// **'Account holder'**
  String get accountHolder;

  /// No description provided for @bankName.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get bankName;

  /// No description provided for @ibanLabel.
  ///
  /// In en, this message translates to:
  /// **'IBAN'**
  String get ibanLabel;

  /// No description provided for @amountToSend.
  ///
  /// In en, this message translates to:
  /// **'Amount to send'**
  String get amountToSend;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @transferTrust.
  ///
  /// In en, this message translates to:
  /// **'Money goes straight to the venue owner. SAHA never holds it. Send the exact amount, then keep your receipt.'**
  String get transferTrust;

  /// No description provided for @ownerBankMissing.
  ///
  /// In en, this message translates to:
  /// **'The owner has not added bank details yet.'**
  String get ownerBankMissing;

  /// No description provided for @bookingEligibilityMissing.
  ///
  /// In en, this message translates to:
  /// **'Booking is not available for this field yet.'**
  String get bookingEligibilityMissing;

  /// No description provided for @paySent.
  ///
  /// In en, this message translates to:
  /// **'I have sent the money'**
  String get paySent;

  /// No description provided for @uploadReceiptTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload your receipt'**
  String get uploadReceiptTitle;

  /// No description provided for @transferConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Add a screenshot, photo or PDF of the transfer confirmation.'**
  String get transferConfirmation;

  /// No description provided for @choosePhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get choosePhoto;

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @sendReceipt.
  ///
  /// In en, this message translates to:
  /// **'Send receipt'**
  String get sendReceipt;

  /// No description provided for @uploadHint.
  ///
  /// In en, this message translates to:
  /// **'Add a screenshot, photo or PDF of the transfer confirmation.'**
  String get uploadHint;

  /// No description provided for @dropTitle.
  ///
  /// In en, this message translates to:
  /// **'Drop your receipt here'**
  String get dropTitle;

  /// No description provided for @dropHelp.
  ///
  /// In en, this message translates to:
  /// **'or tap to choose · photo or PDF · up to 10 MB'**
  String get dropHelp;

  /// No description provided for @dropRelease.
  ///
  /// In en, this message translates to:
  /// **'Release to attach'**
  String get dropRelease;

  /// No description provided for @changeFile.
  ///
  /// In en, this message translates to:
  /// **'Change file'**
  String get changeFile;

  /// No description provided for @removeFile.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeFile;

  /// No description provided for @sending.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get sending;

  /// No description provided for @errorFileType.
  ///
  /// In en, this message translates to:
  /// **'Use a photo (JPG, PNG, HEIC) or a PDF.'**
  String get errorFileType;

  /// No description provided for @errorFileSize.
  ///
  /// In en, this message translates to:
  /// **'This file is over 10 MB.'**
  String get errorFileSize;

  /// No description provided for @sheetPhotoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Photo library'**
  String get sheetPhotoLibrary;

  /// No description provided for @sheetCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get sheetCamera;

  /// No description provided for @sheetFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get sheetFiles;

  /// No description provided for @chooseFileFirst.
  ///
  /// In en, this message translates to:
  /// **'Choose a file first'**
  String get chooseFileFirst;

  /// No description provided for @receiptFileAccessibility.
  ///
  /// In en, this message translates to:
  /// **'Choose a receipt file, photo or PDF, up to 10 MB'**
  String get receiptFileAccessibility;

  /// No description provided for @receiptUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the receipt. Try again.'**
  String get receiptUploadFailed;

  /// No description provided for @receiptScanBlocked.
  ///
  /// In en, this message translates to:
  /// **'This receipt image was blocked by the security scan. Choose a different image.'**
  String get receiptScanBlocked;

  /// No description provided for @receiptScanUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The receipt could not be scanned, so it was not submitted. Try again later.'**
  String get receiptScanUnavailable;

  /// No description provided for @waitingOwner.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the owner'**
  String get waitingOwner;

  /// No description provided for @waitingOwnerBody.
  ///
  /// In en, this message translates to:
  /// **'The owner is checking your receipt. Your booking is confirmed once they accept it.'**
  String get waitingOwnerBody;

  /// No description provided for @receiptSent.
  ///
  /// In en, this message translates to:
  /// **'Receipt sent'**
  String get receiptSent;

  /// No description provided for @ownerVerifying.
  ///
  /// In en, this message translates to:
  /// **'Owner is verifying'**
  String get ownerVerifying;

  /// No description provided for @bookingConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Booking confirmed'**
  String get bookingConfirmed;

  /// No description provided for @confirmedBody.
  ///
  /// In en, this message translates to:
  /// **'Your time is yours. See you on the pitch.'**
  String get confirmedBody;

  /// No description provided for @timeRanOut.
  ///
  /// In en, this message translates to:
  /// **'Time ran out'**
  String get timeRanOut;

  /// No description provided for @timeRanOutBody.
  ///
  /// In en, this message translates to:
  /// **'We released this time so others can book it.'**
  String get timeRanOutBody;

  /// No description provided for @chooseAnotherTime.
  ///
  /// In en, this message translates to:
  /// **'Choose another time'**
  String get chooseAnotherTime;

  /// No description provided for @receiptRejected.
  ///
  /// In en, this message translates to:
  /// **'Receipt not accepted'**
  String get receiptRejected;

  /// No description provided for @receiptRejectedBody.
  ///
  /// In en, this message translates to:
  /// **'The owner could not verify this transfer. Upload a new receipt to keep your booking.'**
  String get receiptRejectedBody;

  /// No description provided for @uploadNewReceipt.
  ///
  /// In en, this message translates to:
  /// **'Upload a new receipt'**
  String get uploadNewReceipt;

  /// No description provided for @ownerReason.
  ///
  /// In en, this message translates to:
  /// **'Owner\'s note'**
  String get ownerReason;

  /// No description provided for @paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get paid;

  /// No description provided for @leftToPay.
  ///
  /// In en, this message translates to:
  /// **'Left to pay at the venue'**
  String get leftToPay;

  /// No description provided for @freeCancellation.
  ///
  /// In en, this message translates to:
  /// **'Free cancellation up to 3 hours before.'**
  String get freeCancellation;

  /// No description provided for @viewBookings.
  ///
  /// In en, this message translates to:
  /// **'View my bookings'**
  String get viewBookings;

  /// No description provided for @dateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get dateLabel;

  /// No description provided for @timeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get timeLabel;

  /// No description provided for @bookingNo.
  ///
  /// In en, this message translates to:
  /// **'Booking no.'**
  String get bookingNo;

  /// No description provided for @paidBy.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get paidBy;

  /// No description provided for @bankTransfer.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer'**
  String get bankTransfer;

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// No description provided for @ownerConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Owner confirmed'**
  String get ownerConfirmed;

  /// No description provided for @totalPaid.
  ///
  /// In en, this message translates to:
  /// **'Total paid'**
  String get totalPaid;

  /// No description provided for @printAgain.
  ///
  /// In en, this message translates to:
  /// **'Print again'**
  String get printAgain;

  /// No description provided for @receiptItem.
  ///
  /// In en, this message translates to:
  /// **'1 hour · {pitchSize} pitch'**
  String receiptItem(String pitchSize);

  /// No description provided for @photoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Photo library'**
  String get photoLibrary;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @receiptBackConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave this screen? The selected receipt will be cleared.'**
  String get receiptBackConfirm;

  /// No description provided for @signInToBook.
  ///
  /// In en, this message translates to:
  /// **'Sign in with email or a linked account to book.'**
  String get signInToBook;

  /// No description provided for @availableOnly.
  ///
  /// In en, this message translates to:
  /// **'Configured prices only'**
  String get availableOnly;

  /// No description provided for @receivingDetails.
  ///
  /// In en, this message translates to:
  /// **'Owner receiving details are not configured. Do not transfer money yet.'**
  String get receivingDetails;

  /// No description provided for @login_headline.
  ///
  /// In en, this message translates to:
  /// **'Book your pitch in seconds'**
  String get login_headline;

  /// No description provided for @login_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Find a field near you and play tonight.'**
  String get login_subtitle;

  /// No description provided for @continue_phone.
  ///
  /// In en, this message translates to:
  /// **'Continue with phone'**
  String get continue_phone;

  /// No description provided for @continue_apple.
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get continue_apple;

  /// No description provided for @continue_google.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continue_google;

  /// No description provided for @continue_email.
  ///
  /// In en, this message translates to:
  /// **'Continue with email'**
  String get continue_email;

  /// No description provided for @browse_guest.
  ///
  /// In en, this message translates to:
  /// **'Browse as guest'**
  String get browse_guest;

  /// No description provided for @terms_line.
  ///
  /// In en, this message translates to:
  /// **'By continuing you agree to our {terms} and {privacy}.'**
  String terms_line(String terms, String privacy);

  /// No description provided for @terms_label.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get terms_label;

  /// No description provided for @privacy_label.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get privacy_label;

  /// No description provided for @your_number.
  ///
  /// In en, this message translates to:
  /// **'Your number'**
  String get your_number;

  /// No description provided for @your_email.
  ///
  /// In en, this message translates to:
  /// **'Your email'**
  String get your_email;

  /// No description provided for @forgot_password.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgot_password;

  /// No description provided for @first_name_prompt.
  ///
  /// In en, this message translates to:
  /// **'What should we call you?'**
  String get first_name_prompt;

  /// No description provided for @first_name.
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get first_name;

  /// No description provided for @show_password.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get show_password;

  /// No description provided for @hide_password.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hide_password;

  /// No description provided for @bookingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Bookings'**
  String get bookingsTitle;

  /// No description provided for @bookingUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get bookingUpcoming;

  /// No description provided for @bookingPast.
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get bookingPast;

  /// No description provided for @bookingCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get bookingCancelled;

  /// No description provided for @bookingOwnerReviewing.
  ///
  /// In en, this message translates to:
  /// **'Owner is reviewing your receipt'**
  String get bookingOwnerReviewing;

  /// No description provided for @bookingUploadReceiptStatus.
  ///
  /// In en, this message translates to:
  /// **'Upload your receipt'**
  String get bookingUploadReceiptStatus;

  /// No description provided for @bookingRetryReceiptStatus.
  ///
  /// In en, this message translates to:
  /// **'Receipt rejected. Upload a new one'**
  String get bookingRetryReceiptStatus;

  /// No description provided for @bookingStatusConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get bookingStatusConfirmed;

  /// No description provided for @bookingStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get bookingStatusCompleted;

  /// No description provided for @bookingStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get bookingStatusCancelled;

  /// No description provided for @bookingStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'Time ran out'**
  String get bookingStatusExpired;

  /// No description provided for @bookingStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get bookingStatusRejected;

  /// No description provided for @bookingStatusUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Booking status unavailable'**
  String get bookingStatusUnavailable;

  /// No description provided for @bookingVenueUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Venue unavailable'**
  String get bookingVenueUnavailable;

  /// No description provided for @bookingDateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Date unavailable'**
  String get bookingDateUnavailable;

  /// No description provided for @bookingApprovalNote.
  ///
  /// In en, this message translates to:
  /// **'Your booking is confirmed once the owner approves.'**
  String get bookingApprovalNote;

  /// No description provided for @bookingDepositLabel.
  ///
  /// In en, this message translates to:
  /// **'Deposit 50%'**
  String get bookingDepositLabel;

  /// No description provided for @bookingPaidInFull.
  ///
  /// In en, this message translates to:
  /// **'Paid in full'**
  String get bookingPaidInFull;

  /// No description provided for @bookingUploadReceipt.
  ///
  /// In en, this message translates to:
  /// **'Upload receipt'**
  String get bookingUploadReceipt;

  /// No description provided for @bookingUploadNewReceipt.
  ///
  /// In en, this message translates to:
  /// **'Upload new receipt'**
  String get bookingUploadNewReceipt;

  /// No description provided for @bookingViewReceipt.
  ///
  /// In en, this message translates to:
  /// **'View receipt'**
  String get bookingViewReceipt;

  /// No description provided for @bookingDirections.
  ///
  /// In en, this message translates to:
  /// **'Directions'**
  String get bookingDirections;

  /// No description provided for @bookingPaidLabel.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get bookingPaidLabel;

  /// No description provided for @bookingBookAgain.
  ///
  /// In en, this message translates to:
  /// **'Book again'**
  String get bookingBookAgain;

  /// No description provided for @bookingReceipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get bookingReceipt;

  /// No description provided for @bookingTimeLeft.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m left'**
  String bookingTimeLeft(String hours, String minutes);

  /// No description provided for @noUpcomingBookings.
  ///
  /// In en, this message translates to:
  /// **'No upcoming bookings'**
  String get noUpcomingBookings;

  /// No description provided for @noUpcomingBookingsBody.
  ///
  /// In en, this message translates to:
  /// **'Find a pitch and book it in seconds.'**
  String get noUpcomingBookingsBody;

  /// No description provided for @noPastBookings.
  ///
  /// In en, this message translates to:
  /// **'No past bookings yet'**
  String get noPastBookings;

  /// No description provided for @noCancelledBookings.
  ///
  /// In en, this message translates to:
  /// **'No cancelled bookings'**
  String get noCancelledBookings;

  /// No description provided for @bookingsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your bookings. Try again.'**
  String get bookingsLoadError;

  /// No description provided for @bookingRemoveError.
  ///
  /// In en, this message translates to:
  /// **'Could not remove this booking. Try again.'**
  String get bookingRemoveError;

  /// No description provided for @explorePitches.
  ///
  /// In en, this message translates to:
  /// **'Explore pitches'**
  String get explorePitches;

  /// No description provided for @glassIntroEyebrow.
  ///
  /// In en, this message translates to:
  /// **'THE GAME STARTS HERE'**
  String get glassIntroEyebrow;

  /// No description provided for @glassIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Your next game.\nOne swipe away.'**
  String get glassIntroTitle;

  /// No description provided for @glassIntroSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find your pitch. Bring your people.\nMake tonight a game night.'**
  String get glassIntroSubtitle;

  /// No description provided for @glassSwipe.
  ///
  /// In en, this message translates to:
  /// **'Swipe up to enter'**
  String get glassSwipe;

  /// No description provided for @glassTap.
  ///
  /// In en, this message translates to:
  /// **'or tap to begin'**
  String get glassTap;

  /// No description provided for @glassMeet.
  ///
  /// In en, this message translates to:
  /// **'Meet SAHA.'**
  String get glassMeet;

  /// No description provided for @glassMeetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Good games start with a great pitch.\nFind yours.'**
  String get glassMeetSubtitle;

  /// No description provided for @glassMoveBubble.
  ///
  /// In en, this message translates to:
  /// **'Move the glass bubble. Drag or use the arrow keys.'**
  String get glassMoveBubble;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

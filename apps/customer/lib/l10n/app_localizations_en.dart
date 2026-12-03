// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get title => 'SAHA customer app';

  @override
  String get foundation => 'Project foundation is ready.';

  @override
  String get noData =>
      'Field discovery will be available after secure onboarding is implemented.';

  @override
  String get language => 'Language';

  @override
  String get theme => 'Appearance';

  @override
  String get system => 'System';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get authConfigurationMissing =>
      'Sign-in is temporarily unavailable. You can still browse as a guest.';

  @override
  String get authTemporarilyUnavailable =>
      'Sign-in is temporarily unavailable. You can still browse as a guest.';

  @override
  String get accountCreationUnavailable =>
      'Account creation is not available yet. You can still browse as a guest.';

  @override
  String get fullName => 'Full name';

  @override
  String get termsAndPrivacy =>
      'By continuing, you agree to our Terms and Privacy Policy.';

  @override
  String get customerSignIn =>
      'Browse fields without signing in. Sign in with email or a linked account to book.';

  @override
  String get phoneNumber => 'Phone number';

  @override
  String get otpCode => 'Verification code';

  @override
  String get requestOtp => 'Send verification code';

  @override
  String get verifyOtp => 'Verify and continue';

  @override
  String get pleaseWait => 'Please wait…';

  @override
  String get phoneInvalid =>
      'Enter an Iraq (+964) or Türkiye (+90) phone number in international format.';

  @override
  String get otpDeliveryConditional =>
      'Request accepted. SMS delivery depends on provider configuration and country verification.';

  @override
  String get otpRequestFailed =>
      'Could not request a verification code. Try again later.';

  @override
  String get otpVerificationFailed =>
      'The verification code could not be verified.';

  @override
  String get signedIn => 'Phone verified and signed in.';

  @override
  String signedInAs(String phone) {
    return 'Signed in as $phone';
  }

  @override
  String get signOut => 'Sign out';

  @override
  String get explore => 'Explore';

  @override
  String get home => 'Home';

  @override
  String get favorites => 'Favorites';

  @override
  String get myBookings => 'My bookings';

  @override
  String get profile => 'Profile';

  @override
  String get settings => 'Settings';

  @override
  String get notifications => 'Notifications';

  @override
  String get noNotifications =>
      'You’re all caught up. Booking updates will appear here.';

  @override
  String get setupTitle => 'Make SAHA yours';

  @override
  String get setupBody =>
      'Choose a country and city. Select All cities to see every venue in that country.';

  @override
  String get setupLanguageTitle => 'Choose your language';

  @override
  String get setupLanguageBody => 'Pick the language you want to use in SAHA.';

  @override
  String get setupSystemLanguage => 'Use your device language';

  @override
  String get setupCountryTitle => 'Where do you want to play?';

  @override
  String get setupCountryBody =>
      'Your country sets the cities, fields, and prices you see.';

  @override
  String get setupCityTitle => 'Choose your city';

  @override
  String get setupCityBody =>
      'Pick one city, or see fields across the whole country.';

  @override
  String get setupNameBody => 'This name will appear on your SAHA profile.';

  @override
  String get setupCompleteTitle => 'You’re all set!';

  @override
  String get setupCompleteBody =>
      'Your SAHA is ready. You can change your country and city any time.';

  @override
  String get setupStart => 'Start exploring';

  @override
  String get continueLabel => 'Continue';

  @override
  String get recommendedFields => 'Recommended fields';

  @override
  String get viewAll => 'View all';

  @override
  String get filters => 'Filters';

  @override
  String get changeLocation => 'Change location';

  @override
  String get welcomeTitle => 'Welcome to SAHA';

  @override
  String get welcomeBody =>
      'Find a football field, choose a time, and bring your team.';

  @override
  String get authHeadline => 'Let’s get you on the pitch.';

  @override
  String get authSubtitle => 'Sign in or create an account to book.';

  @override
  String get orLabel => 'or';

  @override
  String get continueWithEmail => 'Continue with email';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get continueWithApple => 'Continue with Apple';

  @override
  String get socialSignInFailed =>
      'Could not sign in. Check the provider setup and try again.';

  @override
  String get signIn => 'Sign in';

  @override
  String get reviews => 'Reviews';

  @override
  String get mapUnavailable => 'Map unavailable';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get support => 'Support';

  @override
  String get privacyAndTerms => 'Privacy and terms';

  @override
  String get reviewsAfterGame =>
      'Your reviews will appear here after a completed game.';

  @override
  String get profileFeatureComingSoon => 'This section will be available soon.';

  @override
  String get authSuccessTitle => 'You’re in!';

  @override
  String get nameRequired => 'Enter your name to create an account.';

  @override
  String get profileNameInvalid => 'Enter a name between 2 and 80 characters.';

  @override
  String get profileNameSaveError =>
      'Your name could not be saved. Check your connection and try again.';

  @override
  String get profileNameSaved => 'Your name was updated.';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get checkEmailToFinish =>
      'Your account is ready. Check your email to finish signing in.';

  @override
  String get otpTitle => 'Enter the code';

  @override
  String otpSentTo(String phone) {
    return 'We sent a 6-digit code to $phone.';
  }

  @override
  String otpDigitLabel(int digit) {
    return 'Digit $digit';
  }

  @override
  String get resendOtp => 'Send a new code';

  @override
  String resendOtpIn(int seconds) {
    return 'Send a new code in ${seconds}s';
  }

  @override
  String get otpSuccessTitle => 'You’re verified!';

  @override
  String get back => 'Back';

  @override
  String get continueWithPhone => 'Continue with phone';

  @override
  String get browseAsGuest => 'Browse as guest';

  @override
  String get countryCode => 'Country code';

  @override
  String get phoneAuthUnavailable =>
      'Phone verification is not available yet. You can browse fields as a guest.';

  @override
  String get emailAddress => 'Email address';

  @override
  String get password => 'Password';

  @override
  String get orContinueWithEmail => 'or sign in with email';

  @override
  String get signInWithEmail => 'Sign in with email';

  @override
  String get emailCredentialsRequired =>
      'Enter a valid email address and password.';

  @override
  String get emailSignInFailed =>
      'Could not sign in. Check your details and try again.';

  @override
  String emailSignedInAs(String identity) {
    return 'Signed in as $identity';
  }

  @override
  String get phoneVerificationStillRequired =>
      'Sign in before completing a booking.';

  @override
  String get heroTitle => 'Your field awaits.';

  @override
  String get heroBody => 'Find a field. Pick a time.';

  @override
  String get browseFields => 'Browse fields';

  @override
  String get searchFields => 'Search fields';

  @override
  String get allCities => 'All cities';

  @override
  String get iraq => 'Iraq';

  @override
  String get turkiye => 'Türkiye';

  @override
  String get market => 'Country';

  @override
  String get city => 'City';

  @override
  String get fieldsForYou => 'Find your field';

  @override
  String get homeGreetingGuest => 'Hi there';

  @override
  String homeGreetingNamed(String name) {
    return 'Hi, $name';
  }

  @override
  String get baghdad => 'Baghdad';

  @override
  String get istanbul => 'Istanbul';

  @override
  String get chooseCity => 'Choose your city';

  @override
  String get cityListEmpty => 'City choices will appear here when available.';

  @override
  String get searchCity => 'Search city';

  @override
  String get comingSoon => 'Coming soon';

  @override
  String get pricesIqd => 'Prices in Iraqi dinar · IQD';

  @override
  String get pricesTry => 'Prices in Turkish lira · TRY';

  @override
  String get profileGuestTitle => 'Welcome, guest';

  @override
  String get profileGuestBody =>
      'Sign in to keep your bookings and updates together.';

  @override
  String get profilePicture => 'Profile picture';

  @override
  String get chooseAvatar => 'Choose an avatar';

  @override
  String get chooseAvatarDescription =>
      'Pick an avatar to represent your profile.';

  @override
  String get avatarPreview => 'Preview';

  @override
  String get avatarLoading => 'Loading your saved avatar…';

  @override
  String get avatarLoadError =>
      'Your saved avatar could not be loaded. You can still choose one.';

  @override
  String get avatarSaveError =>
      'Your avatar could not be saved. Check your connection and try again.';

  @override
  String get saveAvatar => 'Save avatar';

  @override
  String get createAccount => 'Create account';

  @override
  String get splashTagline => 'Find your field. Play your way.';

  @override
  String get noFields =>
      'No published fields match these filters yet. Try another city or country.';

  @override
  String get noFieldsTitle => 'No fields here yet';

  @override
  String get noFieldsHelp => 'Try another city. New fields are coming soon.';

  @override
  String get loadFailed =>
      'Could not load data. Check your connection and try again.';

  @override
  String get bookingHoldRestriction =>
      'This booking was blocked because 3 of your booking holds expired in the last 24 hours.';

  @override
  String get retry => 'Try again';

  @override
  String get noReviews => 'No verified reviews yet';

  @override
  String get priceUnavailable => 'Price not configured';

  @override
  String get perHour => 'per hour';

  @override
  String get details => 'Field details';

  @override
  String get bookNow => 'Book now';

  @override
  String get bookNowLabel => 'Book now';

  @override
  String get seeAvailableTimes => 'See available times';

  @override
  String get aboutVenue => 'About this venue';

  @override
  String get readMore => 'Read more';

  @override
  String get readLess => 'Read less';

  @override
  String get chooseTime => 'Choose a time';

  @override
  String get openInMaps => 'Open in Maps';

  @override
  String get timesError => 'Couldn\'t load times. Check your connection.';

  @override
  String get tryAgain => 'Try again';

  @override
  String get noSlotsDay => 'No times left on this day';

  @override
  String get facilityScoreboard => 'Scoreboard';

  @override
  String get facilitySpectators => 'Spectator seating';

  @override
  String get facilityToilets => 'Toilets';

  @override
  String get slotBooked => 'Booked';

  @override
  String get slotAvailable => 'Available';

  @override
  String get slotSelected => 'Selected';

  @override
  String timeRangeTo(Object date, Object start, Object end) {
    return '$date · $start – $end';
  }

  @override
  String photoCounter(Object current, Object total) {
    return '$current of $total photos';
  }

  @override
  String get shareVenue => 'Share venue';

  @override
  String get parking => 'Parking';

  @override
  String get lights => 'Lights';

  @override
  String get facilityTurf => 'Turf';

  @override
  String get facilityLights => 'Lights';

  @override
  String get showers => 'Showers';

  @override
  String get location => 'Location';

  @override
  String get locationUnavailable => 'Address not provided yet';

  @override
  String get features => 'Facilities';

  @override
  String get featuresUnavailable => 'Facilities not listed yet';

  @override
  String get availability => 'Available times';

  @override
  String get chooseDate => 'Choose date';

  @override
  String get noSlots => 'No available hours on this day. Try another date.';

  @override
  String get bookingSummary => 'Booking summary';

  @override
  String get oneHour => 'One hour';

  @override
  String get notReserved =>
      'Selecting a time does not reserve it. The server must confirm a hold before the slot is yours.';

  @override
  String get deposit => '50% deposit';

  @override
  String get fullPayment => 'Full payment';

  @override
  String get ownerTransfer => 'Bank transfer directly to the field owner';

  @override
  String get checkoutBlocked =>
      'Checkout is not available yet. The venue must add verified bank details and booking eligibility must be ready first.';

  @override
  String get verifyPhone => 'Sign in to continue';

  @override
  String get phoneUnavailable =>
      'Sign in to see your bookings. You can use email, Google, or Apple.';

  @override
  String get noFavorites =>
      'Save fields using the heart button. Favorites stay on this device.';

  @override
  String get noBookings =>
      'Bookings you make appear here. Their status updates after the owner reviews your receipt.';

  @override
  String get savedField => 'Save field';

  @override
  String get removeFavorite => 'Remove favorite';

  @override
  String get photoUnavailable => 'Field photo not provided';

  @override
  String get paymentStatus => 'Payment status';

  @override
  String get holdStatus => 'Awaiting receipt';

  @override
  String get reviewStatus => 'Awaiting owner verification';

  @override
  String get retryStatus => 'Replacement receipt requested';

  @override
  String get confirmedStatus => 'Confirmed by owner';

  @override
  String get completedStatus => 'Completed';

  @override
  String get expiredStatus => 'Expired';

  @override
  String get cancelledStatus => 'Cancelled';

  @override
  String get unknownStatus => 'Status unavailable';

  @override
  String get removeBooking => 'Remove booking';

  @override
  String get removeBookingConfirm =>
      'Remove this booking from your history? Booking and payment records will be kept.';

  @override
  String get bookingRemoved => 'Booking removed from your history.';

  @override
  String get receiptBlocked =>
      'Receipt upload is unavailable while secure upload scanning and checkout are not configured.';

  @override
  String get paymentTitle => 'Payment';

  @override
  String get holdingTime => 'We are holding this time for you';

  @override
  String get howMuchPayNow => 'How much do you want to pay now?';

  @override
  String get depositSubtitle => 'Pay the rest at the venue';

  @override
  String get fullPaymentSubtitle => 'Nothing left to pay';

  @override
  String get sendMoneyTo => 'Send the money to';

  @override
  String get accountHolder => 'Account holder';

  @override
  String get bankName => 'Bank';

  @override
  String get ibanLabel => 'IBAN';

  @override
  String get amountToSend => 'Amount to send';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get transferTrust =>
      'Money goes straight to the venue owner. SAHA never holds it. Send the exact amount, then keep your receipt.';

  @override
  String get ownerBankMissing => 'The owner has not added bank details yet.';

  @override
  String get bookingEligibilityMissing =>
      'Booking is not available for this field yet.';

  @override
  String get paySent => 'I have sent the money';

  @override
  String get uploadReceiptTitle => 'Upload your receipt';

  @override
  String get transferConfirmation =>
      'Add a screenshot, photo or PDF of the transfer confirmation.';

  @override
  String get choosePhoto => 'Choose a photo';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get sendReceipt => 'Send receipt';

  @override
  String get uploadHint =>
      'Add a screenshot, photo or PDF of the transfer confirmation.';

  @override
  String get dropTitle => 'Drop your receipt here';

  @override
  String get dropHelp => 'or tap to choose · photo or PDF · up to 10 MB';

  @override
  String get dropRelease => 'Release to attach';

  @override
  String get changeFile => 'Change file';

  @override
  String get removeFile => 'Remove';

  @override
  String get sending => 'Sending…';

  @override
  String get errorFileType => 'Use a photo (JPG, PNG, HEIC) or a PDF.';

  @override
  String get errorFileSize => 'This file is over 10 MB.';

  @override
  String get sheetPhotoLibrary => 'Photo library';

  @override
  String get sheetCamera => 'Camera';

  @override
  String get sheetFiles => 'Files';

  @override
  String get chooseFileFirst => 'Choose a file first';

  @override
  String get receiptFileAccessibility =>
      'Choose a receipt file, photo or PDF, up to 10 MB';

  @override
  String get receiptUploadFailed => 'Could not send the receipt. Try again.';

  @override
  String get receiptScanBlocked =>
      'This receipt image was blocked by the security scan. Choose a different image.';

  @override
  String get receiptScanUnavailable =>
      'The receipt could not be scanned, so it was not submitted. Try again later.';

  @override
  String get waitingOwner => 'Waiting for the owner';

  @override
  String get waitingOwnerBody =>
      'The owner is checking your receipt. Your booking is confirmed once they accept it.';

  @override
  String get receiptSent => 'Receipt sent';

  @override
  String get ownerVerifying => 'Owner is verifying';

  @override
  String get bookingConfirmed => 'Booking confirmed';

  @override
  String get confirmedBody => 'Your time is yours. See you on the pitch.';

  @override
  String get timeRanOut => 'Time ran out';

  @override
  String get timeRanOutBody => 'We released this time so others can book it.';

  @override
  String get chooseAnotherTime => 'Choose another time';

  @override
  String get receiptRejected => 'Receipt not accepted';

  @override
  String get receiptRejectedBody =>
      'The owner could not verify this transfer. Upload a new receipt to keep your booking.';

  @override
  String get uploadNewReceipt => 'Upload a new receipt';

  @override
  String get ownerReason => 'Owner\'s note';

  @override
  String get paid => 'Paid';

  @override
  String get leftToPay => 'Left to pay at the venue';

  @override
  String get freeCancellation => 'Free cancellation up to 3 hours before.';

  @override
  String get viewBookings => 'View my bookings';

  @override
  String get dateLabel => 'Date';

  @override
  String get timeLabel => 'Time';

  @override
  String get bookingNo => 'Booking no.';

  @override
  String get paidBy => 'Paid by';

  @override
  String get bankTransfer => 'Bank transfer';

  @override
  String get statusLabel => 'Status';

  @override
  String get ownerConfirmed => 'Owner confirmed';

  @override
  String get totalPaid => 'Total paid';

  @override
  String get printAgain => 'Print again';

  @override
  String receiptItem(String pitchSize) {
    return '1 hour · $pitchSize pitch';
  }

  @override
  String get photoLibrary => 'Photo library';

  @override
  String get camera => 'Camera';

  @override
  String get receiptBackConfirm =>
      'Leave this screen? The selected receipt will be cleared.';

  @override
  String get signInToBook => 'Sign in with email or a linked account to book.';

  @override
  String get availableOnly => 'Configured prices only';

  @override
  String get receivingDetails =>
      'Owner receiving details are not configured. Do not transfer money yet.';

  @override
  String get login_headline => 'Book your pitch in seconds';

  @override
  String get login_subtitle => 'Find a field near you and play tonight.';

  @override
  String get continue_phone => 'Continue with phone';

  @override
  String get continue_apple => 'Continue with Apple';

  @override
  String get continue_google => 'Continue with Google';

  @override
  String get continue_email => 'Continue with email';

  @override
  String get browse_guest => 'Browse as guest';

  @override
  String terms_line(String terms, String privacy) {
    return 'By continuing you agree to our $terms and $privacy.';
  }

  @override
  String get terms_label => 'Terms';

  @override
  String get privacy_label => 'Privacy Policy';

  @override
  String get your_number => 'Your number';

  @override
  String get your_email => 'Your email';

  @override
  String get forgot_password => 'Forgot password?';

  @override
  String get first_name_prompt => 'What should we call you?';

  @override
  String get first_name => 'First name';

  @override
  String get show_password => 'Show password';

  @override
  String get hide_password => 'Hide password';

  @override
  String get bookingsTitle => 'Bookings';

  @override
  String get bookingUpcoming => 'Upcoming';

  @override
  String get bookingPast => 'Past';

  @override
  String get bookingCancelled => 'Cancelled';

  @override
  String get bookingOwnerReviewing => 'Owner is reviewing your receipt';

  @override
  String get bookingUploadReceiptStatus => 'Upload your receipt';

  @override
  String get bookingRetryReceiptStatus => 'Receipt rejected. Upload a new one';

  @override
  String get bookingStatusConfirmed => 'Confirmed';

  @override
  String get bookingStatusCompleted => 'Completed';

  @override
  String get bookingStatusCancelled => 'Cancelled';

  @override
  String get bookingStatusExpired => 'Time ran out';

  @override
  String get bookingStatusRejected => 'Rejected';

  @override
  String get bookingStatusUnavailable => 'Booking status unavailable';

  @override
  String get bookingVenueUnavailable => 'Venue unavailable';

  @override
  String get bookingDateUnavailable => 'Date unavailable';

  @override
  String get bookingApprovalNote =>
      'Your booking is confirmed once the owner approves.';

  @override
  String get bookingDepositLabel => 'Deposit 50%';

  @override
  String get bookingPaidInFull => 'Paid in full';

  @override
  String get bookingUploadReceipt => 'Upload receipt';

  @override
  String get bookingUploadNewReceipt => 'Upload new receipt';

  @override
  String get bookingViewReceipt => 'View receipt';

  @override
  String get bookingDirections => 'Directions';

  @override
  String get bookingPaidLabel => 'Paid';

  @override
  String get bookingBookAgain => 'Book again';

  @override
  String get bookingReceipt => 'Receipt';

  @override
  String bookingTimeLeft(String hours, String minutes) {
    return '${hours}h ${minutes}m left';
  }

  @override
  String get noUpcomingBookings => 'No upcoming bookings';

  @override
  String get noUpcomingBookingsBody => 'Find a pitch and book it in seconds.';

  @override
  String get noPastBookings => 'No past bookings yet';

  @override
  String get noCancelledBookings => 'No cancelled bookings';

  @override
  String get bookingsLoadError => 'Couldn\'t load your bookings. Try again.';

  @override
  String get bookingRemoveError => 'Could not remove this booking. Try again.';

  @override
  String get explorePitches => 'Explore pitches';

  @override
  String get glassIntroEyebrow => 'THE GAME STARTS HERE';

  @override
  String get glassIntroTitle => 'Your next game.\nOne swipe away.';

  @override
  String get glassIntroSubtitle =>
      'Find your pitch. Bring your people.\nMake tonight a game night.';

  @override
  String get glassSwipe => 'Swipe up to enter';

  @override
  String get glassTap => 'or tap to begin';

  @override
  String get glassMeet => 'Meet SAHA.';

  @override
  String get glassMeetSubtitle =>
      'Good games start with a great pitch.\nFind yours.';

  @override
  String get glassMoveBubble =>
      'Move the glass bubble. Drag or use the arrow keys.';
}

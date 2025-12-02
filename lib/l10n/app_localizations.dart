import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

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
    Locale('en'),
    Locale('ru')
  ];

  /// The main title of the application
  ///
  /// In en, this message translates to:
  /// **'Pixelka AI'**
  String get appTitle;

  /// Date separator text for today
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// Date separator text for yesterday
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// Title for the chat drawer header
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get chats;

  /// Button text to create a new chat
  ///
  /// In en, this message translates to:
  /// **'New Chat'**
  String get newChat;

  /// Title for the delete chat confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Delete chat?'**
  String get deleteChatTitle;

  /// Content for the delete chat confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'This action cannot be undone.'**
  String get deleteChatContent;

  /// Button text for canceling an action
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Button text for confirming deletion
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Hint text in the chat input field
  ///
  /// In en, this message translates to:
  /// **'Ask me anything...'**
  String get askMeAnything;

  /// Snackbar message when a voice recording is too short
  ///
  /// In en, this message translates to:
  /// **'Recording is too short'**
  String get recordingTooShort;

  /// Text shown when swiping to cancel a recording
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelRecording;

  /// Hint text for canceling a voice recording
  ///
  /// In en, this message translates to:
  /// **'  <  Swipe to cancel'**
  String get swipeToCancel;

  /// App bar title for the profile page
  ///
  /// In en, this message translates to:
  /// **'Profile and Sync'**
  String get profileTitle;

  /// Tooltip for the refresh button on profile page
  ///
  /// In en, this message translates to:
  /// **'Refresh data'**
  String get refreshData;

  /// Snackbar message when refreshing data
  ///
  /// In en, this message translates to:
  /// **'Updating data...'**
  String get refreshDataMessage;

  /// Title for the App ID card
  ///
  /// In en, this message translates to:
  /// **'Your App ID'**
  String get yourAppId;

  /// Subtitle for the App ID card
  ///
  /// In en, this message translates to:
  /// **'This is your unique ID in the Pixelka system.'**
  String get yourAppIdSubtitle;

  /// Generic loading text
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// Error message when data loading fails
  ///
  /// In en, this message translates to:
  /// **'Failed to load data.'**
  String get errorLoadingData;

  /// Title for the settings card
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Title for the voice response switch
  ///
  /// In en, this message translates to:
  /// **'Voice Responses'**
  String get voiceResponses;

  /// Subtitle for the voice response switch
  ///
  /// In en, this message translates to:
  /// **'The bot will respond with voice instead of text'**
  String get voiceResponsesSubtitle;

  /// Title for the subscription card
  ///
  /// In en, this message translates to:
  /// **'Your Subscription'**
  String get yourSubscription;

  /// Label for subscription plan
  ///
  /// In en, this message translates to:
  /// **'Plan:'**
  String get plan;

  /// Label for requests used (Free plan)
  ///
  /// In en, this message translates to:
  /// **'Requests used:'**
  String get requestsUsed;

  /// Label for image generations used
  ///
  /// In en, this message translates to:
  /// **'Image generations:'**
  String get imageGenerations;

  /// Label for subscription end date
  ///
  /// In en, this message translates to:
  /// **'Active until:'**
  String get activeUntil;

  /// Button text to manage subscription
  ///
  /// In en, this message translates to:
  /// **'Manage Subscription'**
  String get manageSubscription;

  /// Button text to buy subscription
  ///
  /// In en, this message translates to:
  /// **'Buy Subscription'**
  String get buySubscription;

  /// Button text to buy a limit reset
  ///
  /// In en, this message translates to:
  /// **'Buy generation limit reset'**
  String get buyLimitReset;

  /// Button text to watch an ad for rewards (Basic plan)
  ///
  /// In en, this message translates to:
  /// **'+1 generation (Watch Ad  )'**
  String get watchAd;

  /// Button text to watch an ad for rewards (Free plan)
  ///
  /// In en, this message translates to:
  /// **'+10 requests (Watch Ad )'**
  String get watchAdFree;

  /// Title for the Telegram link card
  ///
  /// In en, this message translates to:
  /// **'Telegram Link'**
  String get telegramLink;

  /// Subtitle for the Telegram link card
  ///
  /// In en, this message translates to:
  /// **'If you missed this step on first login, you can link accounts now.'**
  String get telegramLinkSubtitle;

  /// Button text to refresh the Telegram connection code
  ///
  /// In en, this message translates to:
  /// **'Get new code'**
  String get getNewCode;

  /// Title for the referral card
  ///
  /// In en, this message translates to:
  /// **'Referral System'**
  String get referralSystem;

  /// Label for referral balance
  ///
  /// In en, this message translates to:
  /// **'Your balance:'**
  String get yourBalance;

  /// Label for the user's referral code
  ///
  /// In en, this message translates to:
  /// **'Your referral code:'**
  String get yourReferralCode;

  /// Label for the user's referral link
  ///
  /// In en, this message translates to:
  /// **'Your referral link:'**
  String get yourReferralLink;

  /// Snackbar message when text is copied
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard!'**
  String get copiedToClipboard;

  /// Title for the apply referral code section
  ///
  /// In en, this message translates to:
  /// **'Have a referral code?'**
  String get haveReferralCode;

  /// Hint text for referral code input
  ///
  /// In en, this message translates to:
  /// **'Enter friend\'s code'**
  String get enterFriendCode;

  /// Button text to apply a referral code
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// Error message if referral code is empty
  ///
  /// In en, this message translates to:
  /// **'Please enter a referral code'**
  String get pleaseEnterCode;

  /// Title for the Connect Telegram page
  ///
  /// In en, this message translates to:
  /// **'Link your account'**
  String get connectAccountTitle;

  /// Subtitle for the Connect Telegram page
  ///
  /// In en, this message translates to:
  /// **'To sync chat history, send this code to the @pixelkaai_bot in Telegram:'**
  String get connectAccountSubtitle;

  /// Snackbar message when Telegram command is copied
  ///
  /// In en, this message translates to:
  /// **'Bot command copied!'**
  String get commandCopied;

  /// Button text on Connect Telegram page
  ///
  /// In en, this message translates to:
  /// **'I sent the code, continue'**
  String get commandSentContinue;

  /// Button text to skip an action
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// Error message when an image URL is null or empty
  ///
  /// In en, this message translates to:
  /// **'Error: Image URL is missing'**
  String get errorImageURLMissing;

  /// Error message when gallery permission fails
  ///
  /// In en, this message translates to:
  /// **'Error requesting gallery access'**
  String get errorRequestAccessGallery;

  /// Error message when gallery permission is denied
  ///
  /// In en, this message translates to:
  /// **'Permission to save not granted'**
  String get permissionNotGranted;

  /// Snackbar message when image download starts
  ///
  /// In en, this message translates to:
  /// **'Downloading image...'**
  String get downloadingImage;

  /// Success message when image is saved
  ///
  /// In en, this message translates to:
  /// **'Image saved to gallery!'**
  String get imageSavedToGallery;

  /// Error message when image download fails (e.g., 404)
  ///
  /// In en, this message translates to:
  /// **'Download error'**
  String get errorDownloading;

  /// Error message when saving image to gallery fails
  ///
  /// In en, this message translates to:
  /// **'Save error'**
  String get errorSaving;

  /// Error message when a URL link is null or empty
  ///
  /// In en, this message translates to:
  /// **'Error: Link is empty'**
  String get errorLinkEmpty;

  /// Error message when url_launcher fails to open a link
  ///
  /// In en, this message translates to:
  /// **'Could not launch link'**
  String get errorCouldNotLaunchLink;

  /// Error message for a generic link opening failure
  ///
  /// In en, this message translates to:
  /// **'Error opening link'**
  String get errorOpeningLink;

  /// Tooltip for the button to open a file
  ///
  /// In en, this message translates to:
  /// **'Open file'**
  String get openFile;

  /// Title on the empty chat screen
  ///
  /// In en, this message translates to:
  /// **'Pixelka AI'**
  String get emptyChatTitle;

  /// Subtitle on the empty chat screen
  ///
  /// In en, this message translates to:
  /// **'Ask me anything to get started'**
  String get emptyChatSubtitle;

  /// Error message when microphone permission is denied
  ///
  /// In en, this message translates to:
  /// **'Microphone access not granted'**
  String get errorMicPermission;

  /// Error message when audio recorder fails to initialize
  ///
  /// In en, this message translates to:
  /// **'Error initializing recorder'**
  String get errorMicInit;

  /// Error message when audio recording fails to start
  ///
  /// In en, this message translates to:
  /// **'Error starting recording'**
  String get errorRecordingStart;

  /// Error message when the saved audio file is missing
  ///
  /// In en, this message translates to:
  /// **'Error: Recording file not found'**
  String get errorFileNotFound;

  /// Error message when stopping/saving the audio recording fails
  ///
  /// In en, this message translates to:
  /// **'Error saving recording'**
  String get errorSavingRecording;

  /// Error message when stopping the audio recorder fails
  ///
  /// In en, this message translates to:
  /// **'Error stopping recording'**
  String get errorStoppingRecording;

  /// Snackbar message while waiting for payment link
  ///
  /// In en, this message translates to:
  /// **'Processing payment, please wait...'**
  String get paymentProcessing;

  /// Snackbar message on successful payment
  ///
  /// In en, this message translates to:
  /// **'Payment successful! Subscription updated.'**
  String get paymentSuccess;

  /// Snackbar message on failed/canceled payment
  ///
  /// In en, this message translates to:
  /// **'Payment failed or was canceled.'**
  String get paymentFailed;

  /// Error message when fetching the payment URL fails
  ///
  /// In en, this message translates to:
  /// **'Failed to get payment link.'**
  String get errorPaymentLink;

  /// Title for the payment webview page
  ///
  /// In en, this message translates to:
  /// **'Subscription Payment'**
  String get paymentPageTitle;

  /// Title for the limit reset payment webview page
  ///
  /// In en, this message translates to:
  /// **'Limit Reset Payment'**
  String get resetLimitPageTitle;

  /// Snackbar message on successful limit reset payment
  ///
  /// In en, this message translates to:
  /// **'Payment successful! Limit reset.'**
  String get paymentSuccessReset;

  /// Error message when fetching the limit reset payment URL fails
  ///
  /// In en, this message translates to:
  /// **'Failed to get reset payment link.'**
  String get errorPaymentLinkReset;

  /// Snackbar message when code block is copied
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get codeCopied;

  /// Snackbar message if user tries to send while bot is typing
  ///
  /// In en, this message translates to:
  /// **'Waiting for response...'**
  String get awaitingResponse;

  /// Error message if image saving fails before upload
  ///
  /// In en, this message translates to:
  /// **'Error processing image before sending.'**
  String get errorSendImage;

  /// Error message if voice processing (STT) fails
  ///
  /// In en, this message translates to:
  /// **'Error processing voice.'**
  String get errorHandleVoice;

  /// Error message if STT is successful but AI response is missing
  ///
  /// In en, this message translates to:
  /// **'Failed to get response after speech recognition.'**
  String get errorVoiceResponse;

  /// Status indicator text when voice is being processed
  ///
  /// In en, this message translates to:
  /// **'Processing voice...'**
  String get statusProcessingVoice;

  /// Status indicator text when bot is generating an image
  ///
  /// In en, this message translates to:
  /// **'Pixelka is generating an image...'**
  String get statusGeneratingImage;

  /// Status indicator text when bot is typing
  ///
  /// In en, this message translates to:
  /// **'Pixelka is typing...'**
  String get statusTyping;

  /// Text appended to a message if TTS fails
  ///
  /// In en, this message translates to:
  /// **'\n\n*(Error: failed to load audio)*'**
  String get errorTTS;

  /// HTML version of the TTS error text
  ///
  /// In en, this message translates to:
  /// **'<p><i>(Error: failed to load audio)</i></p>'**
  String get errorTTSHtml;

  /// Error message for AI network failure
  ///
  /// In en, this message translates to:
  /// **'Network error while getting response.'**
  String get errorAINetwork;

  /// Error message when text request limit is reached
  ///
  /// In en, this message translates to:
  /// **'Request limit reached for free plan.'**
  String get errorLimitRequests;

  /// Error message when image generation limit is reached
  ///
  /// In en, this message translates to:
  /// **'Image generation limit reached for your plan.'**
  String get errorLimitImages;

  /// Error message if subscription data is null during limit check
  ///
  /// In en, this message translates to:
  /// **'Failed to check subscription limits.'**
  String get errorLimitCheckFailed;

  /// Error message if a file URL from AI is malformed
  ///
  /// In en, this message translates to:
  /// **'Error: Could not process file link.'**
  String get errorFileLink;

  /// Error message for AI Vision network failure
  ///
  /// In en, this message translates to:
  /// **'Error processing image response.'**
  String get errorImageResponse;

  /// Error message for STT network failure
  ///
  /// In en, this message translates to:
  /// **'Error recognizing speech.'**
  String get errorVoiceRecognition;

  /// Generic title for an error screen
  ///
  /// In en, this message translates to:
  /// **'An Error Occurred'**
  String get errorTitle;

  /// Error message when the Hive box (local DB) fails to open
  ///
  /// In en, this message translates to:
  /// **'Error opening local database. Please try restarting the app.'**
  String get errorDbOpen;

  /// Error message when Hive box opened but reading data from it failed
  ///
  /// In en, this message translates to:
  /// **'Error reading local chats. Data might be corrupted.'**
  String get errorDbRead;

  /// A generic catch-all error message
  ///
  /// In en, this message translates to:
  /// **'An unknown error occurred.'**
  String get errorUnknown;

  /// Button text to rename a chat
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// Hint text for the rename chat dialog
  ///
  /// In en, this message translates to:
  /// **'Enter new title'**
  String get enterNewTitle;

  /// Button text to save changes
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Button text to unpin a chat
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get unpin;

  /// Button text to pin a chat
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get pin;

  /// Error message when a download link fails to open in webview
  ///
  /// In en, this message translates to:
  /// **'Could not open download link'**
  String get errorCouldNotLaunchDownload;

  /// Error message in webview when a page fails to load
  ///
  /// In en, this message translates to:
  /// **'Page loading error'**
  String get errorPageLoading;

  /// Tooltip for a refresh button
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// Fallback name for a file without a title
  ///
  /// In en, this message translates to:
  /// **'Unnamed file'**
  String get unnamedFile;

  /// Currency symbol for Russian Ruble
  ///
  /// In en, this message translates to:
  /// **'RUB'**
  String get currencyRub;

  /// Label for the theme setting
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// Option for system theme
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// Option for light theme
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// Option for dark theme
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// Label for the language setting
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Option for system language
  ///
  /// In en, this message translates to:
  /// **'System Default'**
  String get languageSystem;

  /// Option for English language
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// Option for Russian language
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get languageRussian;

  /// Title for the consent page
  ///
  /// In en, this message translates to:
  /// **'Welcome!'**
  String get consentTitle;

  /// First part of the consent message
  ///
  /// In en, this message translates to:
  /// **'By continuing, you agree to our '**
  String get consentMessagePart1;

  /// Link text for Terms of Service
  ///
  /// In en, this message translates to:
  /// **'Terms of Service'**
  String get termsOfServiceLinkText;

  /// Second part of the consent message (conjunction)
  ///
  /// In en, this message translates to:
  /// **' and '**
  String get consentMessagePart2;

  /// Link text for Privacy Policy
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get privacyPolicyLinkText;

  /// Third part of the consent message (punctuation)
  ///
  /// In en, this message translates to:
  /// **'.'**
  String get consentMessagePart3;

  /// Button text to accept terms
  ///
  /// In en, this message translates to:
  /// **'Accept and Continue'**
  String get consentAccept;

  /// Title for the Telegram bot link card
  ///
  /// In en, this message translates to:
  /// **'Telegram Bot'**
  String get telegramBot;

  /// Subtitle for the Telegram bot link card
  ///
  /// In en, this message translates to:
  /// **'Use the bot directly in Telegram (@pixelkaai_bot).'**
  String get telegramBotSubtitle;

  /// Generic 'Open' button text
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// Title for the local model switch
  ///
  /// In en, this message translates to:
  /// **'Local Model'**
  String get localModel;

  /// Subtitle for the local model switch
  ///
  /// In en, this message translates to:
  /// **'Use on-device model (In Development)'**
  String get localModelSubtitle;

  /// Title for the chat style setting
  ///
  /// In en, this message translates to:
  /// **'Chat Style'**
  String get chatStyle;

  /// Option for messenger chat style
  ///
  /// In en, this message translates to:
  /// **'Messenger'**
  String get chatStyleMessenger;

  /// Option for cards chat style
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get chatStyleCards;

  /// Think AI answer
  ///
  /// In en, this message translates to:
  /// **'Thinking...|Gathering thoughts...|Just a moment...|Compiling the best answer...|Searching the knowledge base...|Analyzing your request...'**
  String get loadingPhrases;

  /// Message on successful ad reward
  ///
  /// In en, this message translates to:
  /// **'Reward received!'**
  String get rewardReceived;

  /// Message on error while receiving reward
  ///
  /// In en, this message translates to:
  /// **'Failed to receive reward. Please try again later.'**
  String get rewardError;

  /// Error when creating a payment link
  ///
  /// In en, this message translates to:
  /// **'Failed to create payment link'**
  String get errorCreatePaymentLink;

  /// Title for the community resources page
  ///
  /// In en, this message translates to:
  /// **'Our Community'**
  String get communityTitle;

  /// Subtitle for the community resources page
  ///
  /// In en, this message translates to:
  /// **'Subscribe for news and contact support if you have questions.'**
  String get communitySubtitle;

  /// Button for channel link
  ///
  /// In en, this message translates to:
  /// **'Our Channel'**
  String get channelLink;

  /// Button for support bot link
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get supportLink;

  /// Continue button
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueApp;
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
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}

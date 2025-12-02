// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Pixelka AI';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get chats => 'Chats';

  @override
  String get newChat => 'New Chat';

  @override
  String get deleteChatTitle => 'Delete chat?';

  @override
  String get deleteChatContent => 'This action cannot be undone.';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get askMeAnything => 'Ask me anything...';

  @override
  String get recordingTooShort => 'Recording is too short';

  @override
  String get cancelRecording => 'Cancel';

  @override
  String get swipeToCancel => '  <  Swipe to cancel';

  @override
  String get profileTitle => 'Profile and Sync';

  @override
  String get refreshData => 'Refresh data';

  @override
  String get refreshDataMessage => 'Updating data...';

  @override
  String get yourAppId => 'Your App ID';

  @override
  String get yourAppIdSubtitle =>
      'This is your unique ID in the Pixelka system.';

  @override
  String get loading => 'Loading...';

  @override
  String get errorLoadingData => 'Failed to load data.';

  @override
  String get settings => 'Settings';

  @override
  String get voiceResponses => 'Voice Responses';

  @override
  String get voiceResponsesSubtitle =>
      'The bot will respond with voice instead of text';

  @override
  String get yourSubscription => 'Your Subscription';

  @override
  String get plan => 'Plan:';

  @override
  String get requestsUsed => 'Requests used:';

  @override
  String get imageGenerations => 'Image generations:';

  @override
  String get activeUntil => 'Active until:';

  @override
  String get manageSubscription => 'Manage Subscription';

  @override
  String get buySubscription => 'Buy Subscription';

  @override
  String get buyLimitReset => 'Buy generation limit reset';

  @override
  String get watchAd => '+1 generation (Watch Ad  )';

  @override
  String get watchAdFree => '+10 requests (Watch Ad )';

  @override
  String get telegramLink => 'Telegram Link';

  @override
  String get telegramLinkSubtitle =>
      'If you missed this step on first login, you can link accounts now.';

  @override
  String get getNewCode => 'Get new code';

  @override
  String get referralSystem => 'Referral System';

  @override
  String get yourBalance => 'Your balance:';

  @override
  String get yourReferralCode => 'Your referral code:';

  @override
  String get yourReferralLink => 'Your referral link:';

  @override
  String get copiedToClipboard => 'Copied to clipboard!';

  @override
  String get haveReferralCode => 'Have a referral code?';

  @override
  String get enterFriendCode => 'Enter friend\'s code';

  @override
  String get apply => 'Apply';

  @override
  String get pleaseEnterCode => 'Please enter a referral code';

  @override
  String get connectAccountTitle => 'Link your account';

  @override
  String get connectAccountSubtitle =>
      'To sync chat history, send this code to the @pixelkaai_bot in Telegram:';

  @override
  String get commandCopied => 'Bot command copied!';

  @override
  String get commandSentContinue => 'I sent the code, continue';

  @override
  String get skip => 'Skip';

  @override
  String get errorImageURLMissing => 'Error: Image URL is missing';

  @override
  String get errorRequestAccessGallery => 'Error requesting gallery access';

  @override
  String get permissionNotGranted => 'Permission to save not granted';

  @override
  String get downloadingImage => 'Downloading image...';

  @override
  String get imageSavedToGallery => 'Image saved to gallery!';

  @override
  String get errorDownloading => 'Download error';

  @override
  String get errorSaving => 'Save error';

  @override
  String get errorLinkEmpty => 'Error: Link is empty';

  @override
  String get errorCouldNotLaunchLink => 'Could not launch link';

  @override
  String get errorOpeningLink => 'Error opening link';

  @override
  String get openFile => 'Open file';

  @override
  String get emptyChatTitle => 'Pixelka AI';

  @override
  String get emptyChatSubtitle => 'Ask me anything to get started';

  @override
  String get errorMicPermission => 'Microphone access not granted';

  @override
  String get errorMicInit => 'Error initializing recorder';

  @override
  String get errorRecordingStart => 'Error starting recording';

  @override
  String get errorFileNotFound => 'Error: Recording file not found';

  @override
  String get errorSavingRecording => 'Error saving recording';

  @override
  String get errorStoppingRecording => 'Error stopping recording';

  @override
  String get paymentProcessing => 'Processing payment, please wait...';

  @override
  String get paymentSuccess => 'Payment successful! Subscription updated.';

  @override
  String get paymentFailed => 'Payment failed or was canceled.';

  @override
  String get errorPaymentLink => 'Failed to get payment link.';

  @override
  String get paymentPageTitle => 'Subscription Payment';

  @override
  String get resetLimitPageTitle => 'Limit Reset Payment';

  @override
  String get paymentSuccessReset => 'Payment successful! Limit reset.';

  @override
  String get errorPaymentLinkReset => 'Failed to get reset payment link.';

  @override
  String get codeCopied => 'Code copied';

  @override
  String get awaitingResponse => 'Waiting for response...';

  @override
  String get errorSendImage => 'Error processing image before sending.';

  @override
  String get errorHandleVoice => 'Error processing voice.';

  @override
  String get errorVoiceResponse =>
      'Failed to get response after speech recognition.';

  @override
  String get statusProcessingVoice => 'Processing voice...';

  @override
  String get statusGeneratingImage => 'Pixelka is generating an image...';

  @override
  String get statusTyping => 'Pixelka is typing...';

  @override
  String get errorTTS => '\n\n*(Error: failed to load audio)*';

  @override
  String get errorTTSHtml => '<p><i>(Error: failed to load audio)</i></p>';

  @override
  String get errorAINetwork => 'Network error while getting response.';

  @override
  String get errorLimitRequests => 'Request limit reached for free plan.';

  @override
  String get errorLimitImages =>
      'Image generation limit reached for your plan.';

  @override
  String get errorLimitCheckFailed => 'Failed to check subscription limits.';

  @override
  String get errorFileLink => 'Error: Could not process file link.';

  @override
  String get errorImageResponse => 'Error processing image response.';

  @override
  String get errorVoiceRecognition => 'Error recognizing speech.';

  @override
  String get errorTitle => 'An Error Occurred';

  @override
  String get errorDbOpen =>
      'Error opening local database. Please try restarting the app.';

  @override
  String get errorDbRead =>
      'Error reading local chats. Data might be corrupted.';

  @override
  String get errorUnknown => 'An unknown error occurred.';

  @override
  String get rename => 'Rename';

  @override
  String get enterNewTitle => 'Enter new title';

  @override
  String get save => 'Save';

  @override
  String get unpin => 'Unpin';

  @override
  String get pin => 'Pin';

  @override
  String get errorCouldNotLaunchDownload => 'Could not open download link';

  @override
  String get errorPageLoading => 'Page loading error';

  @override
  String get refresh => 'Refresh';

  @override
  String get unnamedFile => 'Unnamed file';

  @override
  String get currencyRub => 'RUB';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System Default';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageRussian => 'Russian';

  @override
  String get consentTitle => 'Welcome!';

  @override
  String get consentMessagePart1 => 'By continuing, you agree to our ';

  @override
  String get termsOfServiceLinkText => 'Terms of Service';

  @override
  String get consentMessagePart2 => ' and ';

  @override
  String get privacyPolicyLinkText => 'Privacy Policy';

  @override
  String get consentMessagePart3 => '.';

  @override
  String get consentAccept => 'Accept and Continue';

  @override
  String get telegramBot => 'Telegram Bot';

  @override
  String get telegramBotSubtitle =>
      'Use the bot directly in Telegram (@pixelkaai_bot).';

  @override
  String get open => 'Open';

  @override
  String get localModel => 'Local Model';

  @override
  String get localModelSubtitle => 'Use on-device model (In Development)';

  @override
  String get chatStyle => 'Chat Style';

  @override
  String get chatStyleMessenger => 'Messenger';

  @override
  String get chatStyleCards => 'Cards';

  @override
  String get loadingPhrases =>
      'Thinking...|Gathering thoughts...|Just a moment...|Compiling the best answer...|Searching the knowledge base...|Analyzing your request...';

  @override
  String get rewardReceived => 'Reward received!';

  @override
  String get rewardError => 'Failed to receive reward. Please try again later.';

  @override
  String get errorCreatePaymentLink => 'Failed to create payment link';

  @override
  String get communityTitle => 'Our Community';

  @override
  String get communitySubtitle =>
      'Subscribe for news and contact support if you have questions.';

  @override
  String get channelLink => 'Our Channel';

  @override
  String get supportLink => 'Support';

  @override
  String get continueApp => 'Continue';
}

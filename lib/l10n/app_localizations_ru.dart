// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Pixelka AI';

  @override
  String get today => 'Сегодня';

  @override
  String get yesterday => 'Вчера';

  @override
  String get chats => 'Чаты';

  @override
  String get newChat => 'Новый чат';

  @override
  String get deleteChatTitle => 'Удалить чат?';

  @override
  String get deleteChatContent => 'Это действие нельзя будет отменить.';

  @override
  String get cancel => 'Отмена';

  @override
  String get delete => 'Удалить';

  @override
  String get askMeAnything => 'Спроси что-нибудь...';

  @override
  String get recordingTooShort => 'Запись слишком короткая';

  @override
  String get cancelRecording => 'Отменить';

  @override
  String get swipeToCancel => '  <  Смахните для отмены';

  @override
  String get profileTitle => 'Профиль и синхронизация';

  @override
  String get refreshData => 'Обновить данные';

  @override
  String get refreshDataMessage => 'Обновление данных...';

  @override
  String get yourAppId => 'Ваш ID в приложении';

  @override
  String get yourAppIdSubtitle =>
      'Это ваш уникальный идентификатор в системе Pixelka.';

  @override
  String get loading => 'Загрузка...';

  @override
  String get errorLoadingData => 'Не удалось загрузить данные.';

  @override
  String get settings => 'Настройки';

  @override
  String get voiceResponses => 'Голосовые ответы';

  @override
  String get voiceResponsesSubtitle =>
      'Бот будет отвечать голосом, а не текстом';

  @override
  String get yourSubscription => 'Ваша подписка';

  @override
  String get plan => 'Тариф:';

  @override
  String get requestsUsed => 'Запросов использовано:';

  @override
  String get imageGenerations => 'Генераций изображений:';

  @override
  String get activeUntil => 'Активен до:';

  @override
  String get manageSubscription => 'Управлять подпиской';

  @override
  String get buySubscription => 'Купить подписку';

  @override
  String get buyLimitReset => 'Купить сброс лимита генераций';

  @override
  String get watchAd => '+1 генерация (Просмотр рекламы)';

  @override
  String get watchAdFree => '+Обновить лимит (Просмотр рекламы)';

  @override
  String get telegramLink => 'Связь с Telegram';

  @override
  String get telegramLinkSubtitle =>
      'Если вы пропустили этот шаг при первом входе, вы можете связать аккаунты сейчас.';

  @override
  String get getNewCode => 'Получить новый код';

  @override
  String get referralSystem => 'Реферальная система';

  @override
  String get yourBalance => 'Ваш баланс:';

  @override
  String get yourReferralCode => 'Ваш реферальный код:';

  @override
  String get yourReferralLink => 'Ваша реферальная ссылка:';

  @override
  String get copiedToClipboard => 'Скопировано в буфер обмена!';

  @override
  String get haveReferralCode => 'Есть реферальный код?';

  @override
  String get enterFriendCode => 'Введите код друга';

  @override
  String get apply => 'Применить';

  @override
  String get pleaseEnterCode => 'Введите реферальный код';

  @override
  String get connectAccountTitle => 'Свяжите ваш аккаунт';

  @override
  String get connectAccountSubtitle =>
      'Чтобы синхронизировать историю чатов, отправьте этот код боту @pixelkaai_bot в Telegram:';

  @override
  String get commandCopied => 'Команда для бота скопирована!';

  @override
  String get commandSentContinue => 'Я отправил код, продолжить';

  @override
  String get skip => 'Пропустить';

  @override
  String get errorImageURLMissing => 'Ошибка: URL изображения отсутствует';

  @override
  String get errorRequestAccessGallery => 'Ошибка запроса доступа к галерее';

  @override
  String get permissionNotGranted =>
      'Разрешение на сохранение не предоставлено';

  @override
  String get downloadingImage => 'Скачивание изображения...';

  @override
  String get imageSavedToGallery => 'Изображение сохранено в галерею!';

  @override
  String get errorDownloading => 'Ошибка скачивания';

  @override
  String get errorSaving => 'Ошибка сохранения';

  @override
  String get errorLinkEmpty => 'Ошибка: Ссылка пуста';

  @override
  String get errorCouldNotLaunchLink => 'Не удалось обработать ссылку';

  @override
  String get errorOpeningLink => 'Ошибка при открытии ссылки';

  @override
  String get openFile => 'Открыть файл';

  @override
  String get emptyChatTitle => 'Pixelka AI';

  @override
  String get emptyChatSubtitle => 'Спроси меня о чем-нибудь, чтобы начать';

  @override
  String get errorMicPermission => 'Доступ к микрофону не предоставлен';

  @override
  String get errorMicInit => 'Ошибка инициализации рекордера';

  @override
  String get errorRecordingStart => 'Ошибка начала записи';

  @override
  String get errorFileNotFound => 'Ошибка: Файл записи не найден';

  @override
  String get errorSavingRecording => 'Ошибка сохранения записи';

  @override
  String get errorStoppingRecording => 'Ошибка остановки записи';

  @override
  String get paymentProcessing => 'Обработка платежа, пожалуйста, подождите...';

  @override
  String get paymentSuccess =>
      'Оплата прошла успешно! Статус подписки обновлен.';

  @override
  String get paymentFailed => 'Оплата не удалась или была отменена.';

  @override
  String get errorPaymentLink => 'Не удалось получить ссылку на оплату.';

  @override
  String get paymentPageTitle => 'Оплата подписки';

  @override
  String get resetLimitPageTitle => 'Оплата сброса лимита';

  @override
  String get paymentSuccessReset => 'Оплата прошла успешно! Лимит сброшен.';

  @override
  String get errorPaymentLinkReset =>
      'Не удалось получить ссылку на оплату сброса.';

  @override
  String get codeCopied => 'Код скопирован';

  @override
  String get awaitingResponse => 'Подождите ответа...';

  @override
  String get errorSendImage =>
      'Ошибка при обработке изображения перед отправкой.';

  @override
  String get errorHandleVoice => 'Ошибка при обработке голоса.';

  @override
  String get errorVoiceResponse =>
      'Не удалось получить ответ после распознавания.';

  @override
  String get statusProcessingVoice => 'Обработка голоса...';

  @override
  String get statusGeneratingImage => 'Pixelka генерирует изображение...';

  @override
  String get statusTyping => 'Pixelka печатает...';

  @override
  String get errorTTS => '\n\n*(Ошибка: не удалось загрузить аудио)*';

  @override
  String get errorTTSHtml =>
      '<p><i>(Ошибка: не удалось загрузить аудио)</i></p>';

  @override
  String get errorAINetwork => 'Ошибка сети при получении ответа.';

  @override
  String get errorLimitRequests =>
      'Достигнут лимит запросов для бесплатного тарифа.';

  @override
  String get errorLimitImages =>
      'Достигнут лимит генераций изображений для вашего тарифа.';

  @override
  String get errorLimitCheckFailed => 'Не удалось проверить лимиты подписки.';

  @override
  String get errorFileLink => 'Ошибка: не удалось обработать ссылку на файл.';

  @override
  String get errorImageResponse => 'Ошибка обработки изображения.';

  @override
  String get errorVoiceRecognition => 'Ошибка распознавания голоса.';

  @override
  String get errorTitle => 'Произошла ошибка';

  @override
  String get errorDbOpen =>
      'Ошибка открытия локальной базы данных. Попробуйте перезапустить приложение.';

  @override
  String get errorDbRead =>
      'Ошибка чтения локальных чатов. Данные могут быть повреждены.';

  @override
  String get errorUnknown => 'Произошла неизвестная ошибка.';

  @override
  String get rename => 'Переименовать';

  @override
  String get enterNewTitle => 'Введите новое название';

  @override
  String get save => 'Сохранить';

  @override
  String get unpin => 'Открепить';

  @override
  String get pin => 'Закрепить';

  @override
  String get errorCouldNotLaunchDownload =>
      'Не удалось открыть ссылку для скачивания';

  @override
  String get errorPageLoading => 'Ошибка загрузки страницы';

  @override
  String get refresh => 'Обновить';

  @override
  String get unnamedFile => 'Файл без имени';

  @override
  String get currencyRub => 'руб.';

  @override
  String get theme => 'Тема';

  @override
  String get themeSystem => 'Система';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Темная';

  @override
  String get language => 'Язык';

  @override
  String get languageSystem => 'Как в системе';

  @override
  String get languageEnglish => 'Английский';

  @override
  String get languageRussian => 'Русский';

  @override
  String get consentTitle => 'Добро пожаловать!';

  @override
  String get consentMessagePart1 => 'Продолжая, вы соглашаетесь с нашим ';

  @override
  String get termsOfServiceLinkText => 'Пользовательским соглашением';

  @override
  String get consentMessagePart2 => ' и ';

  @override
  String get privacyPolicyLinkText => 'Политикой конфиденциальности';

  @override
  String get consentMessagePart3 => '.';

  @override
  String get consentAccept => 'Принять и продолжить';

  @override
  String get telegramBot => 'Бот в Telegram';

  @override
  String get telegramBotSubtitle =>
      'Используйте бота прямо в Telegram (@pixelkaai_bot).';

  @override
  String get open => 'Открыть';

  @override
  String get localModel => 'Локальная модель';

  @override
  String get localModelSubtitle =>
      'Использовать модель на устройстве (В разработке)';

  @override
  String get chatStyle => 'Стиль чата';

  @override
  String get chatStyleMessenger => 'Мессенджер';

  @override
  String get chatStyleCards => 'Карточки';

  @override
  String get loadingPhrases =>
      'Думаю...|Собираюсь с мыслями...|Секундочку...|Подбираю лучший ответ...|Ищу в базе знаний...|Анализирую ваш запрос...';

  @override
  String get rewardReceived => 'Награда получена!';

  @override
  String get rewardError => 'Не удалось получить награду. Попробуйте позже.';

  @override
  String get errorCreatePaymentLink => 'Не удалось создать ссылку на оплату';

  @override
  String get communityTitle => 'Наше комьюнити';

  @override
  String get communitySubtitle =>
      'Подпишитесь на наш Telegram-канал, чтобы следить за новостями и обновлениями.';

  @override
  String get channelLink => 'Наш канал';

  @override
  String get supportLink => 'Поддержка';

  @override
  String get continueApp => 'Продолжить';
}

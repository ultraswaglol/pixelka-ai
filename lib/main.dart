import 'dart:async';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import 'package:ai_chat/src/data/services/notification_service.dart';
import 'package:ai_chat/src/data/services/push_service.dart';
import 'package:appmetrica_plugin/appmetrica_plugin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'l10n/app_localizations.dart';
import 'src/config/app_theme.dart';
import 'src/data/services/auth_service.dart';
import 'src/data/services/settings_service.dart';
import 'src/data/services/stt_service.dart';
import 'src/models/chat_message.dart';
import 'src/models/chat_session.dart';
import 'src/pages/auth_gate.dart';
import 'src/providers/chat_message_service.dart';
import 'src/providers/chat_session_service.dart';

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    if (!kIsWeb) {
      try {
        await dotenv.load(fileName: ".env");
      } catch (e) {
        debugPrint("DotEnv Load Failed: $e");
      }
    }

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.dumpErrorToConsole(details);
    };

    if (!kReleaseMode) {
      ErrorWidget.builder = (FlutterErrorDetails details) {
        return Material(
          child: Container(
            color: Colors.red.shade50,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline,
                        color: Colors.red, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      "CRITICAL ERROR OCCURRED",
                      style: TextStyle(
                          color: Colors.red,
                          fontSize: 20,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    SelectableText(
                      "Exception: ${details.exception}",
                      style: const TextStyle(
                          color: Colors.black87,
                          fontSize: 14,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      };
    }

    await initializeDateFormatting();

    if (isMobile) {
      try {
        final appMetricaKey = AppConfig.appMetricaKey;
        if (appMetricaKey.isNotEmpty && appMetricaKey != 'URL_NOT_FOUND') {
          await AppMetrica.activate(AppMetricaConfig(appMetricaKey));
          await AppMetrica.reportEvent('app_open');
        } else {
          debugPrint("⚠️ AppMetrica API Key is missing in .env");
        }
      } catch (e) {
        debugPrint("🔴 AppMetrica Init Failed: $e");
      }
    }

    if (kIsWeb || isMobile) {
      try {
        await YandexAds.initialize();
      } catch (e) {
        debugPrint("Mobile Ads Init Failed: $e");
      }
    }

    if (isMobile) {
      try {
        final notificationService = NotificationService();
        await notificationService.init();

        await notificationService.scheduleInactivityNotification();
        await PushService().init();
        debugPrint("🟢 Notifications & Push initialized");
      } catch (e) {
        debugPrint("🔴 Notification Init Failed: $e");
      }
    }

    try {
      await Hive.initFlutter();
      Hive.registerAdapter(ChatSessionAdapter());
      Hive.registerAdapter(ChatMessageAdapter());
      Hive.registerAdapter(MessageTypeAdapter());
    } catch (e) {
      debugPrint("🔴 CRITICAL HIVE ERROR: $e");
    }

    runApp(const MyApp());
  }, (Object error, StackTrace stack) {
    debugPrint("🔴 ASYNC ERROR CAUGHT: $error");
    debugPrint("🔴 STACK TRACE: $stack");
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
        Provider(create: (_) => SttService()),
        ChangeNotifierProvider(create: (_) => SettingsService()),
        ChangeNotifierProxyProvider<AuthService, ChatSessionService>(
          create: (context) => ChatSessionService(context.read<AuthService>()),
          update: (context, auth, prev) => prev!,
        ),
        ChangeNotifierProxyProvider3<ChatSessionService, SttService,
            SettingsService, ChatMessageService>(
          create: (context) => ChatMessageService(
            context.read<ChatSessionService>(),
            context.read<SttService>(),
            context.read<SettingsService>(),
          ),
          update: (context, session, stt, settings, prev) {
            if (prev == null) {
              return ChatMessageService(session, stt, settings);
            }
            prev.updateDependencies(session, stt, settings);
            return prev;
          },
        ),
      ],
      child: Consumer<SettingsService>(
        builder: (context, settingsService, child) {
          if (settingsService.isLoading) {
            return const MaterialApp(
              home: Scaffold(body: Center(child: CircularProgressIndicator())),
            );
          }
          return PixelkaApp(settingsService: settingsService);
        },
      ),
    );
  }
}

class PixelkaApp extends StatelessWidget {
  final SettingsService settingsService;
  const PixelkaApp({super.key, required this.settingsService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pixelka AI',
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: const [
        Locale('ru'),
        Locale('en'),
      ],
      locale: settingsService.locale,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: settingsService.themeMode,
      builder: (context, child) {
        // ignore: deprecated_member_use
        return MaterialUiCompatibilityBridge(child: child!);
      },
      home: const AuthGate(),
    );
  }
}
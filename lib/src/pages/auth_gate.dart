import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/services/auth_service.dart';
import 'chat_page.dart';
import 'connect_telegram_page.dart';
import 'consent_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _shouldShowConnectPage = true;

  @override
  void initState() {
    super.initState();
    _checkIfSkippedTelegram();
  }

  void _checkIfSkippedTelegram() async {
    const storage = FlutterSecureStorage();
    final skipped = await storage.read(key: 'skipped_telegram_connect');
    if (skipped == 'true') {
      if (mounted) {
        setState(() {
          _shouldShowConnectPage = false;
        });
      }
    }
  }

  void _markTelegramConnectSkippedOrDone() async {
    const storage = FlutterSecureStorage();
    final skipped = await storage.read(key: 'skipped_telegram_connect');
    if (skipped != 'true') {
      await storage.write(key: 'skipped_telegram_connect', value: 'true');
    }
    if (!mounted) return;
    if (!_shouldShowConnectPage) return;
    setState(() {
      _shouldShowConnectPage = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthService>(
      builder: (context, authService, child) {
        if (authService.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!authService.hasAcceptedTerms) {
          return const ConsentPage();
        }

        if (authService.connectionCode != null && _shouldShowConnectPage) {
          return ConnectTelegramPage(
            connectionCode: authService.connectionCode!,
            onConnected: _markTelegramConnectSkippedOrDone,
            onSkipped: _markTelegramConnectSkippedOrDone,
          );
        }

        return const ChatPage();
      },
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:ai_chat/l10n/app_localizations.dart';

class PaymentPage extends StatefulWidget {
  final String url;
  final String title;

  const PaymentPage({
    super.key,
    required this.url,
    required this.title,
  });

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  WebViewController? _controller;
  double _progress = 0;
  WebResourceError? _error;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      _initWebView();
      _isInitialized = true;
    }
  }

  void _initWebView() {
    final scaffoldBackgroundColor = Theme.of(context).scaffoldBackgroundColor;

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(scaffoldBackgroundColor)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (mounted) setState(() => _progress = progress / 100);
          },
          onPageStarted: (String url) {
            if (mounted) setState(() => _progress = 0);

            if (url.contains('success') ||
                url.contains('oplata.tinkoff.ru/landing/develop/success')) {
              if (mounted) Navigator.pop(context, true);
            } else if (url.contains('fail') ||
                url.contains('oplata.tinkoff.ru/landing/develop/fail')) {
              if (mounted) Navigator.pop(context, false);
            }
          },
          onPageFinished: (String url) {
            if (mounted) setState(() => _progress = 1.0);
          },
          onWebResourceError: (WebResourceError error) {
            if (mounted) setState(() => _error = error);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2.0),
          child: _progress > 0 && _progress < 1
              ? LinearProgressIndicator(
                  value: _progress,
                  backgroundColor: Colors.transparent,
                )
              : const SizedBox.shrink(),
        ),
      ),
      body: _controller == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorScreen()
              : WebViewWidget(controller: _controller!),
    );
  }

  Widget _buildErrorScreen() {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.wifi_off_rounded,
              size: 70,
              color: theme.colorScheme.onSurface.withAlpha(102),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.errorTitle,
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.errorPaymentLink,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurface.withAlpha(153),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.refreshData),
              onPressed: () {
                if (_controller != null) {
                  setState(() {
                    _error = null;
                    _controller!.loadRequest(Uri.parse(widget.url));
                  });
                }
              },
            )
          ],
        ),
      ),
    );
  }
}

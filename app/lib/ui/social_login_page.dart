import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/social_auth.dart';

/// An in-app browser for the provider's OAuth page.
///
/// Pops with the access token accepted by the 9GAG login endpoint. The result
/// URL is intercepted before it is loaded, so no callback page has to be
/// hosted by this app.
class SocialLoginPage extends StatefulWidget {
  const SocialLoginPage({super.key, required this.provider});

  final SocialProvider provider;

  @override
  State<SocialLoginPage> createState() => _SocialLoginPageState();
}

class _SocialLoginPageState extends State<SocialLoginPage> {
  WebViewController? _controller;
  bool _finished = false;
  bool _supported = true;
  double _progress = 0;
  String? _loadError;

  Uri get _startUri => SocialAuthConfig.authorizationUri(widget.provider);

  @override
  void initState() {
    super.initState();
    _supported = widget.provider.isSupported;
    if (!_supported) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      // Some providers reject the default `; wv` WebView user agent. Use the
      // app user agent for Apple (9gag.com keys its callback off it) and a
      // regular mobile Chrome string for the other providers.
      ..setUserAgent(SocialAuthConfig.userAgent(widget.provider))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (!mounted) return;
            setState(() => _progress = value / 100);
          },
          onPageStarted: (url) {
            _inspect(url);
          },
          onNavigationRequest: (request) {
            if (!request.isMainFrame) return NavigationDecision.navigate;
            return _inspect(request.url)
                ? NavigationDecision.prevent
                : NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame != true) return;
            setState(() => _loadError = error.description);
          },
        ),
      )
      ..loadRequest(_startUri);
  }

  /// Returns true when the URL carried a token or provider error and the page
  /// should not navigate to it.
  bool _inspect(String url) {
    if (_finished || !mounted) return false;
    String? token;
    try {
      token = SocialAuthConfig.tokenFromUrl(widget.provider, url);
    } on SocialAuthException catch (error) {
      _fail(error.message);
      return true;
    }
    if (token == null || token.isEmpty) return false;
    _finished = true;
    Navigator.of(context).pop(token);
    return true;
  }

  Future<void> _fail(String message) async {
    if (_finished || !mounted) return;
    _finished = true;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${widget.provider.label} sign-in failed'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _retry();
            },
            child: const Text('Try again'),
          ),
        ],
      ),
    );
    if (mounted && _finished) {
      // The dialog was dismissed without choosing "Try again".
      Navigator.of(context).maybePop();
    }
  }

  void _retry() {
    if (!mounted) return;
    setState(() {
      _finished = false;
      _loadError = null;
      _progress = 0;
    });
    _controller?.loadRequest(_startUri);
  }

  Future<void> _handleBack() async {
    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) {
      return Scaffold(
        appBar: AppBar(title: Text('Continue with ${widget.provider.label}')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.open_in_browser,
                  size: 44,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  '${widget.provider.label} sign-in opens a secure '
                  'browser and is available in the Android, iOS and macOS '
                  'builds.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text('Continue with ${widget.provider.label}'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: _loadError == null && _progress < 1
                ? LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 2,
                  )
                : const SizedBox(height: 2),
          ),
        ),
        body: _loadError == null
            ? WebViewWidget(controller: _controller!)
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_off,
                        size: 44,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Could not load the ${widget.provider.label} '
                        'sign-in page.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _retry,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

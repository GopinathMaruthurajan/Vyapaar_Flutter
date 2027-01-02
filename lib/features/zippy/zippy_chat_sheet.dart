import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../app/app_shell.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api/vyapaar_api.dart';
import 'zippy_config.dart';

/// Opens the Zippy chatbot (Android ZippyChatBottomSheet). Completes with the bottom-bar tab the
/// user tapped to leave the chat, or null if they just closed it.
Future<int?> showZippyChat(BuildContext context, {required int selectedTab}) => showModalBottomSheet<int>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  // Only the close button, back or a tab closes the chat, so a stray touch can't lose it.
  isDismissible: false,
  enableDrag: false,
  backgroundColor: AppColors.white,
  clipBehavior: Clip.antiAlias,
  constraints: const BoxConstraints(),
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
  builder: (_) => _ZippyChatSheet(selectedTab: selectedTab),
);

enum _ChatState { loading, chat, error }

class _ZippyChatSheet extends ConsumerStatefulWidget {
  const _ZippyChatSheet({required this.selectedTab});

  final int selectedTab;

  @override
  ConsumerState<_ZippyChatSheet> createState() => _ZippyChatSheetState();
}

class _ZippyChatSheetState extends ConsumerState<_ZippyChatSheet> {
  late final WebViewController _web;
  _ChatState _state = _ChatState.loading;

  /// Short-lived (~120 s) login token: fetched on every open, never stored.
  String? _jwt;

  @override
  void initState() {
    super.initState();
    _web = _createWebView();
    _loadChat();
  }

  @override
  void dispose() {
    unawaited(_web.loadRequest(Uri.parse('about:blank')));
    unawaited(_web.clearCache());
    super.dispose();
  }

  WebViewController _createWebView() {
    final controller = WebViewController.fromPlatformCreationParams(
      WebViewPlatform.instance is WebKitWebViewPlatform
          ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true,
              mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
            )
          : const PlatformWebViewControllerCreationParams(),
    );
    unawaited(controller.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(controller.setBackgroundColor(AppColors.white));
    unawaited(
      controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: _onPageStarted,
          onPageFinished: (_) {
            // Android also reports "finished" for a page that failed to load: keep the error then.
            if (_state != _ChatState.error) _show(_ChatState.chat);
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) {
              debugPrint('Zippy page failed to load: ${e.description}');
              _show(_ChatState.error);
            }
          },
        ),
      ),
    );
    final platform = controller.platform;
    if (platform is AndroidWebViewController) unawaited(platform.setMediaPlaybackRequiresUserGesture(false));
    return controller;
  }

  /// Zippy's fallback for when the URL fragment is missing. Never given to any other site.
  void _onPageStarted(String url) {
    final jwt = _jwt;
    if (!mounted || jwt == null || !ZippyConfig.isZippyPage(url)) return;
    unawaited(_web.runJavaScript('window.ZIPPY_OAUTH_TOKEN = ${jsonEncode(jwt)};'));
  }

  void _show(_ChatState state) {
    if (mounted) setState(() => _state = state);
  }

  Future<void> _loadChat() async {
    _show(_ChatState.loading);
    final result = await ref.read(vyapaarApiProvider).zippyToken();
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        _jwt = data;
      case ApiFailure(isUnauthorized: true):
        return; // The session has expired; the app is logging out and will close this sheet.
      case ApiFailure(:final code):
        debugPrint('Zippy token request failed: $code');
        _jwt = null;
    }
    _jwt ??= ZippyConfig.debugToken;
    // Without a token Zippy still opens and asks for mobile + OTP itself.
    await _web.loadRequest(ZippyConfig.chatUri(_jwt));
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.92,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          children: [
            _Header(onClose: () => Navigator.pop(context)),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WebViewWidget(controller: _web),
                  if (_state == _ChatState.loading)
                    ColoredBox(
                      color: AppColors.white,
                      child: Center(child: Lottie.asset('assets/lottie/loader.json', width: 100, height: 100)),
                    ),
                  if (_state == _ChatState.error) _ChatError(onRetry: _loadChat),
                ],
              ),
            ),
            // The sheet covers the app's own bottom bar, so it shows the same tabs; they make way
            // for the keyboard.
            if (keyboard == 0)
              AppBottomBar(selected: widget.selectedTab, onTap: (i) => Navigator.pop(context, i)),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.gainsboro)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(color: AppColors.gainsboro, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Chat Support',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.onyx),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: onClose,
                  icon: const Icon(Icons.close, size: 20, color: AppColors.sonicSilver),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatError extends StatelessWidget {
  const _ChatError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'We could not start the chat right now. Please check your connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.appThemeDark,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 28),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 14, fontWeight: FontWeight.w600),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

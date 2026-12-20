import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/l10n/strings.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets.dart';

/// 管理后台：内置浏览器打开站点后台，并自动注入当前登录令牌。
class AdminWebviewPage extends ConsumerStatefulWidget {
  const AdminWebviewPage({super.key});

  @override
  ConsumerState<AdminWebviewPage> createState() => _AdminWebviewPageState();
}

class _AdminWebviewPageState extends ConsumerState<AdminWebviewPage> {
  WebViewController? _controller;
  bool _loading = true;
  bool _injected = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    final settings = ref.read(settingsProvider);
    final origin = settings.serverUrl;
    final token = settings.token;
    if (token.isEmpty) {
      setState(() {
        _loading = false;
        _error = '登录已失效';
      });
      return;
    }
    try {
      final c = WebViewController();
      c.setJavaScriptMode(JavaScriptMode.unrestricted);
      c.setBackgroundColor(AppColors.bg);
      c.setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted) setState(() => _loading = true);
            },
            onPageFinished: (_) async {
              if (!_injected) {
                _injected = true;
                final safeToken = jsonEncode(token); // 带引号的 JSON 字符串字面量
                await c.runJavaScript('''
                  try {
                    localStorage.setItem('mp_token', $safeToken);
                    document.cookie = 'mp_token=' + encodeURIComponent($safeToken) + '; path=/; max-age=604800; SameSite=Lax';
                  } catch (e) {}
                ''');
                // 令牌写入后再进入后台路由。
                await c.loadRequest(Uri.parse('$origin/#/admin'));
                return;
              }
              if (mounted) setState(() => _loading = false);
            },
            onWebResourceError: (e) {
              if (!mounted) return;
              if (e.isForMainFrame == true) {
                setState(() {
                  _loading = false;
                  _error = e.description;
                });
              }
            },
          ),
        );
      c.loadRequest(Uri.parse('$origin/'));
      _controller = c;
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(t('管理后台')),
        actions: [
          IconButton(
            tooltip: t('刷新'),
            onPressed: () {
              setState(() => _loading = true);
              _controller?.reload();
            },
            icon: const Icon(Icons.refresh_rounded, size: 21, color: AppColors.inkSoft),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _error != null
          ? ErrorView(
              message: _error!,
              onRetry: () {
                setState(() {
                  _error = null;
                  _loading = true;
                  _injected = false;
                });
                _init();
              },
            )
          : Stack(
              children: [
                if (_controller != null) WebViewWidget(controller: _controller!),
                if (_loading)
                  const Center(
                    child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.blue)),
                  ),
              ],
            ),
    );
  }
}

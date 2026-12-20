import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'l10n/strings.dart';
import 'theme/app_theme.dart';
import 'utils.dart';
import 'widgets.dart';

/// 通用媒体预览页：视频/音频用内置 WebView 播放直链，图片用可缩放查看器。
class MediaPreviewPage extends StatefulWidget {
  const MediaPreviewPage({
    super.key,
    required this.title,
    required this.url,
    this.subtitle,
    this.kind = 'video',
  });

  final String title;
  final String? subtitle;
  final String url;
  final String kind; // video / audio / image

  @override
  State<MediaPreviewPage> createState() => _MediaPreviewPageState();
}

class _MediaPreviewPageState extends State<MediaPreviewPage> {
  WebViewController? _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.kind != 'image') _initWebView();
  }

  void _initWebView() {
    try {
      final safeUrl = widget.url.replaceAll('"', '%22').replaceAll("'", '%27');
      final isAudio = widget.kind == 'audio';
      final html = isAudio
          ? '''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:#ffffff;display:flex;align-items:center;justify-content:center;font-family:sans-serif}
audio{width:88%;}p{color:#6B7686;font-size:13px;text-align:center;padding:0 24px}</style></head>
<body><audio src="$safeUrl" controls autoplay playsinline preload="auto"></audio></body></html>'''
          : '''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:#000;display:flex;align-items:center;justify-content:center}
video{width:100%;max-height:100%;background:#000}</style></head>
<body><video src="$safeUrl" controls autoplay playsinline preload="auto"></video></body></html>''';
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(widget.kind == 'audio' ? AppColors.white : Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) setState(() => _loading = false);
            },
            onWebResourceError: (e) {
              if (mounted && e.isForMainFrame == true) {
                setState(() {
                  _loading = false;
                  _error = e.description;
                });
              }
            },
          ),
        )
        ..loadHtmlString(html);
      _controller = c;
    } catch (e) {
      _error = e.toString();
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Scaffold(
      backgroundColor: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.bg : Colors.black,
      appBar: AppBar(
        backgroundColor: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.bg : Colors.black,
        foregroundColor: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.ink : Colors.white,
        iconTheme: IconThemeData(color: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.ink : Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.h3.copyWith(color: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.ink : Colors.white),
            ),
            if (widget.subtitle != null)
              Text(
                widget.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.tiny.copyWith(color: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.muted : Colors.white60, fontWeight: FontWeight.w400),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: t('复制链接'),
            icon: Icon(Icons.copy_rounded, size: 19, color: widget.kind == 'audio' || widget.kind == 'image' ? AppColors.inkSoft : Colors.white),
            onPressed: () async {
              await copyText(widget.url);
              if (context.mounted) showToast(context, context.t('已复制链接'));
            },
          ),
        ],
      ),
      body: widget.kind == 'image'
          ? InteractiveViewer(
              minScale: 0.8,
              maxScale: 4,
              child: Center(
                child: Image.network(
                  widget.url,
                  fit: BoxFit.contain,
                  loadingBuilder: (c, child, p) => p == null ? child : const Center(child: CircularProgressIndicator(color: AppColors.blue)),
                  errorBuilder: (_, _, _) => ErrorView(message: '图片加载失败'),
                ),
              ),
            )
          : Stack(
              children: [
                if (_error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_disabled_rounded, size: 40, color: widget.kind == 'audio' ? AppColors.faint : Colors.white38),
                          const SizedBox(height: 10),
                          Text(t('无法播放该链接'), style: AppText.bodyStrong.copyWith(color: widget.kind == 'audio' ? AppColors.ink : Colors.white)),
                          const SizedBox(height: 4),
                          Text(
                            t('该文件类型无法预览，可复制直链后在外部打开'),
                            textAlign: TextAlign.center,
                            style: AppText.small.copyWith(color: widget.kind == 'audio' ? AppColors.muted : Colors.white60),
                          ),
                          const SizedBox(height: 14),
                          AppButton(
                            label: t('复制链接'),
                            kind: widget.kind == 'audio' ? AppButtonKind.outline : AppButtonKind.soft,
                            small: true,
                            icon: Icons.copy_rounded,
                            onPressed: () async {
                              await copyText(widget.url);
                              if (context.mounted) showToast(context, context.t('已复制链接'));
                            },
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_controller != null)
                  WebViewWidget(controller: _controller!),
                if (_loading && _error == null)
                  Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: widget.kind == 'audio' ? AppColors.blue : Colors.white),
                    ),
                  ),
              ],
            ),
    );
  }
}

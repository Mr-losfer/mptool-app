import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/strings.dart';
import '../../core/native.dart';
import '../../core/theme/app_theme.dart';
import '../../core/update/update_service.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

/// 弹出更新面板（自动检查发现新版本，或手动点击检查更新）。
Future<void> showUpdateSheet(BuildContext context, {bool auto = false}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _UpdateSheet(auto: auto),
  );
}

class _UpdateSheet extends ConsumerStatefulWidget {
  const _UpdateSheet({required this.auto});

  final bool auto;

  @override
  ConsumerState<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<_UpdateSheet> {
  bool _checking = false;

  Future<void> _startDownload() async {
    final ctrl = ref.read(updateProvider.notifier);
    final info = ref.read(updateProvider).info;
    if (info == null) return;
    final asset = Platform.isIOS ? (info.ipa ?? info.apk) : (info.apk ?? info.ipa);
    if (Platform.isIOS) {
      // iOS 未签名包无法在应用内直接安装：打开外部浏览器下载（同样优先加速地址）。
      if (asset == null) return;
      await _openExternal(asset.url, asset.name);
      return;
    }
    final file = await ctrl.download();
    if (!mounted || file == null) return;
    ctrl.setInstalling(true);
    try {
      final ok = await NativeBridge.installApk(file.path);
      if (!ok) {
        await NativeBridge.openInstallPermissionSettings();
        if (mounted) {
          showToast(context, context.t('请在系统设置中允许安装未知应用'), error: true);
        }
      }
    } finally {
      ctrl.setInstalling(false);
    }
  }

  Future<void> _openExternal(String originalUrl, String name) async {
    Object? err;
    for (final url in UpdateService.downloadCandidates(originalUrl)) {
      try {
        final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (e) {
        err = e;
      }
    }
    if (mounted) {
      await copyText(originalUrl);
      showToast(context, '${context.t('复制下载链接')} · ${context.t('无法打开链接')}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final state = ref.watch(updateProvider);
    final info = state.info;
    final isIOS = Platform.isIOS;
    final asset = info == null ? null : (isIOS ? (info.ipa ?? info.apk) : (info.apk ?? info.ipa));
    final pct = state.total > 0 ? (state.progress / state.total).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (info == null)
            SheetHeader(t('检查更新'))
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.system_update_rounded, size: 23, color: AppColors.blue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('发现新版本'), style: AppText.h2),
                        const SizedBox(height: 2),
                        Text(
                          '${info.tag}${asset != null ? ' · ${fmtSize(asset.size)}' : ''}',
                          style: AppText.small,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
          if (info == null) ...[
            if (state.error != null) ...[
              Text(t(state.error!), style: AppText.small.copyWith(color: AppColors.ink)),
              const SizedBox(height: 12),
              AppButton(
                label: t('重试'),
                icon: Icons.refresh_rounded,
                loading: _checking,
                onPressed: () async {
                  setState(() => _checking = true);
                  final has = await ref.read(updateProvider.notifier).check();
                  if (mounted) setState(() => _checking = false);
                  if (has && mounted) showUpdateSheet(context);
                },
              ),
            ] else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.blue)),
              ),
          ] else ...[
            if (info.notes.trim().isNotEmpty) ...[
              Container(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.32),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('更新内容'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w700, color: AppColors.inkSoft)),
                      const SizedBox(height: 6),
                      Text(info.notes.trim(), style: AppText.small.copyWith(color: AppColors.inkSoft, height: 1.6)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (isIOS)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 15, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(child: Text(t('iOS 未签名安装包需自行签名后安装'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400))),
                  ],
                ),
              ),
            if (state.downloading) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: pct > 0 ? pct : null,
                  minHeight: 7,
                  backgroundColor: AppColors.surface,
                  valueColor: const AlwaysStoppedAnimation(AppColors.blue),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${t('正在下载…')} ${(pct * 100).toStringAsFixed(0)}% · ${fmtSize(state.progress)} / ${fmtSize(state.total)}',
                style: AppText.small,
              ),
              const SizedBox(height: 12),
            ],
            if (state.downloadError != null) ...[
              Text(t(state.downloadError!), style: AppText.small.copyWith(color: AppColors.ink)),
              const SizedBox(height: 10),
            ],
            if (!state.downloading && state.downloadError == null && state.downloadedPath != null && !isIOS)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(t('下载完成，正在安装…'), style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
              ),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: t('稍后再说'),
                    kind: AppButtonKind.outline,
                    onPressed: state.downloading
                        ? null
                        : () {
                            ref.read(updateProvider.notifier).dismiss();
                            Navigator.pop(context);
                          },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: state.downloading
                        ? '${(pct * 100).toStringAsFixed(0)}%'
                        : (state.downloadError != null ? t('重试') : (isIOS ? t('下载') : t('立即更新'))),
                    icon: state.downloading ? null : (isIOS ? Icons.download_rounded : Icons.system_update_alt_rounded),
                    loading: state.downloading || state.installing,
                    onPressed: _startDownload,
                  ),
                ),
              ],
            ),
            if (isIOS || asset == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: TextButton(
                    onPressed: asset == null
                        ? null
                        : () async {
                            await copyText(asset.url);
                            if (context.mounted) showToast(context, t('已复制下载链接'));
                          },
                    child: Text(t('复制下载链接'), style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

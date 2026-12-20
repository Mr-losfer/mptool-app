import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

/// 我的分享：分享记录、浏览/下载统计、取消/恢复/删除。
class SharesPage extends ConsumerStatefulWidget {
  const SharesPage({super.key});

  @override
  ConsumerState<SharesPage> createState() => _SharesPageState();
}

class _SharesPageState extends ConsumerState<SharesPage> {
  String _msg(Object e) => e is ApiException ? e.message : e.toString();
  String get _origin => ref.read(apiProvider).serverUrl;

  Future<void> _revoke(ShareItem s) async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('取消'),
      message: context.t('取消分享「{name}」？\n取消后分享链接立即失效。', args: {'name': s.name}),
      confirmText: context.t('取消'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).post('/api/shares/${s.code}/revoke');
      ref.read(sharesProvider.notifier).refresh();
      if (mounted) showToast(context, context.t('已取消分享'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  Future<void> _restore(ShareItem s) async {
    try {
      await ref.read(apiProvider).post('/api/shares/${s.code}/restore');
      ref.read(sharesProvider.notifier).refresh();
      if (mounted) showToast(context, context.t('已恢复分享'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  Future<void> _remove(ShareItem s) async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('删除'),
      message: context.t('彻底删除「{name}」的分享记录？\n统计与访问流水将一并删除，链接立即失效。', args: {'name': s.name}),
      confirmText: context.t('删除'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).delete('/api/shares/${s.code}');
      ref.read(sharesProvider.notifier).refresh();
      if (mounted) showToast(context, context.t('已删除'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final async = ref.watch(sharesProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.blue,
          backgroundColor: AppColors.white,
          onRefresh: () => ref.read(sharesProvider.notifier).refresh(),
          child: async.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(t, () => ref.read(sharesProvider.notifier).refresh()),
                const LoadingList(count: 4, height: 112),
              ],
            ),
            error: (e, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(t, () => ref.read(sharesProvider.notifier).refresh()),
                ErrorView(message: _msg(e), onRetry: () => ref.read(sharesProvider.notifier).refresh()),
              ],
            ),
            data: (data) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _header(t, () => ref.read(sharesProvider.notifier).refresh()),
                  Row(
                    children: [
                      Expanded(child: StatTile(value: '${data.active}', label: t('进行中'), compact: true, emphasize: true)),
                      const SizedBox(width: 8),
                      Expanded(child: StatTile(value: '${data.visits}', label: t('总浏览'), compact: true)),
                      const SizedBox(width: 8),
                      Expanded(child: StatTile(value: '${data.downloads}', label: t('总下载'), compact: true)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (data.shares.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: EmptyState(
                        icon: Icons.share_outlined,
                        title: t('还没有创建分享'),
                        description: t('在公众号素材或网盘文件的「复制链接」里点「分享」即可生成公开分享页'),
                      ),
                    )
                  else
                    ...data.shares.map((s) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _ShareCard(
                            share: s,
                            fullUrl: '$_origin${s.url}',
                            onCopy: () async {
                              await copyText('$_origin${s.url}');
                              if (context.mounted) showToast(context, context.t('分享链接已复制'));
                            },
                            onRevoke: () => _revoke(s),
                            onRestore: () => _restore(s),
                            onDelete: () => _remove(s),
                          ),
                        )),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(AppStrings t, Future<void> Function() onRefresh) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 0, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('我的分享'), style: AppText.h1),
                const SizedBox(height: 4),
                Text(t('公众号视频与网盘文件的公开分享页，可随时取消'), style: AppText.small),
              ],
            ),
          ),
          IconButton(
            tooltip: t('刷新'),
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 21, color: AppColors.inkSoft),
          ),
        ],
      ),
    );
  }
}

class _ShareCard extends StatelessWidget {
  const _ShareCard({
    required this.share,
    required this.fullUrl,
    required this.onCopy,
    required this.onRevoke,
    required this.onRestore,
    required this.onDelete,
  });

  final ShareItem share;
  final String fullUrl;
  final VoidCallback onCopy;
  final VoidCallback onRevoke;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  IconData _icon() {
    switch (share.ftype) {
      case 'video':
        return Icons.movie_outlined;
      case 'audio':
        return Icons.headphones_outlined;
      case 'image':
        return Icons.image_outlined;
      case 'zip':
        return Icons.folder_zip_outlined;
      case 'apk':
        return Icons.android_rounded;
    }
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final kindLabel = t({
          'video': '视频',
          'audio': '音频',
          'image': '图片',
          'zip': '压缩包',
          'apk': 'APK',
          'file': '文件',
        }[share.ftype] ??
        '文件');
    return Opacity(
      opacity: share.revoked ? 0.62 : 1,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(12)),
                  child: Icon(_icon(), size: 20, color: AppColors.blue),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(share.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong),
                      const SizedBox(height: 3),
                      Text(
                        '${share.size > 0 ? fmtSize(share.size) : '—'} · ${share.code}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.mono.copyWith(fontSize: 11, color: AppColors.faint),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                TagChip(t(share.revoked ? '已取消' : '进行中'), kind: share.revoked ? TagKind.ink : TagKind.blue),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  _Meta(label: t('来源'), value: share.accountName.isEmpty ? '—' : share.accountName),
                  _Meta(label: t('类型'), value: kindLabel),
                  _Meta(label: t('浏览'), value: '${share.visits}'),
                  _Meta(label: t('下载'), value: '${share.downloads}'),
                  if (share.lastVisitIp.isNotEmpty) _Meta(label: t('最近IP'), value: share.lastVisitIp),
                  _Meta(label: t('创建'), value: fmtTime(share.createdAt)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: t('链接'),
                    icon: Icons.copy_rounded,
                    small: true,
                    kind: AppButtonKind.soft,
                    expanded: true,
                    onPressed: onCopy,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: AppButton(
                    label: share.revoked ? t('恢复') : t('取消'),
                    icon: share.revoked ? Icons.restore_rounded : Icons.link_off_rounded,
                    small: true,
                    kind: AppButtonKind.outline,
                    expanded: true,
                    onPressed: share.revoked ? onRestore : onRevoke,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: t('删除'),
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ', style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
        Text(value, style: AppText.mono.copyWith(fontSize: 11.5, color: AppColors.inkSoft)),
      ],
    );
  }
}

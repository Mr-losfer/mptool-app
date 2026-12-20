import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import 'cloud_add_sheet.dart';

/// 我的网盘：账号卡片墙、配额提示、添加 / 编辑 / 重新登录 / 删除。
class CloudsPage extends ConsumerStatefulWidget {
  const CloudsPage({super.key});

  @override
  ConsumerState<CloudsPage> createState() => _CloudsPageState();
}

class _CloudsPageState extends ConsumerState<CloudsPage> {
  String _msg(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _openAdd(CloudsData data, {CloudAccount? edit}) async {
    if (edit == null) {
      if (!data.addEnabled) {
        showToast(context, context.t('管理员已关闭自助添加网盘，请联系管理员'), error: true);
        return;
      }
      final q = data.quota;
      if (!q.exempt && q.ownCount >= q.limit) {
        showToast(context, context.t('已超出{level}网盘次数（上限 {limit} 个），请先开通会员', args: {'level': context.t(q.levelName), 'limit': '${q.limit}'}), error: true);
        context.go('/mine');
        return;
      }
    }
    final changed = await showAppSheet<bool>(
      context,
      builder: (_) => CloudAddSheet(edit: edit, plugins: data.plugins),
    );
    if (changed == true) ref.read(cloudsProvider.notifier).refresh();
  }

  Future<void> _refreshOne(CloudAccount a) async {
    try {
      final d = await ref.read(apiProvider).post('/api/clouds/${a.id}/refresh');
      final acc = CloudAccount.fromJson(asMap(d['account']));
      ref.read(cloudsProvider.notifier).replaceAccount(acc);
      if (mounted) showToast(context, context.t('已重新登录「{name}」', args: {'name': acc.displayName}));
    } catch (e) {
      if (mounted) {
        showToast(context, context.t(_msg(e)), error: true);
        ref.read(cloudsProvider.notifier).refresh();
      }
    }
  }

  Future<void> _removeOne(CloudAccount a) async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('删除'),
      message: context.t(
        '确定删除{plugin}「{name}」？\n\n删除后将从你的账号移除，其播放链接也会失效。\n重新添加同一账号即可恢复。',
        args: {'plugin': context.t(a.pluginName), 'name': a.displayName},
      ),
      confirmText: context.t('删除'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).delete('/api/clouds/${a.id}');
      ref.read(cloudsProvider.notifier).refresh();
      if (mounted) showToast(context, context.t('已删除'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  String _quotaHint(AppStrings t, CloudQuota q) {
    if (q.exempt) return '';
    final level = t(q.levelName);
    if (q.overLimit > 0) {
      return t('当前{level}最多 {limit} 个网盘，已超出 {over} 个，开通会员可继续使用/添加',
          args: {'level': level, 'limit': '${q.limit}', 'over': '${q.overLimit}'});
    }
    if (q.atLimit) {
      return t('当前{level}最多 {limit} 个网盘，已达上限，开通会员可添加更多', args: {'level': level, 'limit': '${q.limit}'});
    }
    return t('当前{level}可添加 {limit} 个网盘（已用 {used}）', args: {'level': level, 'limit': '${q.limit}', 'used': '${q.ownCount}'});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final async = ref.watch(cloudsProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.blue,
          backgroundColor: AppColors.white,
          onRefresh: () => ref.read(cloudsProvider.notifier).refresh(),
          child: async.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(t, null, () => ref.read(cloudsProvider.notifier).refresh()),
                const LoadingList(count: 3, height: 156),
              ],
            ),
            error: (e, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(t, null, () => ref.read(cloudsProvider.notifier).refresh()),
                ErrorView(message: _msg(e), onRetry: () => ref.read(cloudsProvider.notifier).refresh()),
              ],
            ),
            data: (data) {
              final hint = _quotaHint(t, data.quota);
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _header(t, data, () => ref.read(cloudsProvider.notifier).refresh()),
                  if (hint.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: data.quota.atLimit || data.quota.overLimit > 0 ? AppColors.ink : AppColors.blueSoft,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: data.quota.atLimit || data.quota.overLimit > 0 ? Colors.white : AppColors.blue,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hint,
                              style: AppText.small.copyWith(
                                color: data.quota.atLimit || data.quota.overLimit > 0 ? Colors.white : AppColors.blue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (data.quota.atLimit || data.quota.overLimit > 0)
                            GestureDetector(
                              onTap: () => context.go('/mine'),
                              child: Text(t('开通会员'),
                                  style: AppText.small.copyWith(color: Colors.white, fontWeight: FontWeight.w700, decoration: TextDecoration.underline, decorationColor: Colors.white)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (data.accounts.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: EmptyState(
                        icon: Icons.cloud_outlined,
                        title: t('还没有绑定网盘'),
                        description: t('支持天翼云盘、移动云盘等，绑定后可浏览文件并生成直链'),
                        action: data.addEnabled
                            ? AppButton(label: t('添加网盘'), icon: Icons.add_rounded, onPressed: () => _openAdd(data))
                            : null,
                      ),
                    )
                  else ...[
                    ...List.generate(data.accounts.length, (i) {
                      final a = data.accounts[i];
                      final over = !data.quota.exempt && data.quota.overLimit > 0 && i < data.quota.overLimit;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _CloudCard(
                          account: a,
                          overQuota: over,
                          onOpen: () => context.push('/cloudfiles/${a.id}'),
                          onRefresh: () => _refreshOne(a),
                          onEdit: () => _openAdd(data, edit: a),
                          onDelete: () => _removeOne(a),
                        ),
                      );
                    }),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(AppStrings t, CloudsData? data, Future<void> Function() onRefresh) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 4, 0, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('我的网盘'), style: AppText.h1),
                    const SizedBox(height: 4),
                    Text(t('支持天翼云盘、移动云盘等，绑定后可浏览文件并生成直链'), style: AppText.small),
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
        ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('添加网盘'),
                icon: Icons.add_rounded,
                onPressed: data == null ? null : () => _openAdd(data),
              ),
            ),
          ],
        ),
        if (data != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: StatTile(value: '${data.drives}', label: t('网盘数'), compact: true)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: '${data.files}', label: t('文件数'), compact: true)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: '${data.expired}', label: t('登录失效'), compact: true, emphasize: data.expired > 0)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: '${data.resolveToday}', label: t('今日解析'), compact: true)),
            ],
          ),
        ],
      ],
    );
  }
}

class _CloudCard extends StatelessWidget {
  const _CloudCard({
    required this.account,
    required this.overQuota,
    required this.onOpen,
    required this.onRefresh,
    required this.onEdit,
    required this.onDelete,
  });

  final CloudAccount account;
  final bool overQuota;
  final VoidCallback onOpen;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final pct = account.capacity > 0 ? (account.used / account.capacity).clamp(0.0, 1.0) : 0.0;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpen,
            child: Row(
              children: [
                AppAvatar(name: account.displayName, imageUrl: account.avatar, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(account.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h3),
                          ),
                          const SizedBox(width: 6),
                          TagChip(t(account.pluginName), kind: TagKind.neutral),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        account.username.isEmpty ? '—' : account.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.small,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TagChip(t(account.isActive ? '正常' : '已失效'), kind: account.isActive ? TagKind.blue : TagKind.ink),
                    if (overQuota) ...[
                      const SizedBox(height: 4),
                      TagChip(t('已超出'), kind: TagKind.ink),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (account.capacity > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 6,
                      backgroundColor: AppColors.surface,
                      valueColor: AlwaysStoppedAnimation(pct > 0.9 ? AppColors.ink : AppColors.blue),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  t('已用 {used} / {total}', args: {'used': fmtSize(account.used), 'total': fmtSize(account.capacity)}),
                  style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${account.fileCount}', style: AppText.bodyStrong.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                      Text(t('文件数'), style: AppText.tiny),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${account.resolveToday}', style: AppText.bodyStrong.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                      Text(t('今日解析'), style: AppText.tiny),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fmtCheckTime(account.lastCheckAt), style: AppText.bodyStrong.copyWith(fontSize: 13)),
                      Text(t('最近检查'), style: AppText.tiny),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!account.isActive && account.statusMsg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(t(account.statusMsg), style: AppText.tiny.copyWith(color: AppColors.ink)),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('打开'),
                  icon: Icons.folder_open_rounded,
                  small: true,
                  kind: AppButtonKind.soft,
                  expanded: true,
                  onPressed: onOpen,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: AppButton(
                  label: t('重新登录'),
                  icon: Icons.login_rounded,
                  small: true,
                  kind: AppButtonKind.outline,
                  expanded: true,
                  onPressed: onRefresh,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: AppButton(
                  label: t('编辑'),
                  icon: Icons.edit_outlined,
                  small: true,
                  kind: AppButtonKind.outline,
                  expanded: true,
                  onPressed: onEdit,
                ),
              ),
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
    );
  }
}

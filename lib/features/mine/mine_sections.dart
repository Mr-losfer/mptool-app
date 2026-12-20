import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets.dart';

/// 套餐对比区（免费档 + 可购套餐）。
class PlansSection extends StatelessWidget {
  const PlansSection({
    super.key,
    required this.plans,
    required this.freePlan,
    required this.quota,
    required this.buyingId,
    required this.onBuy,
  });

  final List<Plan> plans;
  final Plan? freePlan;
  final QuotaInfo quota;
  final int? buyingId;
  final ValueChanged<Plan> onBuy;

  bool _isCurrent(Plan p) => p.level.toLowerCase() == (quota.level.isEmpty ? 'free' : quota.level.toLowerCase());

  String _fmtLimit(AppStrings t, int v) => v > 0 ? '$v ${t('次')}' : t('不限');
  String _fmtCount(AppStrings t, int v) => v >= 999 ? t('不限') : '$v ${t('个')}';

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final all = <Plan>[
      if (freePlan != null) freePlan!,
      ...plans,
    ];
    if (all.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Center(child: Text(t('暂无可购套餐'), style: AppText.small)),
      );
    }
    return Column(
      children: all.map((p) {
        final current = _isCurrent(p);
        final isFree = p.level.toLowerCase() == 'free';
        final desc = p.description.isNotEmpty
            ? p.description
            : (isFree ? t('注册即用，适合轻度体验') : t('{days} 天会员，限流与资源位同步提升', args: {'days': '${p.days}'}));
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            padding: const EdgeInsets.all(14),
            color: current ? AppColors.blueSoft.withValues(alpha: 0.55) : AppColors.white,
            borderColor: current ? AppColors.blue : AppColors.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h3),
                    ),
                    TagChip(p.level.toUpperCase(), kind: isFree ? TagKind.neutral : TagKind.blue),
                    if (current) ...[
                      const SizedBox(width: 6),
                      TagChip(t('当前套餐'), kind: TagKind.ink),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(t(desc), style: AppText.small),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('¥${p.price}', style: AppText.h1.copyWith(color: AppColors.blue, fontSize: 22)),
                    if (p.originalPrice.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text('¥${p.originalPrice}',
                            style: AppText.tiny.copyWith(decoration: TextDecoration.lineThrough, fontWeight: FontWeight.w400)),
                      ),
                    ],
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text('/ ${p.days > 0 ? t('{d} 天', args: {'d': '${p.days}'}) : t('永久')}', style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
                  child: Column(
                    children: [
                      _feat(t('每分钟请求'), _fmtLimit(t, p.rpm)),
                      _feat(t('今日请求'), _fmtLimit(t, p.rpd)),
                      _feat(t('每月请求'), _fmtLimit(t, p.rm)),
                      _feat(t('可绑定网盘'), _fmtCount(t, p.maxClouds)),
                      _feat(t('可绑定公众号'), _fmtCount(t, p.maxAccounts)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: current
                      ? t('当前使用中')
                      : (p.id == 0 ? t('免费档无需购买') : (buyingId == p.id ? t('创建中…') : t('立即购买'))),
                  kind: current ? AppButtonKind.soft : AppButtonKind.primary,
                  expanded: true,
                  loading: buyingId == p.id,
                  onPressed: current || p.id == 0 ? null : () => onBuy(p),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _feat(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(k, style: AppText.small)),
          Text(v, style: AppText.bodyStrong.copyWith(fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// 接口密钥区：播放器 Key 与管理 API Key。
class KeysSection extends StatelessWidget {
  const KeysSection({
    super.key,
    required this.user,
    required this.busy,
    required this.onCopy,
    required this.onResetPlayerKey,
    required this.onResetApiKey,
  });

  final AppUser user;
  final bool busy;
  final ValueChanged<String> onCopy;
  final VoidCallback onResetPlayerKey;
  final VoidCallback onResetApiKey;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    if (user.playerKey.isEmpty && user.apiKey.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        if (user.playerKey.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _KeyCard(
              title: t('播放器 Key'),
              chip: t('只读播放'),
              desc: t('用于 /{key}/wxv?id=wxv_xxx。资源复制、批量导出生成的链接都带它，发给播放器或朋友不会暴露管理权限。重置后旧播放链接失效。'),
              keyText: user.playerKey,
              busy: busy,
              onCopy: () => onCopy(user.playerKey),
              onReset: onResetPlayerKey,
            ),
          ),
        if (user.apiKey.isNotEmpty)
          _KeyCard(
            title: t('管理 API Key'),
            chip: t('管理专用'),
            desc: t('只用于管理类操作（如 /api/accounts/open/add 添加公众号）。不要拼进播放链接；泄露后立即重置，不影响播放器 Key。'),
            keyText: user.apiKey,
            busy: busy,
            onCopy: () => onCopy(user.apiKey),
            onReset: onResetApiKey,
          ),
      ],
    );
  }
}

class _KeyCard extends StatelessWidget {
  const _KeyCard({
    required this.title,
    required this.chip,
    required this.desc,
    required this.keyText,
    required this.busy,
    required this.onCopy,
    required this.onReset,
  });

  final String title;
  final String chip;
  final String desc;
  final String keyText;
  final bool busy;
  final VoidCallback onCopy;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 17, color: AppColors.blue),
              const SizedBox(width: 6),
              Expanded(child: Text(title, style: AppText.h3)),
              TagChip(chip, kind: TagKind.blue),
            ],
          ),
          const SizedBox(height: 6),
          Text(t(desc), style: AppText.small.copyWith(height: 1.55)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: SelectableText(keyText, style: AppText.mono.copyWith(fontSize: 11.5, color: AppColors.ink)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppButton(label: t('复制'), icon: Icons.copy_rounded, small: true, kind: AppButtonKind.soft, expanded: true, onPressed: onCopy),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(label: t('重置'), icon: Icons.refresh_rounded, small: true, kind: AppButtonKind.outline, expanded: true, onPressed: busy ? null : onReset),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

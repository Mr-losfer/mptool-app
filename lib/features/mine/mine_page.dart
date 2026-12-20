import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/update/update_service.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../update/update_sheet.dart';
import 'mine_sections.dart';
import 'mine_sheets.dart';

/// 我的：个人资料、配额、套餐、密钥、工具入口、账号安全、更新与关于。
class MinePage extends ConsumerStatefulWidget {
  const MinePage({super.key});

  @override
  ConsumerState<MinePage> createState() => _MinePageState();
}

class _MinePageState extends ConsumerState<MinePage> {
  List<Plan> _plans = [];
  Plan? _freePlan;
  int? _buyingId;
  String _version = AppConfig.appVersion;
  bool _checkingUpdate = false;

  final _oldPwCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();
  final _bindEmailCtrl = TextEditingController();
  final _bindPassCtrl = TextEditingController();
  bool _pwBusy = false;
  bool _keyBusy = false;

  @override
  void initState() {
    super.initState();
    _loadPlans();
    _loadVersion();
  }

  @override
  void dispose() {
    _oldPwCtrl.dispose();
    _newPwCtrl.dispose();
    _bindEmailCtrl.dispose();
    _bindPassCtrl.dispose();
    super.dispose();
  }

  String _msg(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      if (info.version.isNotEmpty) setState(() => _version = info.version);
    } catch (_) {/* 使用默认版本号 */}
  }

  Future<void> _loadPlans() async {
    try {
      final d = await ref.read(apiProvider).get('/api/plans');
      if (!mounted) return;
      final data = PlansData.fromJson(d);
      setState(() {
        _plans = data.plans;
        _freePlan = data.free;
      });
    } catch (_) {/* 套餐失败不影响其它区块 */}
  }

  Future<void> _copy(String text, String label) async {
    if (text.isEmpty) return;
    await copyText(text);
    if (mounted) showToast(context, '$label ${context.t('已复制')}');
  }

  Future<void> _regenKey({required bool player}) async {
    if (_keyBusy) return;
    final t = context.l;
    final ok = await showConfirmDialog(
      context,
      title: player ? t('重置') : t('重置'),
      message: t(player
          ? '重置后所有旧播放链接立即失效（管理 API Key 不受影响），确定重置？'
          : '重置后旧 API Key 立即失效，已对接的程序需要换新 Key（播放器 Key 不受影响），确定重置？'),
      confirmText: t('重置'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _keyBusy = true);
    try {
      await ref.read(apiProvider).post(player ? '/api/auth/playerkey/regenerate' : '/api/auth/apikey/regenerate');
      await ref.read(meProvider.notifier).refresh();
      if (mounted) showToast(context, t(player ? '播放器 Key 已重置，请重新复制播放链接' : 'API Key 已重置'));
    } catch (e) {
      if (mounted) showToast(context, t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _savePassword() async {
    if (_pwBusy) return;
    final t = context.l;
    final oldPw = _oldPwCtrl.text;
    final newPw = _newPwCtrl.text;
    if (oldPw.isEmpty) {
      showToast(context, '${t('原密码')} ${t('必填')}', error: true);
      return;
    }
    if (newPw.length < 6) {
      showToast(context, t('密码至少 6 位'), error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _pwBusy = true);
    try {
      await ref.read(apiProvider).post('/api/auth/password', {'old_password': oldPw, 'new_password': newPw});
      _oldPwCtrl.clear();
      _newPwCtrl.clear();
      if (mounted) showToast(context, t('密码已保存'));
    } catch (e) {
      if (mounted) showToast(context, t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _pwBusy = false);
    }
  }

  Future<void> _bindEmail() async {
    if (_pwBusy) return;
    final t = context.l;
    final email = _bindEmailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      showToast(context, t('请输入正确的邮箱'), error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _pwBusy = true);
    try {
      await ref.read(apiProvider).post('/api/auth/bind-email', {'email': email, 'password': _bindPassCtrl.text});
      _bindEmailCtrl.clear();
      _bindPassCtrl.clear();
      await ref.read(meProvider.notifier).refresh();
      if (mounted) showToast(context, t('邮箱已绑定'));
    } catch (e) {
      if (mounted) showToast(context, t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _pwBusy = false);
    }
  }

  Future<void> _unlinkLosfer() async {
    final t = context.l;
    final ok = await showConfirmDialog(
      context,
      title: t('解除绑定'),
      message: t('确定解除 Losfer 账号绑定？\n解除后需重新扫码才能恢复关联。'),
      confirmText: t('解除绑定'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).post('/api/auth/losfer/unlink');
      await ref.read(meProvider.notifier).refresh();
      if (mounted) showToast(context, t('已解除绑定'));
    } catch (e) {
      if (mounted) showToast(context, t(_msg(e)), error: true);
    }
  }

  Future<void> _logout() async {
    final t = context.l;
    final ok = await showConfirmDialog(context, title: t('退出登录'), message: t('确定退出当前账号？'), confirmText: t('退出登录'), danger: true);
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).post('/api/auth/logout');
    } catch (_) {/* 忽略退出请求失败，本地始终清理登录态 */}
    await ref.read(settingsProvider.notifier).clearToken();
    ref.invalidate(meProvider);
    ref.invalidate(wxAccountsProvider);
    ref.invalidate(cloudsProvider);
    ref.invalidate(sharesProvider);
    if (mounted) context.go('/login');
  }

  Future<void> _buy(Plan p) async {
    if (_buyingId != null) return;
    final t = context.l;
    setState(() => _buyingId = p.id);
    try {
      final d = await ref.read(apiProvider).post('/api/orders', {'plan_id': p.id});
      final orderNo = asStr(d['order_no']);
      final payUrl = asStr(d['pay_url']);
      if (payUrl.isEmpty || orderNo.isEmpty) {
        showToast(context, t('订单已创建'));
        return;
      }
      if (!mounted) return;
      await showPaySheet(context, ref, orderNo: orderNo, payUrl: payUrl);
    } catch (e) {
      if (mounted) showToast(context, t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _buyingId = null);
    }
  }

  Future<void> _checkUpdate() async {
    if (_checkingUpdate) return;
    final t = context.l;
    setState(() => _checkingUpdate = true);
    final has = await ref.read(updateProvider.notifier).check();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    if (has) {
      showUpdateSheet(context);
    } else {
      final err = ref.read(updateProvider).error;
      showToast(context, err != null ? t(err) : t('已是最新版本'), error: err != null);
    }
  }

  Future<void> _openSite() async {
    try {
      await launchUrl(Uri.parse(AppConfig.officialSite), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showToast(context, context.t('无法打开链接'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final async = ref.watch(meProvider);
    final updateState = ref.watch(updateProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: async.when(
          loading: () => ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(2, 4, 0, 14), child: Text(t('我的'), style: AppText.h1)),
              const LoadingList(count: 3, height: 130),
            ],
          ),
          error: (e, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(2, 4, 0, 14), child: Text(t('我的'), style: AppText.h1)),
              ErrorView(message: _msg(e), onRetry: () => ref.read(meProvider.notifier).refresh()),
            ],
          ),
          data: (me) => RefreshIndicator(
            color: AppColors.blue,
            backgroundColor: AppColors.white,
            onRefresh: () async {
              await ref.read(meProvider.notifier).refresh();
              _loadPlans();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 0, 14),
                  child: Text(t('我的'), style: AppText.h1),
                ),
                _buildHero(t, me),
                const SizedBox(height: 22),
                SectionTitle(
                  t('本期配额'),
                  subtitle: me.quota.exempt ? t('管理员账号不受限流约束') : t('限流按分钟 / 日 / 月三层计算，配额用尽会返回 429'),
                ),
                _buildQuota(t, me.quota),
                const SizedBox(height: 22),
                SectionTitle(
                  t('套餐对比'),
                  subtitle: t('资源数量 0 表示不分配，999 表示不限；限流参数 0 表示不限制；到期时间在现有基础上叠加'),
                ),
                PlansSection(
                  plans: _plans,
                  freePlan: _freePlan,
                  quota: me.quota,
                  buyingId: _buyingId,
                  onBuy: _buy,
                ),
                const SizedBox(height: 10),
                SectionTitle(
                  t('接口密钥'),
                  subtitle: t('播放链接只用播放器 Key；管理 Key 永远不会出现在复制出来的链接里'),
                ),
                KeysSection(
                  user: me.user,
                  busy: _keyBusy,
                  onCopy: (v) => _copy(v, t('已复制')),
                  onResetPlayerKey: () => _regenKey(player: true),
                  onResetApiKey: () => _regenKey(player: false),
                ),
                const SizedBox(height: 22),
                SectionTitle(t('分享与工具')),
                _EntryCard(
                  icon: Icons.share_outlined,
                  title: t('我的分享'),
                  desc: t('查看与管理已创建的公开分享'),
                  onTap: () => context.go('/shares'),
                ),
                const SizedBox(height: 10),
                _EntryCard(
                  icon: Icons.download_outlined,
                  title: t('任务中心'),
                  desc: t('导出与解析任务进度'),
                  onTap: () => context.push('/tasks'),
                ),
                if (me.user.isAdmin || me.user.isSuper) ...[
                  const SizedBox(height: 10),
                  _EntryCard(
                    icon: Icons.admin_panel_settings_outlined,
                    title: t('管理后台'),
                    desc: t('在内置浏览器中打开站点管理后台'),
                    onTap: () => context.push('/admin'),
                  ),
                ],
                const SizedBox(height: 22),
                SectionTitle(t('账号与安全'), subtitle: t('密码与邮箱仅用于登录和失效提醒')),
                _buildSecurityCard(t, me.user),
                const SizedBox(height: 12),
                _buildBindCard(t, me.user),
                const SizedBox(height: 22),
                SectionTitle(t('关于与更新')),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Column(
                    children: [
                      InfoRow(label: '当前版本', value: 'v$_version'),
                      const Divider(height: 1),
                      InfoRow(
                        label: '官方站点',
                        value: AppConfig.officialSite.replaceFirst('https://', ''),
                        valueColor: AppColors.blue,
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: AppButton(
                                    label: updateState.hasUpdate ? t('发现新版本') : t('检查更新'),
                                    icon: Icons.system_update_rounded,
                                    kind: updateState.hasUpdate ? AppButtonKind.primary : AppButtonKind.outline,
                                    small: true,
                                    expanded: true,
                                    loading: _checkingUpdate,
                                    onPressed: updateState.hasUpdate ? () => showUpdateSheet(context) : _checkUpdate,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: AppButton(
                                    label: t('切换语言'),
                                    icon: Icons.translate_rounded,
                                    kind: AppButtonKind.outline,
                                    small: true,
                                    expanded: true,
                                    onPressed: () => showLanguageSheet(context, ref),
                                  ),
                                ),
                              ],
                            ),
                            if (updateState.hasUpdate && updateState.info != null) ...[
                              const SizedBox(height: 8),
                              GestureDetector(
                                onTap: () => showUpdateSheet(context),
                                child: Text(
                                  t('新版本 {v} 已发布', args: {'v': updateState.info!.tag}),
                                  textAlign: TextAlign.center,
                                  style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                AppButton(
                  label: t('退出登录'),
                  icon: Icons.logout_rounded,
                  kind: AppButtonKind.outline,
                  expanded: true,
                  onPressed: _logout,
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text('LS素材助手 · LOSFER STUDIO', style: AppText.tiny.copyWith(letterSpacing: 0.6)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero(AppStrings t, MeData me) {
    final u = me.user;
    final q = me.quota;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppAvatar(name: u.displayName, imageUrl: u.losferAvatar, size: 56, radius: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            u.nickname.isEmpty ? t('未设置昵称') : u.nickname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.h2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        if (u.isAdmin) TagChip(t('管理员'), kind: TagKind.ink),
                        if (u.isSuper) TagChip(t('超级权限'), kind: TagKind.ink),
                        if (u.isVip) TagChip(t('会员'), kind: TagKind.blue),
                        if (u.losferBound) TagChip(t('Losfer 已绑定'), kind: TagKind.blue),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            u.email.isEmpty ? t('未绑定邮箱') : u.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.small,
                          ),
                        ),
                        if (u.email.isNotEmpty)
                          GestureDetector(
                            onTap: () => showEmailChangeSheet(context, ref),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              child: Text(t('修改邮箱'),
                                  style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          TagChip(t(q.levelLabel.isEmpty ? '免费用户' : q.levelLabel), kind: u.isVip ? TagKind.blue : TagKind.neutral),
                          if (u.isVip && u.vipUntil != null) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${fmtDate(u.vipUntil)} ${t('到期')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        u.isVip ? t('会员') : t('升级解锁更高配额'),
                        style: AppText.tiny.copyWith(fontWeight: FontWeight.w400, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                AppButton(
                  label: t('升级 / 续费'),
                  icon: Icons.workspace_premium_outlined,
                  small: true,
                  onPressed: () {
                    final target = _plans.isNotEmpty ? _plans.first : null;
                    if (target != null) {
                      _buy(target);
                    } else {
                      showToast(context, t('暂无可购套餐'), error: true);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (!u.losferBound)
                Expanded(
                  child: AppButton(
                    label: t('扫码绑定 Losfer'),
                    icon: Icons.qr_code_2_rounded,
                    small: true,
                    kind: AppButtonKind.soft,
                    expanded: true,
                    onPressed: () => showLosferBindSheet(context, ref),
                  ),
                )
              else
                Expanded(
                  child: AppButton(
                    label: t('解除绑定'),
                    icon: Icons.link_off_rounded,
                    small: true,
                    kind: AppButtonKind.outline,
                    expanded: true,
                    onPressed: _unlinkLosfer,
                  ),
                ),
              if (u.isAdmin || u.isSuper) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: t('管理后台'),
                    icon: Icons.admin_panel_settings_outlined,
                    small: true,
                    kind: AppButtonKind.outline,
                    expanded: true,
                    onPressed: () => context.push('/admin'),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            t('绑定后可用 Losfer 扫码直接登录'),
            style: AppText.tiny.copyWith(fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }

  Widget _buildQuota(AppStrings t, QuotaInfo q) {
    final unlimitedAll = q.exempt;
    String ratio(int used, int limit) => unlimitedAll ? t('不限') : '$used / ${limit > 0 ? limit : '∞'}';
    double frac(int used, int limit) => unlimitedAll || limit <= 0 ? 0 : (used / limit).clamp(0.0, 1.0);

    final cells = <_QuotaCell>[
      _QuotaCell(t('每分钟请求'), unlimitedAll || q.rpm <= 0 ? t('不限') : '${q.rpm} ${t('次/分钟')}', 0),
      _QuotaCell(t('今日请求'), ratio(q.dayUsed, q.dayLimit > 0 ? q.dayLimit : q.rpd), frac(q.dayUsed, q.dayLimit > 0 ? q.dayLimit : q.rpd)),
      _QuotaCell(t('本月请求'), ratio(q.monthUsed, q.monthLimit > 0 ? q.monthLimit : q.rm), frac(q.monthUsed, q.monthLimit > 0 ? q.monthLimit : q.rm)),
      _QuotaCell(t('已绑定网盘'), ratio(q.usedClouds, q.maxClouds), frac(q.usedClouds, q.maxClouds)),
      _QuotaCell(t('已绑定公众号'), ratio(q.usedAccounts, q.maxAccounts), frac(q.usedAccounts, q.maxAccounts)),
    ];

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final w = (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: cells.map((c) {
                  return Container(
                    width: w,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.label, style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                        const SizedBox(height: 4),
                        Text(c.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong.copyWith(fontSize: 15)),
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: c.frac,
                            minHeight: 5,
                            backgroundColor: AppColors.border,
                            valueColor: AlwaysStoppedAnimation(c.frac >= 0.8 ? AppColors.ink : AppColors.blue),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            t('播放接口的计数按「播放器 Key 所属账号」统计；管理接口按「管理 API Key」统计，两者共用同一份套餐额度。'),
            style: AppText.tiny.copyWith(fontWeight: FontWeight.w400, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard(AppStrings t, AppUser user) {
    if (!user.hasPassword) {
      return AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('绑定邮箱并设置密码'), style: AppText.h3),
            const SizedBox(height: 6),
            Text(t('扫码注册的账号建议绑定 QQ 邮箱并设置密码，方便后续登录与接收公众号失效提醒。'), style: AppText.small),
            const SizedBox(height: 12),
            AppTextField(
              controller: _bindEmailCtrl,
              label: t('QQ 邮箱'),
              hint: '123456789Put',
              keyboardType: TextInputType.emailAddress,
              prefixIcon: Icons.alternate_email_rounded,
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _bindPassCtrl,
              label: t('设置密码（选填）'),
              hint: t('至少 6 位'),
              prefixIcon: Icons.lock_outline_rounded,
              obscure: true,
            ),
            const SizedBox(height: 14),
            AppButton(label: t('绑定邮箱'), expanded: true, loading: _pwBusy, onPressed: _bindEmail),
          ],
        ),
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('修改密码'), style: AppText.h3),
          const SizedBox(height: 12),
          AppTextField(
            controller: _oldPwCtrl,
            label: t('原密码'),
            prefixIcon: Icons.lock_outline_rounded,
            obscure: true,
            autofillHints: const [AutofillHints.password],
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _newPwCtrl,
            label: t('新密码'),
            hint: t('至少 6 位'),
            prefixIcon: Icons.lock_reset_rounded,
            obscure: true,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _savePassword(),
          ),
          const SizedBox(height: 14),
          AppButton(label: _pwBusy ? t('请稍候…') : t('保存新密码'), expanded: true, loading: _pwBusy, onPressed: _savePassword),
        ],
      ),
    );
  }

  Widget _buildBindCard(AppStrings t, AppUser user) {
    final role = user.isAdmin ? t('管理员') : (user.isSuper ? t('超级账号') : t('普通用户'));
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoRow(label: '登录邮箱', value: user.email.isEmpty ? t('未绑定') : user.email),
          const Divider(height: 1),
          InfoRow(label: 'Losfer 账号', value: user.losferBound ? (user.losferNickname.isEmpty ? t('已绑定') : user.losferNickname) : t('未绑定')),
          const Divider(height: 1),
          InfoRow(label: '账号角色', value: role),
          const Divider(height: 1),
          InfoRow(label: '当前版本', value: 'v$_version'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (user.email.isNotEmpty)
                AppButton(
                  label: t('修改邮箱'),
                  icon: Icons.email_outlined,
                  small: true,
                  kind: AppButtonKind.outline,
                  onPressed: () => showEmailChangeSheet(context, ref),
                ),
              if (!user.losferBound)
                AppButton(
                  label: t('扫码绑定 Losfer'),
                  icon: Icons.qr_code_2_rounded,
                  small: true,
                  kind: AppButtonKind.outline,
                  onPressed: () => showLosferBindSheet(context, ref),
                ),
              AppButton(
                label: t('官方站点'),
                icon: Icons.public_rounded,
                small: true,
                kind: AppButtonKind.outline,
                onPressed: _openSite,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuotaCell {
  _QuotaCell(this.label, this.value, this.frac);
  final String label;
  final String value;
  final double frac;
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.icon, required this.title, required this.desc, required this.onTap});

  final IconData icon;
  final String title;
  final String desc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: AppColors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong),
                const SizedBox(height: 2),
                Text(desc, style: AppText.small),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.faint),
        ],
      ),
    );
  }
}

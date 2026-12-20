import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/native.dart';
import '../../core/network/api_client.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

/// 首次启动引导：① 选择语言 ② 配置服务器 ③ 权限与协议。
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> with WidgetsBindingObserver {
  final _pageController = PageController();
  final _serverCtrl = TextEditingController();
  int _page = 0;

  bool _testing = false;
  String? _testOk;
  String? _testErr;

  bool _notifOn = false;
  bool _installOn = true;
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _serverCtrl.text = ref.read(settingsProvider).serverUrl;
    _refreshPermissions();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final n = await NativeBridge.areNotificationsEnabled();
    final i = await NativeBridge.canInstallPackages();
    if (!mounted) return;
    setState(() {
      _notifOn = n;
      _installOn = i;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _serverCtrl.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    if (page == 2) {
      final url = SettingsController.normalizeServer(_serverCtrl.text);
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        showToast(context, context.t('服务器的协议需以 http:// 或 https:// 开头'), error: true);
        return;
      }
      ref.read(settingsProvider.notifier).setServer(url);
      _refreshPermissions();
    }
    setState(() => _page = page);
    _pageController.animateToPage(page, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    final url = SettingsController.normalizeServer(_serverCtrl.text);
    if (url.isEmpty) {
      showToast(context, context.t('请输入服务器地址'), error: true);
      return;
    }
    setState(() {
      _testing = true;
      _testOk = null;
      _testErr = null;
    });
    try {
      final res = await ApiClient.probe(url);
      final system = res['system']?.toString() ?? 'mptool';
      final version = res['version']?.toString() ?? '';
      if (!mounted) return;
      setState(() {
        _testOk = '$system${version.isEmpty ? '' : ' · $version'}';
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : e.toString();
      setState(() => _testErr = msg);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _finish() async {
    if (!_agreed) {
      showToast(context, context.t('请先阅读并同意用户协议与隐私说明'), error: true);
      return;
    }
    await ref.read(settingsProvider.notifier).setServer(SettingsController.normalizeServer(_serverCtrl.text));
    await ref.read(settingsProvider.notifier).completeOnboarding();
    if (mounted) context.go('/login');
  }

  Future<void> _skip() async {
    await ref.read(settingsProvider.notifier).setServer(SettingsController.normalizeServer(_serverCtrl.text));
    await ref.read(settingsProvider.notifier).completeOnboarding();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider.select((s) => s.lang));
    final t = context.l;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            // 顶部：品牌小标 + 跳过
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset('assets/img/logo.png', width: 32, height: 32, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 10),
                  Text(t('LS素材助手'), style: AppText.h3),
                  const Spacer(),
                  if (_page < 2)
                    TextButton(
                      onPressed: _skip,
                      style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                      child: Text(t('跳过')),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _LanguagePage(
                    current: lang,
                    onSelect: (l) => ref.read(settingsProvider.notifier).setLang(l),
                  ),
                  _ServerPage(
                    controller: _serverCtrl,
                    testing: _testing,
                    okText: _testOk,
                    errText: _testErr,
                    onTest: _testConnection,
                    onUseDefault: () {
                      _serverCtrl.text = AppConfig.defaultServer;
                      setState(() {
                        _testOk = null;
                        _testErr = null;
                      });
                    },
                  ),
                  _PermissionPage(
                    notifOn: _notifOn,
                    installOn: _installOn,
                    agreed: _agreed,
                    onAgree: (v) => setState(() => _agreed = v),
                    onRequestNotif: () async {
                      final ok = await NativeBridge.requestNotificationPermission();
                      await _refreshPermissions();
                      if (!ok && mounted) showToast(context, context.t('已拒绝通知权限'), error: true);
                    },
                    onOpenInstall: () async {
                      await NativeBridge.openInstallPermissionSettings();
                    },
                  ),
                ],
              ),
            ),
            // 底部：指示点 + 主按钮
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 22 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: active ? AppColors.blue : AppColors.borderStrong,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (_page > 0) ...[
                        AppButton(
                          label: t('上一步'),
                          kind: AppButtonKind.outline,
                          onPressed: () => _goTo(_page - 1),
                          height: 50,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: AppButton(
                          label: _page == 2 ? t('同意并继续') : t('下一步'),
                          icon: _page == 2 ? Icons.check_rounded : null,
                          height: 50,
                          onPressed: _page == 2 ? _finish : () => _goTo(_page + 1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.title, required this.subtitle});

  final String step;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(step, style: AppText.tiny.copyWith(color: AppColors.blue, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
          const SizedBox(height: 10),
          Text(title, style: AppText.display.copyWith(fontSize: 24)),
          const SizedBox(height: 8),
          Text(subtitle, style: AppText.body.copyWith(color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _LanguagePage extends StatelessWidget {
  const _LanguagePage({required this.current, required this.onSelect});

  final AppLang current;
  final ValueChanged<AppLang> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _StepHeader(step: '01 / 03', title: t('选择语言'), subtitle: t('选择界面显示语言，后续可在「我的」中随时切换')),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: AppLang.values.map((l) {
              final active = l.code == current.code;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: active ? AppColors.blueSoft : AppColors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: active ? AppColors.blue : AppColors.border, width: active ? 1.6 : 1),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: () => onSelect(l),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.label,
                                    textDirection: l.rtl ? TextDirection.rtl : TextDirection.ltr,
                                    style: AppText.h2.copyWith(
                                      fontSize: 19,
                                      fontFamily: l.code == 'zh' ? null : 'Alkatip',
                                      color: active ? AppColors.blue : AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(l.nativeName, style: AppText.small),
                                ],
                              ),
                            ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: active ? AppColors.blue : Colors.transparent,
                                border: Border.all(color: active ? AppColors.blue : AppColors.borderStrong, width: 1.5),
                              ),
                              child: active ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _ServerPage extends StatelessWidget {
  const _ServerPage({
    required this.controller,
    required this.testing,
    required this.okText,
    required this.errText,
    required this.onTest,
    required this.onUseDefault,
  });

  final TextEditingController controller;
  final bool testing;
  final String? okText;
  final String? errText;
  final VoidCallback onTest;
  final VoidCallback onUseDefault;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _StepHeader(step: '02 / 03', title: t('配置服务器'), subtitle: t('用于连接您的 mptool 后端服务')),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.dns_outlined, size: 19, color: AppColors.blue),
                        const SizedBox(width: 8),
                        Text(t('服务器地址'), style: AppText.bodyStrong),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: controller,
                      hint: 'https://mp.losfer.top',
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.done,
                      prefixIcon: Icons.link_rounded,
                      mono: true,
                      onSubmitted: (_) => onTest(),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TagChip(
                          t('使用默认地址'),
                          kind: TagKind.blue,
                          icon: Icons.auto_awesome_outlined,
                          onTap: onUseDefault,
                        ),
                        TagChip(AppConfig.defaultServer, kind: TagKind.neutral, onTap: () => controller.text = AppConfig.defaultServer),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AppButton(
                      label: t('测试连接'),
                      icon: Icons.wifi_tethering_rounded,
                      kind: AppButtonKind.outline,
                      loading: testing,
                      expanded: true,
                      onPressed: onTest,
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: okText != null
                          ? Padding(
                              key: const ValueKey('ok'),
                              padding: const EdgeInsets.only(top: 12),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(AppRadius.sm)),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle_rounded, size: 17, color: AppColors.blue),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${t('连接成功')} · $okText',
                                        style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : errText != null
                              ? Padding(
                                  key: const ValueKey('err'),
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.error_outline_rounded, size: 17, color: AppColors.ink),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text('${t('连接失败')} · ${t(errText!)}', style: AppText.small.copyWith(color: AppColors.ink)),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('支持自部署的 mptool 站点，格式为 http(s)://域名或 IP:端口，按需填写'),
                        style: AppText.small,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PermissionPage extends StatelessWidget {
  const _PermissionPage({
    required this.notifOn,
    required this.installOn,
    required this.agreed,
    required this.onAgree,
    required this.onRequestNotif,
    required this.onOpenInstall,
  });

  final bool notifOn;
  final bool installOn;
  final bool agreed;
  final ValueChanged<bool> onAgree;
  final VoidCallback onRequestNotif;
  final VoidCallback onOpenInstall;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final isAndroid = NativeBridge.isAndroid;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _StepHeader(step: '03 / 03', title: t('权限与准备'), subtitle: t('按需授权，随时可在系统设置中调整')),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              _PermissionTile(
                icon: Icons.notifications_none_rounded,
                title: t('通知权限'),
                desc: t('接收公众号失效、网盘异常等提醒'),
                granted: notifOn,
                actionLabel: notifOn ? t('已授权') : t('去授权'),
                onAction: notifOn ? null : onRequestNotif,
              ),
              if (isAndroid)
                _PermissionTile(
                  icon: Icons.install_mobile_rounded,
                  title: t('安装权限'),
                  desc: t('用于应用内下载并安装新版本'),
                  granted: installOn,
                  actionLabel: installOn ? t('已授权') : t('去开启'),
                  onAction: installOn ? null : onOpenInstall,
                ),
              _PermissionTile(
                icon: Icons.language_rounded,
                title: t('网络权限'),
                desc: t('用于访问服务器与检查更新'),
                granted: true,
                actionLabel: t('系统自带，无需授权'),
                onAction: null,
              ),
              const SizedBox(height: 6),
              AppCard(
                padding: const EdgeInsets.all(14),
                onTap: () => onAgree(!agreed),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: agreed ? AppColors.blue : AppColors.white,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: agreed ? AppColors.blue : AppColors.borderStrong, width: 1.5),
                      ),
                      child: agreed ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('用户协议与隐私'), style: AppText.bodyStrong),
                          const SizedBox(height: 4),
                          Text(
                            t('我已知晓并同意：本应用仅作为 mptool 服务的前端客户端，数据与内容由您连接的服务器负责。'),
                            style: AppText.small,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.desc,
    required this.granted,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool granted;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: granted ? AppColors.blueSoft : AppColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 21, color: granted ? AppColors.blue : AppColors.muted),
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
            const SizedBox(width: 8),
            if (onAction != null)
              AppButton(label: actionLabel, small: true, kind: granted ? AppButtonKind.soft : AppButtonKind.primary, onPressed: onAction)
            else
              TagChip(actionLabel, kind: granted ? TagKind.blue : TagKind.neutral, icon: granted ? Icons.check_rounded : null),
          ],
        ),
      ),
    );
  }
}

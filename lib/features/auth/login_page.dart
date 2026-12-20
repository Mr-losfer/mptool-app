import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  int _tab = 0;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  // Losfer 扫码登录状态
  bool _qrLoading = false;
  String _qrImage = '';
  String _qrKey = '';
  DateTime? _qrExpire;
  Timer? _qrTimer;
  String _qrState = 'idle'; // idle/loading/pending/scanned/rejected/expired/need_register/error
  String _qrMsg = '';
  String _claim = '';
  String _losferName = '';
  bool _bindMode = true; // true=直接注册, false=绑定已有账号
  final _bindEmailCtrl = TextEditingController();
  final _bindPassCtrl = TextEditingController();
  bool _claimBusy = false;

  @override
  void dispose() {
    _stopQr();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nickCtrl.dispose();
    _bindEmailCtrl.dispose();
    _bindPassCtrl.dispose();
    super.dispose();
  }

  String _msg(Object e) {
    if (e is ApiException) return e.message;
    return e.toString();
  }

  Future<void> _submitAuth() async {
    if (_busy) return;
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      showToast(context, context.t('请输入正确的邮箱'), error: true);
      return;
    }
    if (pass.length < 6) {
      showToast(context, context.t('密码至少 6 位'), error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final d = _tab == 0
          ? await authLogin(ref, email, pass)
          : await authRegister(ref, email: email, password: pass, nickname: _nickCtrl.text);
      final token = asStr(d['token']);
      if (token.isEmpty) throw ApiException('登录失败');
      await ref.read(settingsProvider.notifier).setToken(token);
      ref.invalidate(meProvider);
      if (mounted) showToast(context, context.t('登录成功'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switchTab(int i) {
    if (_tab == 2) _stopQr();
    setState(() {
      _tab = i;
      if (i == 2) _startLosfer();
    });
  }

  Future<void> _startLosfer() async {
    _stopQr();
    setState(() {
      _qrLoading = true;
      _qrState = 'loading';
      _qrImage = '';
      _qrMsg = '';
      _claim = '';
    });
    try {
      final api = ref.read(apiProvider);
      final d = await api.post('/api/auth/losfer/qrcode');
      final data = asMap(d['data']);
      final img = asStr(data['qrcode_base64']);
      final key = asStr(data['key']);
      final exp = asDouble(data['expire_time']);
      if (img.isEmpty || key.isEmpty) throw ApiException('生成二维码失败');
      if (!mounted || _tab != 2) return;
      setState(() {
        _qrImage = img;
        _qrKey = key;
        _qrExpire = exp > 0
            ? DateTime.fromMillisecondsSinceEpoch((exp * 1000).round())
            : DateTime.now().add(const Duration(minutes: 5));
        _qrState = 'pending';
        _qrLoading = false;
      });
      _qrTimer = Timer.periodic(const Duration(seconds: 3), (_) => _pollLosfer());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _qrLoading = false;
        _qrState = 'error';
        _qrMsg = _msg(e);
      });
    }
  }

  void _stopQr() {
    _qrTimer?.cancel();
    _qrTimer = null;
  }

  Future<void> _pollLosfer() async {
    if (_qrKey.isEmpty || _tab != 2) return;
    if (_qrExpire != null && DateTime.now().isAfter(_qrExpire!)) {
      _stopQr();
      if (mounted) {
        setState(() {
          _qrState = 'expired';
          _qrMsg = '二维码已过期';
        });
      }
      return;
    }
    try {
      final d = await ref.read(apiProvider).post('/api/auth/losfer/poll', {'key': _qrKey});
      final status = asStr(d['status']);
      if (!mounted) return;
      if (status == 'pending') return;
      if (status == 'scanned') {
        setState(() {
          _qrState = 'scanned';
          _qrMsg = '请在手机上确认登录';
        });
        return;
      }
      _stopQr();
      if (status == 'rejected') {
        setState(() {
          _qrState = 'rejected';
          _qrMsg = '已取消登录';
        });
      } else if (status == 'login') {
        final token = asStr(d['token']);
        if (token.isEmpty) return;
        await ref.read(settingsProvider.notifier).setToken(token);
        ref.invalidate(meProvider);
        if (mounted) showToast(context, context.t('登录成功'));
      } else if (status == 'need_register') {
        final lu = asMap(d['losfer_user']);
        setState(() {
          _qrState = 'need_register';
          _claim = asStr(d['claim']);
          _losferName = asStr(lu['nickname'], 'Losfer 用户');
          _bindMode = true;
        });
      } else {
        setState(() {
          _qrState = 'expired';
          _qrMsg = '二维码已过期';
        });
      }
    } catch (_) {
      // 单次轮询失败忽略，下个周期继续。
    }
  }

  Future<void> _submitClaim() async {
    if (_claimBusy) return;
    final email = _bindEmailCtrl.text.trim();
    final pass = _bindPassCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      showToast(context, context.t('请输入正确的邮箱'), error: true);
      return;
    }
    if (!_bindMode && pass.length < 6) {
      showToast(context, context.t('密码至少 6 位'), error: true);
      return;
    }
    setState(() => _claimBusy = true);
    try {
      final path = _bindMode ? '/api/auth/losfer/register' : '/api/auth/losfer/bind';
      final d = await ref.read(apiProvider).post(path, {
        'claim': _claim,
        'email': email,
        'password': pass,
      });
      final token = asStr(d['token']);
      if (token.isEmpty) throw ApiException('登录失败');
      await ref.read(settingsProvider.notifier).setToken(token);
      ref.invalidate(meProvider);
      if (mounted) showToast(context, context.t('登录成功'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _claimBusy = false);
    }
  }

  Future<void> _openServerSheet() async {
    final ctrl = TextEditingController(text: ref.read(settingsProvider).serverUrl);
    bool testing = false;
    String? ok;
    String? err;
    await showAppSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final t = ctx.l;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SheetHeader(t('服务器设置')),
                Text(t('用于连接您的 mptool 后端服务'), style: AppText.small),
                const SizedBox(height: 14),
                AppTextField(
                  controller: ctrl,
                  hint: 'https://mp.losfer.top',
                  prefixIcon: Icons.link_rounded,
                  keyboardType: TextInputType.url,
                  mono: true,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: t('测试连接'),
                        kind: AppButtonKind.outline,
                        loading: testing,
                        onPressed: () async {
                          if (testing) return;
                          setSheet(() {
                            testing = true;
                            ok = null;
                            err = null;
                          });
                          try {
                            final url = SettingsController.normalizeServer(ctrl.text);
                            final res = await ApiClient.probe(url);
                            setSheet(() => ok = '${res['system'] ?? 'mptool'} · ${res['version'] ?? ''}');
                          } catch (e) {
                            setSheet(() => err = _msg(e));
                          } finally {
                            setSheet(() => testing = false);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        label: t('保存'),
                        onPressed: () async {
                          final url = SettingsController.normalizeServer(ctrl.text);
                          await ref.read(settingsProvider.notifier).setServer(url);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ],
                ),
                if (ok != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('${t('连接成功')} · $ok', style: AppText.small.copyWith(color: AppColors.blue)),
                  ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('${t('连接失败')} · ${t(err!)}', style: AppText.small.copyWith(color: AppColors.ink)),
                  ),
              ],
            ),
          );
        },
      ),
    );
    ctrl.dispose();
  }

  Future<void> _openLanguageSheet() async {
    final cur = ref.read(settingsProvider).lang;
    await showAppSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SheetHeader(ctx.t('切换语言')),
            ...AppLang.values.map((l) {
              final active = l.code == cur.code;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  color: active ? AppColors.blueSoft : AppColors.white,
                  borderColor: active ? AppColors.blueLine : AppColors.border,
                  onTap: () async {
                    await ref.read(settingsProvider.notifier).setLang(l);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.label,
                          textDirection: l.rtl ? TextDirection.rtl : TextDirection.ltr,
                          style: AppText.bodyStrong.copyWith(
                            fontFamily: l.code == 'zh' ? null : 'Alkatip',
                            color: active ? AppColors.blue : AppColors.ink,
                          ),
                        ),
                      ),
                      Text(l.nativeName, style: AppText.small),
                      if (active) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.blue),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final settings = ref.watch(settingsProvider);
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.blueLine),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset('assets/img/logo.png', fit: BoxFit.cover),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('LS素材助手'), style: AppText.h2),
                      const SizedBox(height: 2),
                      Text(t('素材管理与视频直链工作台'), style: AppText.small),
                    ],
                  ),
                ),
                TagChip(
                  t(settings.lang.label),
                  kind: TagKind.outlined,
                  icon: Icons.translate_rounded,
                  onTap: _openLanguageSheet,
                ),
              ],
            ),
            const SizedBox(height: 22),
            // 当前服务器入口
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              color: AppColors.surface,
              borderColor: AppColors.surface,
              onTap: _openServerSheet,
              child: Row(
                children: [
                  const Icon(Icons.dns_outlined, size: 17, color: AppColors.blue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      settings.serverUrl.replaceFirst(RegExp(r'^https?://'), ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.mono.copyWith(color: AppColors.inkSoft),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(t('服务器'), style: AppText.tiny),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.faint),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(_tab == 0 ? t('欢迎使用') : _tab == 1 ? t('注册') : 'Losfer', style: AppText.display.copyWith(fontSize: 25)),
            const SizedBox(height: 6),
            Text(
              _tab == 0 ? t('使用账号密码登录') : _tab == 1 ? t('注册并登录') : t('使用 Losfer App 扫码登录'),
              style: AppText.body.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            SegmentedTabs(
              tabs: [t('密码登录'), t('注册'), t('Losfer 扫码')],
              index: _tab,
              onChanged: _switchTab,
            ),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: _tab == 2
                  ? _buildLosfer(t)
                  : KeyedSubtree(
                      key: ValueKey('form-$_tab'),
                      child: _buildAuthForm(t),
                    ),
            ),
            const SizedBox(height: 18),
            if (_tab == 0)
              Center(
                child: TextButton(
                  onPressed: () => _switchTab(1),
                  child: Text('${t('还没有账号？去注册')} · ${t('注册')}', style: AppText.body.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
                ),
              )
            else if (_tab == 1)
              Center(
                child: TextButton(
                  onPressed: () => _switchTab(0),
                  child: Text('${t('已有账号？去登录')} · ${t('登录')}', style: AppText.body.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthForm(AppStrings t) {
    return Column(
      children: [
        if (_tab == 1) ...[
          AppTextField(
            controller: _nickCtrl,
            label: t('昵称（选填）'),
            hint: t('怎么称呼你'),
            prefixIcon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
        ],
        AppTextField(
          controller: _emailCtrl,
          label: t('QQ 邮箱'),
          hint: '123456789@qq.com',
          prefixIcon: Icons.alternate_email_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
        ),
        const SizedBox(height: 14),
        AppTextField(
          controller: _passCtrl,
          label: t('密码'),
          hint: t('至少 6 位'),
          prefixIcon: Icons.lock_outline_rounded,
          obscure: _obscure,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitAuth(),
          autofillHints: [_tab == 0 ? AutofillHints.password : AutofillHints.newPassword],
          suffix: IconButton(
            onPressed: () => setState(() => _obscure = !_obscure),
            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 19, color: AppColors.faint),
          ),
        ),
        const SizedBox(height: 22),
        AppButton(
          label: _tab == 0 ? t('登录') : t('注册并登录'),
          icon: _tab == 0 ? Icons.login_rounded : Icons.person_add_alt_1_rounded,
          expanded: true,
          height: 50,
          loading: _busy,
          onPressed: _submitAuth,
        ),
      ],
    );
  }

  Widget _buildLosfer(AppStrings t) {
    if (_qrState == 'need_register') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${t('首次使用请完善信息')} · $_losferName',
            textAlign: TextAlign.center,
            style: AppText.bodyStrong,
          ),
          const SizedBox(height: 4),
          Text(t('已有账号可绑定，新用户直接注册'), textAlign: TextAlign.center, style: AppText.small),
          const SizedBox(height: 14),
          SegmentedTabs(
            tabs: [t('直接注册'), t('绑定已有账号')],
            index: _bindMode ? 0 : 1,
            dense: true,
            onChanged: (i) => setState(() => _bindMode = i == 0),
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _bindEmailCtrl,
            label: t('QQ 邮箱'),
            hint: '123456789@qq.com',
            prefixIcon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _bindPassCtrl,
            label: _bindMode ? t('设置密码（选填）') : t('密码'),
            hint: _bindMode ? t('不填则仅可用扫码登录') : t('账号密码'),
            prefixIcon: Icons.lock_outline_rounded,
            obscure: true,
          ),
          const SizedBox(height: 18),
          AppButton(label: t('确认'), expanded: true, loading: _claimBusy, onPressed: _submitClaim),
        ],
      );
    }
    return Column(
      children: [
        Container(
          width: 216,
          height: 216,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(12),
          alignment: Alignment.center,
          child: _qrLoading
              ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.blue))
              : _qrImage.isNotEmpty && _qrState != 'expired' && _qrState != 'rejected' && _qrState != 'error'
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(
                          opacity: _qrState == 'scanned' ? 0.15 : 1,
                          child: _QrImage(data: _qrImage),
                        ),
                        if (_qrState == 'scanned') const Icon(Icons.check_circle_rounded, size: 54, color: AppColors.blue),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.qr_code_2_rounded, size: 42, color: AppColors.faint),
                        const SizedBox(height: 8),
                        Text(t(_qrMsg.isEmpty ? '二维码已过期' : _qrMsg), style: AppText.small, textAlign: TextAlign.center),
                      ],
                    ),
        ),
        const SizedBox(height: 14),
        Text(
          t(_qrState == 'scanned'
              ? '请在手机上确认登录'
              : _qrState == 'rejected'
                  ? '已取消登录'
                  : _qrState == 'expired'
                      ? '二维码已过期'
                      : _qrState == 'error'
                          ? _qrMsg
                          : '使用 Losfer App 扫码登录'),
          style: AppText.small.copyWith(color: _qrState == 'scanned' ? AppColors.blue : AppColors.muted, fontWeight: FontWeight.w600),
        ),
        if (_qrState == 'expired' || _qrState == 'rejected' || _qrState == 'error') ...[
          const SizedBox(height: 12),
          AppButton(label: t('重新获取'), kind: AppButtonKind.outline, small: true, onPressed: _startLosfer),
        ],
      ],
    );
  }
}

/// 解析 dataURL / 纯 base64 的二维码图片。
class _QrImage extends StatelessWidget {
  const _QrImage({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    try {
      Uint8List? bytes;
      final idx = data.indexOf('base64,');
      final raw = idx >= 0 ? data.substring(idx + 7) : data;
      bytes = base64Decode(raw.replaceAll(RegExp(r'\s'), ''));
      return Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true);
    } catch (_) {
      return const Icon(Icons.broken_image_outlined, size: 40, color: AppColors.faint);
    }
  }
}

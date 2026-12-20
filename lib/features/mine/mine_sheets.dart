import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

String _msg(Object e) => e is ApiException ? e.message : e.toString();

/// 语言切换面板。
Future<void> showLanguageSheet(BuildContext context, WidgetRef ref) async {
  final cur = ref.read(settingsProvider).lang;
  await showAppSheet<void>(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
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

/// 修改邮箱（两步：验证当前邮箱 → 输入新邮箱）。
Future<void> showEmailChangeSheet(BuildContext context, WidgetRef ref) async {
  final user = ref.read(meProvider).value?.user;
  if (user == null) return;
  final ok = await showAppSheet<bool>(context, builder: (_) => _EmailChangeSheet(user: user));
  if (ok == true) ref.read(meProvider.notifier).refresh();
}

class _EmailChangeSheet extends ConsumerStatefulWidget {
  const _EmailChangeSheet({required this.user});

  final AppUser user;

  @override
  ConsumerState<_EmailChangeSheet> createState() => _EmailChangeSheetState();
}

class _EmailChangeSheetState extends ConsumerState<_EmailChangeSheet> {
  int _step = 1;
  final _currentCtrl = TextEditingController();
  final _nextCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _nextCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy) return;
    final cur = _currentCtrl.text.trim();
    if (cur.isEmpty || !cur.contains('@')) {
      showToast(context, context.t('请输入正确的邮箱'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).post('/api/auth/email/verify-current', {'email': cur});
      if (!mounted) return;
      setState(() => _step = 2);
      showToast(context, context.t('当前邮箱验证通过'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change() async {
    if (_busy) return;
    final next = _nextCtrl.text.trim();
    if (next.isEmpty || !next.contains('@')) {
      showToast(context, context.t('请输入正确的邮箱'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).post('/api/auth/email/change', {
        'current_email': _currentCtrl.text.trim(),
        'new_email': next,
      });
      if (!mounted) return;
      showToast(context, context.t('邮箱已更新为 {email}', args: {'email': next}));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(t('修改邮箱')),
          if (_step == 1) ...[
            Text(t('第一步：输入当前绑定邮箱完成验证'), style: AppText.small),
            const SizedBox(height: 12),
            AppTextField(
              controller: _currentCtrl,
              label: t('当前邮箱'),
              hint: widget.user.email,
              prefixIcon: Icons.alternate_email_rounded,
              keyboardType: TextInputType.emailAddress,
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: 16),
            AppButton(label: _busy ? t('验证中…') : t('验证'), expanded: true, loading: _busy, onPressed: _verify),
          ] else ...[
            Text(t('第二步：输入新 QQ 邮箱（旧邮箱会收到变更提醒）'), style: AppText.small),
            const SizedBox(height: 12),
            AppTextField(
              controller: _nextCtrl,
              label: t('新 QQ 邮箱'),
              hint: '123456789@qq.com',
              prefixIcon: Icons.alternate_email_rounded,
              keyboardType: TextInputType.emailAddress,
              onSubmitted: (_) => _change(),
            ),
            const SizedBox(height: 16),
            AppButton(label: t('提交'), expanded: true, loading: _busy, onPressed: _change),
          ],
        ],
      ),
    );
  }
}

/// 扫码绑定 Losfer 账号。
Future<void> showLosferBindSheet(BuildContext context, WidgetRef ref) async {
  final ok = await showAppSheet<bool>(context, builder: (_) => const _LosferBindSheet());
  if (ok == true) ref.read(meProvider.notifier).refresh();
}

class _LosferBindSheet extends ConsumerStatefulWidget {
  const _LosferBindSheet();

  @override
  ConsumerState<_LosferBindSheet> createState() => _LosferBindSheetState();
}

class _LosferBindSheetState extends ConsumerState<_LosferBindSheet> {
  String _qr = '';
  String _key = '';
  DateTime? _expire;
  String _state = 'loading';
  String _msg = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _timer?.cancel();
    setState(() {
      _state = 'loading';
      _msg = '';
      _qr = '';
    });
    try {
      final d = await ref.read(apiProvider).post('/api/auth/losfer/qrcode');
      final data = asMap(d['data']);
      final img = asStr(data['qrcode_base64']);
      final key = asStr(data['key']);
      final exp = asDouble(data['expire_time']);
      if (img.isEmpty || key.isEmpty) throw ApiException('生成二维码失败');
      if (!mounted) return;
      setState(() {
        _qr = img;
        _key = key;
        _expire = exp > 0 ? DateTime.fromMillisecondsSinceEpoch((exp * 1000).round()) : DateTime.now().add(const Duration(minutes: 5));
        _state = 'pending';
      });
      _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _state = 'error';
        _msg = _msgOf(e);
      });
    }
  }

  String _msgOf(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _poll() async {
    if (_key.isEmpty) return;
    if (_expire != null && DateTime.now().isAfter(_expire!)) {
      _timer?.cancel();
      if (mounted) {
        setState(() {
          _state = 'expired';
          _msg = '二维码已过期';
        });
      }
      return;
    }
    try {
      final d = await ref.read(apiProvider).post('/api/auth/losfer/poll', {'key': _key}, {'mode': 'bind'});
      if (!mounted) return;
      final st = asStr(d['status']);
      if (st == 'pending') return;
      if (st == 'scanned') {
        setState(() {
          _state = 'scanned';
          _msg = '请在手机上确认';
        });
        return;
      }
      _timer?.cancel();
      if (st == 'rejected') {
        setState(() {
          _state = 'rejected';
          _msg = '已取消';
        });
      } else if (st == 'claim') {
        setState(() => _state = 'linking');
        try {
          await ref.read(apiProvider).post('/api/auth/losfer/link', {'claim': asStr(d['claim'])});
          if (!mounted) return;
          showToast(context, context.t('Losfer 账号绑定成功'));
          Navigator.pop(context, true);
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _state = 'error';
            _msg = _msgOf(e);
          });
        }
      } else if (st == 'conflict') {
        setState(() {
          _state = 'error';
          _msg = asStr(d['message'], '该 Losfer 账号已绑定其他用户');
        });
      } else {
        setState(() {
          _state = 'expired';
          _msg = '二维码已过期';
        });
      }
    } catch (_) {
      // 忽略单次轮询失败
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final showImg = _qr.isNotEmpty && _state != 'expired' && _state != 'rejected' && _state != 'error';
    final failed = _state == 'expired' || _state == 'rejected' || _state == 'error';
    final text = switch (_state) {
      'loading' => t('正在生成二维码…'),
      'pending' => t('请使用 Losfer 手机端扫码'),
      'scanned' => t('请在手机上确认'),
      'rejected' => t('已取消'),
      'expired' => t('二维码已过期'),
      'linking' => t('登录成功，正在绑定…'),
      'error' => t(_msg),
      _ => '',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(t('扫码绑定 Losfer'), subtitle: t('绑定后可用 Losfer 扫码直接登录')),
          Center(
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              padding: const EdgeInsets.all(12),
              alignment: Alignment.center,
              child: showImg
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(opacity: _state == 'scanned' ? 0.15 : 1, child: Base64Image(data: _qr)),
                        if (_state == 'scanned' || _state == 'linking') const Icon(Icons.check_circle_rounded, size: 52, color: AppColors.blue),
                      ],
                    )
                  : _state == 'loading'
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.blue))
                      : const Icon(Icons.qr_code_2_rounded, size: 42, color: AppColors.faint),
            ),
          ),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: AppText.small.copyWith(color: _state == 'scanned' ? AppColors.blue : AppColors.muted, fontWeight: FontWeight.w600)),
          if (failed) ...[
            const SizedBox(height: 12),
            Center(child: AppButton(label: t('重新获取'), kind: AppButtonKind.outline, small: true, onPressed: _start)),
          ],
        ],
      ),
    );
  }
}

/// 易支付收银台：外部浏览器打开支付页，返回后点击「我已完成支付」刷新状态。
Future<bool> showPaySheet(BuildContext context, WidgetRef ref, {required String orderNo, required String payUrl}) async {
  final paid = await showAppSheet<bool>(context, builder: (_) => _PaySheet(orderNo: orderNo, payUrl: payUrl));
  if (paid == true) ref.read(meProvider.notifier).refresh();
  return paid == true;
}

class _PaySheet extends ConsumerStatefulWidget {
  const _PaySheet({required this.orderNo, required this.payUrl});

  final String orderNo;
  final String payUrl;

  @override
  ConsumerState<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends ConsumerState<_PaySheet> {
  bool _checking = false;

  Future<void> _openPay() async {
    try {
      final ok = await launchUrl(Uri.parse(widget.payUrl), mode: LaunchMode.externalApplication);
      if (!ok && mounted) showToast(context, context.t('无法打开链接'), error: true);
    } catch (_) {
      if (mounted) showToast(context, context.t('无法打开链接'), error: true);
    }
  }

  Future<void> _checkPaid() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final d = await ref.read(apiProvider).get('/api/orders/${widget.orderNo}');
      if (!mounted) return;
      if (asStr(d['status']) == 'paid') {
        showToast(context, context.t('会员已开通'));
        Navigator.pop(context, true);
      } else {
        showToast(context, context.t('订单还未完成支付，请稍后再试'), error: true);
      }
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(t('购买会员'), subtitle: '${t('订单')} ${widget.orderNo}'),
          Text(t('支付页面已在浏览器打开，完成支付后点击下方按钮刷新会员状态。'), style: AppText.small),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(label: t('打开支付页面'), icon: Icons.open_in_new_rounded, kind: AppButtonKind.outline, onPressed: _openPay),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(label: t('我已完成支付'), icon: Icons.verified_outlined, loading: _checking, onPressed: _checkPaid),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

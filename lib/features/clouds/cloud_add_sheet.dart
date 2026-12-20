import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

/// 添加 / 编辑网盘面板：插件选择、动态字段、扫码登录、短信验证码。
class CloudAddSheet extends ConsumerStatefulWidget {
  const CloudAddSheet({super.key, this.edit, required this.plugins});

  final CloudAccount? edit;
  final List<CloudPlugin> plugins;

  @override
  ConsumerState<CloudAddSheet> createState() => _CloudAddSheetState();
}

class _CloudAddSheetState extends ConsumerState<CloudAddSheet> {
  late CloudPlugin _plugin;
  final Map<String, TextEditingController> _ctrls = {};
  final Map<String, String> _values = {};
  bool _loading = true;
  bool _busy = false;
  String _busyMsg = '';
  String _error = '';

  // 扫码状态
  String _qrId = '';
  String _qrImg = '';
  String _qrState = '';
  String _qrMsg = '';
  String _qrTicket = '';
  Timer? _qrTimer;
  bool _qrBusy = false;

  // 短信验证码
  int _smsLeft = 0;
  Timer? _smsTimer;
  bool _smsBusy = false;

  bool get _isEdit => widget.edit != null;

  @override
  void initState() {
    super.initState();
    final list = widget.plugins.where((p) => !p.hidden).toList();
    final first = list.isNotEmpty ? list.first : widget.plugins.first;
    if (_isEdit) {
      final match = widget.plugins.where((p) => p.code == widget.edit!.plugin).toList();
      _plugin = match.isNotEmpty ? match.first : first;
      _initFields();
      _loadEditValues();
    } else {
      _plugin = first;
      _initFields();
      _loading = false;
      _syncQr();
    }
  }

  @override
  void dispose() {
    _qrTimer?.cancel();
    _smsTimer?.cancel();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _initFields({Map<String, dynamic>? initial}) {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    _ctrls.clear();
    _values.clear();
    for (final f in _plugin.fields) {
      _values[f.key] = f.defaultValue;
    }
    if (initial != null) {
      initial.forEach((k, v) {
        _values[k] = v == null ? '' : v.toString();
      });
    }
    for (final f in _plugin.fields) {
      if (f.type == 'text' || f.type == 'password' || f.type == 'textarea') {
        _ctrls[f.key] = TextEditingController(text: _values[f.key] ?? '');
      }
    }
  }

  Future<void> _loadEditValues() async {
    try {
      final d = await ref.read(apiProvider).get('/api/clouds/${widget.edit!.id}/values');
      final vals = asMap(d['values']);
      if (!mounted) return;
      _initFields(initial: vals);
      // 老账号缺少 login_mode 时按已有凭据回填
      if ((_values['login_mode'] ?? '').isEmpty) {
        final hasPwd = (_values['password'] ?? '').isNotEmpty || (_values['username'] ?? '').isNotEmpty;
        if (_values.containsKey('login_mode')) {
          if (_values.containsKey('cookie') || (widget.edit!.plugin == 'yun139')) {
            _values['login_mode'] = hasPwd || (_values['cookie'] ?? '').isNotEmpty ? 'cookie' : 'qrcode';
          } else {
            _values['login_mode'] = hasPwd ? 'password' : 'qrcode';
          }
        }
      }
      setState(() => _loading = false);
      _syncQr();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : e.toString();
      });
    }
  }

  void _selectPlugin(CloudPlugin p) {
    if (_isEdit || p.code == _plugin.code) return;
    _stopQr();
    setState(() {
      _plugin = p;
      _initFields();
      _busyMsg = '';
      _error = '';
    });
    _syncQr();
  }

  bool _fieldVisible(PluginField f) {
    if (f.type == 'hidden') return false;
    return f.showIf.entries.every((e) => (_values[e.key] ?? '') == e.value);
  }

  bool get _qrActive => _plugin.qrSupported && _values['login_mode'] == 'qrcode';

  void _syncQr() {
    if (_qrActive) {
      _startQr();
    } else {
      _stopQr();
    }
  }

  void _stopQr() {
    _qrTimer?.cancel();
    _qrTimer = null;
    _qrId = '';
    _qrImg = '';
    _qrState = '';
    _qrMsg = '';
    _qrTicket = '';
  }

  Future<void> _startQr() async {
    _qrTimer?.cancel();
    if (_qrBusy) return;
    _qrBusy = true;
    setState(() {
      _qrImg = '';
      _qrState = 'loading';
      _qrMsg = '';
      _qrTicket = '';
    });
    try {
      final d = await ref.read(apiProvider).post('/api/clouds/qr/start', {'plugin': _plugin.code});
      if (!mounted || !_qrActive) return;
      setState(() {
        _qrId = asStr(d['qr_id']);
        _qrImg = asStr(d['qr_img']);
        _qrState = 'waiting';
      });
      _qrTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) => _pollQr());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _qrState = 'error';
        _qrMsg = e is ApiException ? e.message : e.toString();
      });
    } finally {
      _qrBusy = false;
    }
  }

  Future<void> _pollQr() async {
    if (_qrId.isEmpty || !_qrActive) {
      _qrTimer?.cancel();
      return;
    }
    try {
      final d = await ref.read(apiProvider).get('/api/clouds/qr/$_qrId/poll');
      if (!mounted || !_qrActive) return;
      final st = asStr(d['state'], 'waiting');
      final msg = asStr(d['message']);
      setState(() {
        _qrState = st;
        _qrMsg = msg;
      });
      if (st == 'done') {
        _qrTimer?.cancel();
        _qrTimer = null;
        final ticket = asStr(d['ticket']);
        setState(() => _busyMsg = '登录成功，正在绑定…');
        await _submit(qrTicket: ticket);
      } else if (st == 'expired' || st == 'cancelled' || st == 'error') {
        _qrTimer?.cancel();
        _qrTimer = null;
      }
    } catch (_) {
      // 网络抖动下个周期继续
    }
  }

  Future<void> _sendSms() async {
    if (_smsBusy || _smsLeft > 0) return;
    final phone = (_values['phone'] ?? '').trim();
    if (!RegExp(r'^1\d{10}$').hasMatch(phone)) {
      showToast(context, context.t('请先填写 11 位手机号'), error: true);
      return;
    }
    setState(() => _smsBusy = true);
    try {
      final d = await ref.read(apiProvider).post('/api/clouds/sms/send', {
        'plugin': _plugin.code,
        'values': {'phone': phone},
      });
      if (!mounted) return;
      setState(() {
        _values['verification_id'] = asStr(d['verification_id']);
        _values['captcha_token'] = asStr(d['captcha_token']);
        _values['device_id'] = asStr(d['device_id']);
        if (d['phone'] != null) _values['phone'] = asStr(d['phone']).replaceFirst('+86 ', '');
        _smsLeft = 60;
      });
      _smsTimer?.cancel();
      _smsTimer = Timer.periodic(const Duration(seconds: 1), (tm) {
        if (!mounted) return;
        setState(() => _smsLeft -= 1);
        if (_smsLeft <= 0) tm.cancel();
      });
      showToast(context, context.t('验证码已发送，请查收短信'));
    } catch (e) {
      if (mounted) showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _smsBusy = false);
    }
  }

  String _valueOf(PluginField f) {
    if (f.type == 'switch') return _values[f.key] == '1' ? '1' : '0';
    if (_ctrls.containsKey(f.key)) return _ctrls[f.key]!.text.trim();
    return (_values[f.key] ?? '').trim();
  }

  Future<void> _submit({String? qrTicket}) async {
    if (_busy) return;
    final t = context.l;
    final values = <String, String>{};
    for (final f in _plugin.fields) {
      if (f.type == 'hidden') {
        values[f.key] = (_values[f.key] ?? '').trim();
      } else {
        values[f.key] = _valueOf(f);
      }
    }
    if (_qrActive) {
      values['login_mode'] = 'qrcode';
      final ticket = qrTicket ?? _qrTicket;
      if (ticket.isEmpty) {
        showToast(context, t('请先扫码确认登录'), error: true);
        return;
      }
      values['qr_ticket'] = ticket;
    }
    final missing = _plugin.fields.where((f) => _fieldVisible(f) && f.required && f.type != 'switch' && (values[f.key] ?? '').isEmpty).toList();
    if (missing.isNotEmpty) {
      showToast(context, '${missing.map((f) => t(f.label)).join('、')} ${t('必填')}', error: true);
      return;
    }
    for (final f in _plugin.fields) {
      if (_fieldVisible(f) && f.type == 'switch' && f.warnOffZh.isNotEmpty && values[f.key] != '1') {
        final ok = await showConfirmDialog(
          context,
          title: t(f.label),
          message: f.warnOffUg.isNotEmpty && t('确认') == 'جەزملەش' ? '${f.warnOffUg}\n\n${f.warnOffZh}' : f.warnOffZh,
          confirmText: t('确认修改'),
        );
        if (!ok) return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _busyMsg = _isEdit ? t('正在校验新信息…') : t('正在登录网盘…');
      _error = '';
    });
    try {
      final api = ref.read(apiProvider);
      final d = _isEdit
          ? await api.post('/api/clouds/${widget.edit!.id}/update', {'values': values})
          : await api.post('/api/clouds', {'plugin': _plugin.code, 'values': values});
      if (!mounted) return;
      final rebind = asBool(d['rebind']);
      showToast(
        context,
        _isEdit
            ? t('修改成功，登录态已刷新')
            : (rebind ? t('登录成功，已更新登录态') : '${t('添加成功')}：${asStr(asMap(d['account'])['nickname'])}'),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyMsg = '';
        _error = e is ApiException ? e.message : e.toString();
      });
      showToast(context, t(_error), error: true);
    } finally {
      _qrTicket = '';
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final title = _isEdit
        ? t('修改网盘 · {name}', args: {'name': widget.edit!.displayName})
        : t('添加网盘');
    final selectable = widget.plugins.where((p) => !p.hidden).toList();
    final hasSms = _plugin.fields.any((f) => f.key == 'verify_code');
    final visibleFields = _plugin.fields.where(_fieldVisible).toList();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title),
          Flexible(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.blue))),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_isEdit && selectable.length > 1) ...[
                          Text(t('选择网盘类型'), style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                          const SizedBox(height: 8),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final w = (constraints.maxWidth - 10) / 2;
                              return Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: selectable.map((p) {
                                  final active = p.code == _plugin.code;
                                  return SizedBox(
                                    width: w,
                                    child: AppCard(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      color: active ? AppColors.blueSoft : AppColors.white,
                                      borderColor: active ? AppColors.blue : AppColors.border,
                                      onTap: () => _selectPlugin(p),
                                      child: Row(
                                        children: [
                                          Icon(
                                            active ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                            size: 17,
                                            color: active ? AppColors.blue : AppColors.faint,
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              t(p.name),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppText.bodyStrong.copyWith(fontSize: 13, color: active ? AppColors.blue : AppColors.ink),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (_plugin.desc.isNotEmpty) ...[
                          Text(t(_plugin.desc), style: AppText.small),
                          const SizedBox(height: 12),
                        ],
                        ...visibleFields.map((f) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildField(f, t, hasSms: hasSms),
                            )),
                        if (_qrActive) _buildQrBox(t),
                        if (_plugin.addHint.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
                            child: Text(t(_plugin.addHint), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400, height: 1.55)),
                          ),
                        ],
                        if (_busyMsg.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (_busy) ...[
                                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blue)),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  t(_busyMsg),
                                  style: AppText.small.copyWith(
                                    color: _busyMsg.contains('成功') || _busyMsg.contains('通过') || _busyMsg.contains('绑定') ? AppColors.blue : AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = (constraints.maxWidth - 10) / 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: w,
                        child: AppButton(
                          label: _isEdit ? t('保存') : t('确认'),
                          loading: _busy,
                          onPressed: _loading ? null : () => _submit(),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField(PluginField f, AppStrings t, {required bool hasSms}) {
    if (f.type == 'select') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t(f.label), style: AppText.small.copyWith(color: AppColors.inkSoft, fontWeight: FontWeight.w600)),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: f.options.map((o) {
              final active = (_values[f.key] ?? '') == o.key;
              return TagChip(
                t(o.value),
                kind: active ? TagKind.blue : TagKind.outlined,
                icon: active ? Icons.check_rounded : null,
                onTap: () {
                  if ((_values[f.key] ?? '') == o.key) return;
                  setState(() => _values[f.key] = o.key);
                  if (f.key == 'login_mode') _syncQr();
                },
              );
            }).toList(),
          ),
        ],
      );
    }
    if (f.type == 'switch') {
      final on = _values[f.key] == '1';
      return AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(child: Text(t(f.label), style: AppText.body.copyWith(fontSize: 13.5))),
            Switch(
              value: on,
              onChanged: (v) => setState(() => _values[f.key] = v ? '1' : '0'),
              activeThumbColor: Colors.white,
              activeTrackColor: AppColors.blue,
            ),
          ],
        ),
      );
    }
    final ctrl = _ctrls[f.key] ?? TextEditingController();
    final field = AppTextField(
      controller: ctrl,
      label: t(f.label),
      hint: f.placeholder.isEmpty ? null : (f.type == 'password' ? f.placeholder : t(f.placeholder)),
      obscure: f.type == 'password',
      maxLines: f.type == 'textarea' ? 4 : 1,
      mono: f.key == 'password' || f.type == 'textarea' || f.key.contains('key') || f.key.contains('cookie'),
      prefixIcon: f.type == 'password' ? Icons.lock_outline_rounded : (f.type == 'textarea' ? null : Icons.edit_outlined),
      onChanged: (v) => _values[f.key] = v,
    );
    if (hasSms && f.key == 'phone') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field,
          const SizedBox(height: 8),
          AppButton(
            label: _smsLeft > 0
                ? t('{s} s 后可重发', args: {'s': '$_smsLeft'})
                : (_smsBusy ? t('发送中…') : t('发送验证码')),
            kind: AppButtonKind.outline,
            small: true,
            icon: Icons.sms_outlined,
            onPressed: _smsLeft > 0 ? null : _sendSms,
          ),
        ],
      );
    }
    return field;
  }

  Widget _buildQrBox(AppStrings t) {
    final text = switch (_qrState) {
      'waiting' => t('请用对应网盘 App 扫一扫并确认登录'),
      'scanned' => t('已扫码，请在手机上确认登录'),
      'done' => t('登录成功，正在绑定…'),
      'expired' => t('二维码已过期'),
      'cancelled' => t('已在手机上取消登录'),
      'error' => _qrMsg.isEmpty ? t('扫码登录失败') : _qrMsg,
      _ => t('正在生成二维码…'),
    };
    final showImg = _qrImg.isNotEmpty && _qrState != 'expired' && _qrState != 'cancelled' && _qrState != 'error';
    final failed = _qrState == 'expired' || _qrState == 'cancelled' || _qrState == 'error';
    return Column(
      children: [
        Container(
          width: 196,
          height: 196,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(12),
          alignment: Alignment.center,
          child: showImg
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(opacity: _qrState == 'scanned' ? 0.15 : 1, child: Base64Image(data: _qrImg)),
                    if (_qrState == 'scanned') const Icon(Icons.check_circle_rounded, size: 50, color: AppColors.blue),
                  ],
                )
              : _qrState == 'loading' || _qrState.isEmpty
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.blue))
                  : const Icon(Icons.qr_code_2_rounded, size: 40, color: AppColors.faint),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: AppText.small.copyWith(color: _qrState == 'scanned' ? AppColors.blue : AppColors.muted, fontWeight: FontWeight.w600),
        ),
        if (failed) ...[
          const SizedBox(height: 10),
          AppButton(label: t('重新获取二维码'), kind: AppButtonKind.outline, small: true, onPressed: _startQr),
        ],
      ],
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import 'batch_export_sheet.dart';

/// 公众号管理：卡片墙、公告条、添加（扫码 / 手动 / API）、批量导出、高级设置。
class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});

  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  List<Map<String, dynamic>> _announcements = [];

  @override
  void initState() {
    super.initState();
    _loadAnnouncements();
  }

  Future<void> _loadAnnouncements() async {
    try {
      final d = await ref.read(apiProvider).get('/api/auth/announcements');
      if (!mounted) return;
      setState(() => _announcements = asMapList(d['items']));
    } catch (_) {/* 公告失败不打扰 */}
  }

  String _msg(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _refreshOne(WxAccount a) async {
    try {
      final d = await ref.read(apiProvider).post('/api/accounts/${a.id}/refresh');
      final acc = WxAccount.fromJson(asMap(d['account']));
      ref.read(wxAccountsProvider.notifier).updateLocal(acc);
      if (mounted) showToast(context, context.t('已刷新「{name}」', args: {'name': a.displayName}));
    } catch (e) {
      if (mounted) {
        showToast(context, context.t(_msg(e)), error: true);
        ref.read(wxAccountsProvider.notifier).refresh();
      }
    }
  }

  Future<void> _removeOne(WxAccount a) async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('删除公众号'),
      message: context.t(
        '确定删除公众号「{name}」？\n\n删除后该公众号将从你的账号移除，无法在本列表恢复，也无法继续解析其视频。\n如为误删，重新扫码添加同一公众号可自动恢复。',
        args: {'name': a.displayName},
      ),
      confirmText: context.t('删除'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).delete('/api/accounts/${a.id}');
      ref.read(wxAccountsProvider.notifier).removeLocal(a.id);
      if (mounted) showToast(context, context.t('已删除'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  Future<void> _openAdd() async {
    final added = await showAppSheet<bool>(
      context,
      builder: (_) => const _AddAccountSheet(),
    );
    if (added == true) ref.read(wxAccountsProvider.notifier).refresh();
  }

  Future<void> _openAdvanced(WxAccount a) async {
    await showAppSheet<void>(context, builder: (_) => _AdvancedSheet(account: a));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final async = ref.watch(wxAccountsProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.blue,
          backgroundColor: AppColors.white,
          onRefresh: () async {
            await ref.read(wxAccountsProvider.notifier).refresh();
            _loadAnnouncements();
          },
          child: async.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(t, null, onRefresh: () => ref.read(wxAccountsProvider.notifier).refresh()),
                const LoadingList(count: 3, height: 168),
              ],
            ),
            error: (e, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(t, null, onRefresh: () => ref.read(wxAccountsProvider.notifier).refresh()),
                ErrorView(message: _msg(e), onRetry: () => ref.read(wxAccountsProvider.notifier).refresh()),
              ],
            ),
            data: (data) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _header(t, data, onRefresh: () async {
                    await ref.read(wxAccountsProvider.notifier).refresh();
                    _loadAnnouncements();
                  }),
                  if (_announcements.isNotEmpty) ...[
                    _AnnouncementBar(
                      items: _announcements,
                      onTap: () => showAppSheet<void>(context, builder: (_) => _AnnouncementsSheet(items: _announcements)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (data.accounts.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: EmptyState(
                        icon: Icons.inbox_outlined,
                        title: t('还没有绑定公众号'),
                        description: t('扫码授权后自动获取头像、昵称与素材数量'),
                        action: AppButton(label: t('添加公众号'), icon: Icons.add_rounded, onPressed: _openAdd),
                      ),
                    )
                  else ...[
                    ...data.accounts.map((a) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _AccountCard(
                            account: a,
                            onOpen: () => context.push('/account/${a.id}'),
                            onBatch: () => showBatchExportSheet(context, ref, a),
                            onAdvanced: () => _openAdvanced(a),
                            onRefresh: () => _refreshOne(a),
                            onDelete: () => _removeOne(a),
                          ),
                        )),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        '— ${t('共 {n} 个公众号', args: {'n': '${data.accounts.length}'})} —',
                        style: AppText.tiny,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(AppStrings t, WxAccountsData? data, {required Future<void> Function() onRefresh}) {
    final me = ref.watch(meProvider).value;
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
                    Text(t('我的公众号'), style: AppText.h1),
                    const SizedBox(height: 4),
                    Text(t('扫码授权后可浏览素材库并生成播放链接'), style: AppText.small),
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
                label: t('添加公众号'),
                icon: Icons.add_rounded,
                onPressed: _openAdd,
              ),
            ),
            if (me != null && me.user.isSuper) ...[
              const SizedBox(width: 10),
              AppButton(
                label: t('查看全部公众号'),
                kind: AppButtonKind.outline,
                onPressed: () => context.go('/admin'),
              ),
            ],
          ],
        ),
        if (data != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: StatTile(value: '${data.videos}', label: t('视频总数'), compact: true)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: '${data.today}', label: t('今日解析'), compact: true)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: '${data.week}', label: t('本周解析'), compact: true)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: StatTile(value: '${data.month}', label: t('本月解析'), compact: true)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: '${data.year}', label: t('本年解析'), compact: true)),
              const SizedBox(width: 8),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ],
      ],
    );
  }
}

class _AnnouncementBar extends StatelessWidget {
  const _AnnouncementBar({required this.items, required this.onTap});

  final List<Map<String, dynamic>> items;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final first = items.first;
    return Material(
      color: AppColors.blueSoft,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              const Icon(Icons.campaign_outlined, size: 17, color: AppColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  asStr(first['title'], t('系统公告')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(fontSize: 13, color: AppColors.blue),
                ),
              ),
              const SizedBox(width: 8),
              Text(t('共 {n} 条 · 点击查看', args: {'n': '${items.length}'}), style: AppText.tiny.copyWith(color: AppColors.blue)),
              const Icon(Icons.chevron_right_rounded, size: 17, color: AppColors.blue),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnnouncementsSheet extends StatelessWidget {
  const _AnnouncementsSheet({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(t('系统公告')),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 24),
              itemBuilder: (_, i) {
                final a = items[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(asStr(a['title']), style: AppText.bodyStrong)),
                        Text(fmtTime(a['created_at']), style: AppText.tiny),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(asStr(a['content']), style: AppText.small.copyWith(color: AppColors.inkSoft)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.onOpen,
    required this.onBatch,
    required this.onAdvanced,
    required this.onRefresh,
    required this.onDelete,
  });

  final WxAccount account;
  final VoidCallback onOpen;
  final VoidCallback onBatch;
  final VoidCallback onAdvanced;
  final VoidCallback onRefresh;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpen,
            child: Row(
              children: [
                AppAvatar(name: account.displayName, imageUrl: account.headImg, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.h3,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        account.handle.isEmpty ? '—' : account.handle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.small,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TagChip(
                  t(account.isActive ? '正常' : '已失效'),
                  kind: account.isActive ? TagKind.blue : TagKind.ink,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _MiniStat(value: '${account.videoCount}', label: t('视频'))),
              Expanded(child: _MiniStat(value: '${account.audioCount}', label: t('音频'))),
              Expanded(child: _MiniStat(value: '${account.imageCount}', label: t('图片'))),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              runSpacing: 4,
              children: [
                _ResolveItem(label: '${t('解析 今日')}', value: account.today),
                _ResolveItem(label: t('本周'), value: account.week),
                _ResolveItem(label: t('本月'), value: account.month),
                _ResolveItem(label: t('当年'), value: account.year),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('进入'),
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
                  label: t('批量复制'),
                  icon: Icons.copy_all_rounded,
                  small: true,
                  kind: AppButtonKind.outline,
                  expanded: true,
                  onPressed: onBatch,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: AppButton(
                  label: t('高级设置'),
                  icon: Icons.tune_rounded,
                  small: true,
                  kind: AppButtonKind.outline,
                  expanded: true,
                  onPressed: onAdvanced,
                ),
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: t('刷新资料与数量'),
                visualDensity: VisualDensity.compact,
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 19, color: AppColors.muted),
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: AppText.h2.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 1),
        Text(label, style: AppText.tiny),
      ],
    );
  }
}

class _ResolveItem extends StatelessWidget {
  const _ResolveItem({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
        const SizedBox(width: 4),
        Text('$value', style: AppText.mono.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

/// 高级设置：播放线路 + 失效实时通知。
class _AdvancedSheet extends ConsumerStatefulWidget {
  const _AdvancedSheet({required this.account});

  final WxAccount account;

  @override
  ConsumerState<_AdvancedSheet> createState() => _AdvancedSheetState();
}

class _AdvancedSheetState extends ConsumerState<_AdvancedSheet> {
  List<Map<String, dynamic>> _lines = [];
  String _selected = '';
  bool _loading = true;
  bool _rtBusy = false;
  bool _rtOn = false;

  @override
  void initState() {
    super.initState();
    _rtOn = widget.account.realtimeNotify;
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(apiProvider).get('/api/play-lines');
      final saved = ref.read(prefsProvider).getString('play_line');
      String name = '';
      if (saved != null && saved.isNotEmpty) {
        try {
          name = asStr(asMap(jsonDecode(saved))['name']);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _lines = asMapList(d['lines']);
        _selected = name;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    }
  }

  Future<void> _saveLine() async {
    final prefs = ref.read(prefsProvider);
    if (_selected.isEmpty) {
      await prefs.remove('play_line');
    } else {
      final line = _lines.firstWhere((l) => asStr(l['name']) == _selected, orElse: () => <String, dynamic>{});
      await prefs.setString('play_line', jsonEncode({'name': _selected, 'ip': asStr(line['ip'])}));
    }
    if (mounted) {
      showToast(context, context.t('播放线路已保存'));
      Navigator.pop(context);
    }
  }

  Future<void> _toggleRt() async {
    if (_rtBusy) return;
    setState(() => _rtBusy = true);
    try {
      final d = await ref.read(apiProvider).post('/api/accounts/${widget.account.id}/realtime-notify', {'enabled': !_rtOn});
      final enabled = asBool(d['enabled']);
      setState(() => _rtOn = enabled);
      ref.read(wxAccountsProvider.notifier).replaceAccount(
        _copyAccount(widget.account, realtimeNotify: enabled),
      );
      if (mounted) {
        showToast(context, context.t(enabled ? '失效实时通知已开启（发现失效将自动邮件提醒）' : '失效实时通知已关闭'));
      }
    } catch (e) {
      if (mounted) showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _rtBusy = false);
    }
  }

  WxAccount _copyAccount(WxAccount a, {required bool realtimeNotify}) => WxAccount(
        id: a.id,
        nickname: a.nickname,
        alias: a.alias,
        userName: a.userName,
        headImg: a.headImg,
        biz: a.biz,
        status: a.status,
        videoCount: a.videoCount,
        audioCount: a.audioCount,
        imageCount: a.imageCount,
        refreshAt: a.refreshAt,
        createdAt: a.createdAt,
        realtimeNotify: realtimeNotify,
        today: a.today,
        week: a.week,
        month: a.month,
        year: a.year,
      );

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(t('高级设置 · {name}', args: {'name': widget.account.displayName})),
          Text(t('播放线路'), style: AppText.bodyStrong),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blue))),
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Column(
                children: [
                  _RadioRow(
                    label: t('系统（后台默认设置）'),
                    selected: _selected.isEmpty,
                    onTap: () => setState(() => _selected = ''),
                  ),
                  for (final l in _lines) ...[
                    const Divider(height: 1),
                    _RadioRow(
                      label: asStr(l['name']),
                      subtitle: asStr(l['ip']),
                      selected: _selected == asStr(l['name']),
                      onTap: () => setState(() => _selected = asStr(l['name'])),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(t('选择线路后为 http 播放，苹果手机不支持播放。'), style: AppText.small.copyWith(color: AppColors.blue)),
          const SizedBox(height: 12),
          AppButton(label: t('保存线路设置'), expanded: true, onPressed: _saveLine),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('失效实时通知'), style: AppText.bodyStrong),
                    const SizedBox(height: 4),
                    Text(
                      t('开启后系统按后台间隔（默认 5 分钟）检测该公众号；失效自动邮件提醒（密集 3 封后按时长退避，发完仍失效会自动关闭）。'),
                      style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400, height: 1.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Switch(
                value: _rtOn,
                onChanged: _rtBusy ? null : (_) => _toggleRt(),
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.blue,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({required this.label, required this.selected, required this.onTap, this.subtitle});

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 19,
              color: selected ? AppColors.blue : AppColors.faint,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.body.copyWith(fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(subtitle!, style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 添加公众号面板：选择方式 → 扫码 / 手动 / API。
class _AddAccountSheet extends ConsumerStatefulWidget {
  const _AddAccountSheet();

  @override
  ConsumerState<_AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends ConsumerState<_AddAccountSheet> {
  String _mode = 'choose'; // choose / qr / manual / api
  String _qrImage = '';
  String _sid = '';
  String _qrState = 'loading'; // loading / waiting / scanned / confirmed / cancelled / conflict / expired / error
  String _qrMsg = '';
  Timer? _timer;

  final _tokenCtrl = TextEditingController();
  final _cookieCtrl = TextEditingController();
  bool _manualBusy = false;
  String _manualMsg = '';

  @override
  void dispose() {
    _stopPoll();
    _tokenCtrl.dispose();
    _cookieCtrl.dispose();
    super.dispose();
  }

  void _stopPoll() {
    _timer?.cancel();
    _timer = null;
  }

  void _setMode(String m) {
    _stopPoll();
    setState(() => _mode = m);
    if (m == 'qr') _beginQr();
  }

  Future<void> _beginQr() async {
    _stopPoll();
    setState(() {
      _qrState = 'loading';
      _qrMsg = '';
      _qrImage = '';
      _sid = '';
    });
    try {
      final d = await ref.read(apiProvider).post('/api/accounts/qr/start');
      if (!mounted) return;
      setState(() {
        _qrImage = asStr(d['qr']);
        _sid = asStr(d['sid']);
        _qrState = 'waiting';
        _qrMsg = '请使用公众号管理员的微信扫码';
      });
      _timer = Timer.periodic(const Duration(milliseconds: 2500), (_) => _pollQr());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _qrState = 'error';
        _qrMsg = e is ApiException ? e.message : e.toString();
      });
    }
  }

  Future<void> _pollQr() async {
    if (_sid.isEmpty) return;
    try {
      final d = await ref.read(apiProvider).get('/api/accounts/qr/poll', query: {'sid': _sid});
      if (!mounted) return;
      final st = asStr(d['status'], 'waiting');
      if (st == 'waiting') return;
      if (st == 'scanned') {
        setState(() {
          _qrState = 'scanned';
          _qrMsg = '扫码成功，请在手机上确认授权';
        });
        return;
      }
      _stopPoll();
      if (st == 'confirmed') {
        setState(() {
          _qrState = 'confirmed';
          _qrMsg = asBool(d['rebind']) ? '已更新授权，登录态已刷新' : '添加成功';
        });
        await Future<void>.delayed(const Duration(milliseconds: 1100));
        if (mounted) Navigator.pop(context, true);
      } else if (st == 'cancelled') {
        setState(() {
          _qrState = 'cancelled';
          _qrMsg = '已取消登录';
        });
      } else if (st == 'conflict') {
        setState(() {
          _qrState = 'conflict';
          _qrMsg = asStr(d['message'], '该公众号已被其他账号绑定');
        });
      } else {
        setState(() {
          _qrState = 'expired';
          _qrMsg = '二维码已过期';
        });
      }
    } catch (_) {
      // 单次轮询失败继续
    }
  }

  Future<void> _submitManual() async {
    if (_manualBusy) return;
    final token = _tokenCtrl.text.trim();
    final cookie = _cookieCtrl.text.trim();
    if (token.isEmpty || cookie.isEmpty) {
      showToast(context, context.t('token 和 cookie 都必填'), error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _manualBusy = true;
      _manualMsg = '正在核验登录态…';
    });
    try {
      final d = await ref.read(apiProvider).post('/api/accounts/manual', {'token': token, 'cookie': cookie});
      if (!mounted) return;
      setState(() => _manualMsg = asBool(d['rebind']) ? '验证通过，已更新授权（正在后台重建索引）' : '验证通过，添加成功（正在后台索引全部视频）');
      showToast(context, '${context.t('添加成功')}：${asStr(asMap(d['account'])['nickname'])}');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _manualMsg = '');
      showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _manualBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final origin = ref.watch(settingsProvider.select((s) => s.serverUrl));
    final me = ref.watch(meProvider).value;
    final apiKey = (me?.user.apiKey.isNotEmpty ?? false) ? me!.user.apiKey : t('在用户中心获取');

    final title = switch (_mode) {
      'qr' => t('扫码授权'),
      'manual' => t('手动添加'),
      'api' => t('API 添加'),
      _ => t('选择添加方式'),
    };

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                children: [
                  if (_mode != 'choose')
                    IconButton(
                      onPressed: () => _setMode('choose'),
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    )
                  else
                    const SizedBox(width: 12),
                  Expanded(child: Text(title, style: AppText.h2)),
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _mode == 'choose'
                  ? Column(
                      children: [
                        _AddModeCard(
                          icon: Icons.qr_code_2_rounded,
                          title: t('扫码授权'),
                          desc: t('公众号管理员微信扫码，自动获取登录态与资料'),
                          badge: t('推荐'),
                          onTap: () => _setMode('qr'),
                        ),
                        const SizedBox(height: 10),
                        _AddModeCard(
                          icon: Icons.content_paste_rounded,
                          title: t('手动添加'),
                          desc: t('粘贴已抓取的 token 和 cookie，先核验再保存'),
                          onTap: () => _setMode('manual'),
                        ),
                        const SizedBox(height: 10),
                        _AddModeCard(
                          icon: Icons.api_rounded,
                          title: t('API 添加'),
                          desc: t('使用专属 API Key 调接口添加，适合程序对接'),
                          onTap: () => _setMode('api'),
                        ),
                      ],
                    )
                  : _mode == 'qr'
                      ? _buildQr(t)
                      : _mode == 'manual'
                          ? _buildManual(t)
                          : _buildApi(t, origin, apiKey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQr(AppStrings t) {
    final showImg = _qrImage.isNotEmpty && _qrState != 'confirmed' && _qrState != 'expired' && _qrState != 'cancelled' && _qrState != 'conflict' && _qrState != 'error';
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
          child: _qrState == 'confirmed'
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 54, color: AppColors.blue),
                    const SizedBox(height: 8),
                    Text(t(_qrMsg), style: AppText.bodyStrong.copyWith(color: AppColors.blue)),
                  ],
                )
              : showImg
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(opacity: _qrState == 'scanned' ? 0.15 : 1, child: Base64Image(data: _qrImage)),
                        if (_qrState == 'scanned') const Icon(Icons.check_circle_rounded, size: 54, color: AppColors.blue),
                      ],
                    )
                  : _qrState == 'loading'
                      ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.blue))
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.qr_code_2_rounded, size: 40, color: AppColors.faint),
                            const SizedBox(height: 8),
                            Text(t(_qrMsg.isEmpty ? '二维码已过期' : _qrMsg), textAlign: TextAlign.center, style: AppText.small),
                          ],
                        ),
        ),
        const SizedBox(height: 14),
        if (showImg || _qrState == 'scanned')
          Text(
            t(_qrMsg),
            textAlign: TextAlign.center,
            style: AppText.small.copyWith(color: _qrState == 'scanned' ? AppColors.blue : AppColors.muted, fontWeight: FontWeight.w600),
          ),
        if (_qrState == 'expired' || _qrState == 'cancelled' || _qrState == 'conflict' || _qrState == 'error') ...[
          if (_qrMsg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(t(_qrMsg), textAlign: TextAlign.center, style: AppText.small),
            ),
          AppButton(label: t('重新获取二维码'), kind: AppButtonKind.outline, small: true, onPressed: _beginQr),
        ],
      ],
    );
  }

  Widget _buildManual(AppStrings t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _tokenCtrl,
          label: t('MP 后台 token'),
          hint: t('登录后地址栏 token=xxx'),
          mono: true,
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _cookieCtrl,
          label: t('整段 Cookie'),
          hint: 'F12 -> Network -> 任一 /cgi-bin/ 请求的 Cookie 请求头整段',
          mono: true,
          maxLines: 4,
        ),
        if (_manualMsg.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            t(_manualMsg),
            style: AppText.small.copyWith(
              color: _manualMsg.contains('成功') || _manualMsg.contains('通过') ? AppColors.blue : AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 14),
        AppButton(
          label: t('验证并保存'),
          icon: Icons.verified_rounded,
          expanded: true,
          loading: _manualBusy,
          onPressed: _submitManual,
        ),
        const SizedBox(height: 10),
        Text(t('核验通过会自动获取昵称头像入库，并后台索引全部视频。'), style: AppText.small),
      ],
    );
  }

  Widget _buildApi(AppStrings t, String origin, String apiKey) {
    final text = 'GET  $origin/api/accounts/open/add\n     ?apikey=$apiKey&token=xxx&cookie=xxx\n\nPOST $origin/api/accounts/open/add\n{"apikey":"...","token":"xxx","cookie":"xxx"}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('用您的管理 API Key 调用下面接口，token 和 cookie 核验通过后自动绑定（无需登录页面；播放器 Key 不能调用管理接口）：'),
          style: AppText.small,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: SelectableText(text, style: AppText.mono.copyWith(fontSize: 11.5)),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('复制'),
                icon: Icons.copy_rounded,
                kind: AppButtonKind.soft,
                small: true,
                onPressed: () async {
                  await copyText(text);
                  if (context.mounted) showToast(context, context.t('已复制'));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(t('API Key 在「用户中心」查看与重置；接口会先核验登录态，通过才入库。'), style: AppText.small),
      ],
    );
  }
}

class _AddModeCard extends StatelessWidget {
  const _AddModeCard({required this.icon, required this.title, required this.desc, required this.onTap, this.badge});

  final IconData icon;
  final String title;
  final String desc;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, size: 23, color: AppColors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(title, style: AppText.h3),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      TagChip(badge!, kind: TagKind.blue),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(desc, style: AppText.small),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
        ],
      ),
    );
  }
}

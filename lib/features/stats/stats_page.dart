import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

/// 统计页面：概览（趋势 / 排名 / 健康度 / 配额 / IP / 最近访问）与访问日志。
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  int _days = 7;
  int _tab = 0;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  String _kind = 'all';
  int _logPage = 1;
  int _logTotalPages = 1;
  int _logTotal = 0;
  List<Map<String, dynamic>> _logItems = [];
  bool _logLoading = false;
  bool _logsLoaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _msg(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiProvider).get('/api/mypanel', query: {'days': _days});
      if (!mounted) return;
      setState(() => _data = d);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _msg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLogs({bool reset = false}) async {
    if (reset) {
      _logPage = 1;
    }
    setState(() => _logLoading = true);
    try {
      final d = await ref.read(apiProvider).get('/api/mypanel/logs', query: {
        'kind': _kind,
        'page': _logPage,
        'size': 20,
      });
      if (!mounted) return;
      setState(() {
        _logItems = asMapList(d['items']);
        _logTotal = asInt(d['total']);
        _logTotalPages = math.max(1, asInt(d['total_pages'], 1));
        _logsLoaded = true;
      });
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _logLoading = false);
    }
  }

  void _switchTab(int i) {
    setState(() => _tab = i);
    if (i == 1 && !_logsLoaded) _loadLogs(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.blue,
          backgroundColor: AppColors.white,
          onRefresh: () async {
            await _load();
            if (_tab == 1) await _loadLogs();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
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
                          Text(t('概览与统计'), style: AppText.h1),
                          const SizedBox(height: 4),
                          Text(t('只展示我名下公众号与网盘的被访问情况'), style: AppText.small),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: t('刷新'),
                      onPressed: () {
                        _load();
                        if (_tab == 1) _loadLogs();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 21, color: AppColors.inkSoft),
                    ),
                  ],
                ),
              ),
              SegmentedTabs(
                tabs: [t('概览'), t('访问日志')],
                index: _tab,
                onChanged: _switchTab,
              ),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _tab == 0 ? _buildOverview(t) : _buildLogs(t),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverview(AppStrings t) {
    if (_loading && _data == null) {
      return const KeyedSubtree(
        key: ValueKey('stat-loading'),
        child: LoadingList(count: 4, height: 96),
      );
    }
    if (_error != null && _data == null) {
      return KeyedSubtree(
        key: const ValueKey('stat-error'),
        child: ErrorView(message: _error!, onRetry: _load),
      );
    }
    final d = _data ?? const <String, dynamic>{};
    final wx = asMap(d['wx']);
    final cloud = asMap(d['cloud']);
    final quota = asMap(d['quota']);
    final timeline = asMapList(d['timeline']);
    final wxTop = asMapList(d['wx_res_top']);
    final cloudTop = asMapList(d['cloud_res_top']);
    final ipTop = asMapList(d['ip_top']);
    final recent = asMapList(d['recent']);
    final failRate = d['fail_rate'];
    final usage = asMap(quota['usage']);
    final dayUsed = asInt(asMap(usage['day'])['used']);
    final monthUsed = asInt(asMap(usage['month'])['used']);
    final rpm = asInt(quota['rpm']);
    final rpd = asInt(quota['rpd']);
    final rm = asInt(quota['rm']);
    final expiredTotal = asInt(wx['expired']) + asInt(cloud['expired']);

    return Column(
      key: const ValueKey('stat-overview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [7, 30, 90].map((day) {
            final active = _days == day;
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: TagChip(
                t('$day 天'),
                kind: active ? TagKind.blue : TagKind.outlined,
                onTap: () {
                  if (_days == day) return;
                  setState(() => _days = day);
                  _load();
                },
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        _StatGrid(children: [
          StatTile(value: '${asInt(wx['total'])}', label: t('公众号解析')),
          StatTile(value: '${asInt(wx['ok'])}', label: t('解析成功'), emphasize: true),
          StatTile(value: '${asInt(wx['fail'])}', label: t('解析失败')),
          StatTile(value: '${asInt(cloud['access'])}', label: t('网盘直链')),
          StatTile(value: '${asInt(cloud['fail'])}', label: t('直链异常')),
          StatTile(value: failRate == null ? '—' : '$failRate%', label: t('错误率')),
          StatTile(value: '${asInt(d['visitor_ips'])}', label: t('访问者 IP')),
          StatTile(value: '${asInt(cloud['avg_ms'])}ms', label: t('平均耗时')),
        ]),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(t('我的资源请求趋势'), style: AppText.h3)),
                  _LegendDot(color: AppColors.blue, label: t('公众号解析')),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _LegendDot(color: AppColors.blueLine, label: t('解析成功')),
                  const SizedBox(width: 12),
                  _LegendDot(color: AppColors.blue.withValues(alpha: 0.3), label: t('网盘直链')),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(height: 180, child: _TrendChart(items: timeline)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionTitle(t('被解析最多的公众号视频')),
        _RankCard(
          items: wxTop.map((e) => MapEntry(asStr(e['name'], asStr(e['wxv'])), asInt(e['count']))).toList(),
          emptyText: t('还没有解析记录'),
        ),
        const SizedBox(height: 18),
        SectionTitle(t('被访问最多的网盘文件')),
        _RankCard(
          items: cloudTop.map((e) => MapEntry(asStr(e['name'], '未知文件'), asInt(e['count']))).toList(),
          emptyText: t('还没有直链访问记录'),
        ),
        const SizedBox(height: 18),
        SectionTitle(t('账号健康')),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatGrid(
                gap: 8,
                children: [
                  StatTile(value: '${asInt(wx['accounts'])}', label: t('公众号'), compact: true),
                  StatTile(value: '${asInt(cloud['accounts'])}', label: t('网盘'), compact: true),
                  StatTile(value: '$expiredTotal', label: t('登录失效'), compact: true, emphasize: expiredTotal > 0),
                  StatTile(value: '${asInt(cloud['circuit'])}', label: t('已熔断'), compact: true),
                ],
              ),
              if (quota.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                _StatGrid(
                  gap: 8,
                  children: [
                    StatTile(value: t(asStr(quota['level_label'], '免费用户')), label: t('当前等级'), compact: true),
                    StatTile(
                      value: '${dayUsed}/${rpd > 0 ? rpd : '∞'}',
                      label: t('今日请求'),
                      compact: true,
                    ),
                    StatTile(
                      value: '${monthUsed}/${rm > 0 ? rm : '∞'}',
                      label: t('本月请求'),
                      compact: true,
                    ),
                    StatTile(value: rpm > 0 ? '$rpm' : '∞', label: t('次/分钟'), compact: true),
                  ],
                ),
                if (asBool(quota['exempt'])) ...[
                  const SizedBox(height: 10),
                  Text(t('特权账号：不受限流约束'), style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionTitle(t('谁在访问我的资源')),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: ipTop.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(child: Text(t('暂无访问记录'), style: AppText.small)),
                )
              : Column(
                  children: [
                    for (var i = 0; i < ipTop.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${i + 1}',
                                style: AppText.mono.copyWith(
                                  color: i < 3 ? AppColors.blue : AppColors.faint,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(asStr(ipTop[i]['ip'], '—'),
                                      style: AppText.mono.copyWith(color: AppColors.ink),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  if (asStr(ipTop[i]['geo']).isNotEmpty)
                                    Text(asStr(ipTop[i]['geo']), style: AppText.tiny.copyWith(color: AppColors.muted)),
                                ],
                              ),
                            ),
                            Text('${asInt(ipTop[i]['count'])}', style: AppText.bodyStrong.copyWith(color: AppColors.ink)),
                            const SizedBox(width: 4),
                            Text(t('次'), style: AppText.tiny),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 18),
        SectionTitle(t('最近访问')),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(child: Text(t('暂无记录'), style: AppText.small)),
                )
              : Column(
                  children: [
                    for (var i = 0; i < (recent.length > 10 ? 10 : recent.length); i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _RecentRow(item: recent[i]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildLogs(AppStrings t) {
    return Column(
      key: const ValueKey('stat-logs'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedTabs(
          tabs: [t('全部'), t('公众号'), t('网盘')],
          index: _kind == 'all' ? 0 : (_kind == 'wx' ? 1 : 2),
          dense: true,
          onChanged: (i) {
            final k = i == 0 ? 'all' : (i == 1 ? 'wx' : 'cloud');
            if (k == _kind) return;
            setState(() => _kind = k);
            _loadLogs(reset: true);
          },
        ),
        const SizedBox(height: 12),
        if (_logLoading && _logItems.isEmpty)
          const LoadingList(count: 4, height: 64)
        else if (_logItems.isEmpty)
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 26),
            child: Center(child: Text(t('暂无日志'), style: AppText.small)),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                for (var i = 0; i < _logItems.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _LogRow(item: _logItems[i]),
                ],
              ],
            ),
          ),
        if (_logTotalPages > 1) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(t('第 {p} / {t} 页 · 共 {n} 条', args: {'p': '$_logPage', 't': '$_logTotalPages', 'n': '$_logTotal'}),
                    style: AppText.small),
              ),
              AppButton(
                label: t('上一页'),
                small: true,
                kind: AppButtonKind.outline,
                onPressed: _logPage <= 1 || _logLoading
                    ? null
                    : () {
                        setState(() => _logPage -= 1);
                        _loadLogs();
                      },
              ),
              const SizedBox(width: 8),
              AppButton(
                label: t('下一页'),
                small: true,
                kind: AppButtonKind.outline,
                onPressed: _logPage >= _logTotalPages || _logLoading
                    ? null
                    : () {
                        setState(() => _logPage += 1);
                        _loadLogs();
                      },
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.children, this.gap = 10});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children.map((c) => SizedBox(width: w, child: c)).toList(),
        );
      },
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 5),
        Text(label, style: AppText.tiny.copyWith(color: AppColors.muted)),
      ],
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(child: Text(context.t('暂无数据'), style: AppText.small));
    }
    return CustomPaint(
      painter: _TrendPainter(
        items: items,
        grid: AppColors.border,
        blue: AppColors.blue,
        blueLine: AppColors.blueLine,
        faint: AppColors.faint,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.items,
    required this.grid,
    required this.blue,
    required this.blueLine,
    required this.faint,
  });

  final List<Map<String, dynamic>> items;
  final Color grid;
  final Color blue;
  final Color blueLine;
  final Color faint;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 6.0;
    const right = 6.0;
    const top = 8.0;
    const bottom = 22.0;
    final chartW = size.width - left - right;
    final chartH = size.height - top - bottom;
    if (chartW <= 0 || chartH <= 0) return;

    double maxV = 1;
    for (final it in items) {
      maxV = math.max(maxV, asInt(it['wx_total']).toDouble());
      maxV = math.max(maxV, asInt(it['wx_ok']).toDouble());
      maxV = math.max(maxV, asInt(it['cloud']).toDouble());
    }
    maxV = maxV * 1.15;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = top + chartH * i / 3;
      canvas.drawLine(Offset(left, y), Offset(left + chartW, y), gridPaint);
    }

    final n = items.length;
    final slot = chartW / n;

    // 柱状：网盘直链
    final barPaint = Paint()..color = blue.withValues(alpha: 0.28);
    final barW = math.min(12.0, slot * 0.42);
    for (var i = 0; i < n; i++) {
      final v = asInt(items[i]['cloud']).toDouble();
      if (v <= 0) continue;
      final h = chartH * (v / maxV);
      final cx = left + slot * (i + 0.5);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - barW / 2, top + chartH - h, barW, h),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, barPaint);
    }

    List<Offset> pointsOf(String key) {
      final pts = <Offset>[];
      for (var i = 0; i < n; i++) {
        final v = asInt(items[i][key]).toDouble();
        final x = left + slot * (i + 0.5);
        final y = top + chartH - chartH * (v / maxV);
        pts.add(Offset(x, y));
      }
      return pts;
    }

    final okPts = pointsOf('wx_ok');
    final okPaint = Paint()
      ..color = blueLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final okPath = Path()..moveTo(okPts.first.dx, okPts.first.dy);
    for (final p in okPts.skip(1)) {
      okPath.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(okPath, okPaint);

    final totalPts = pointsOf('wx_total');
    final totalPaint = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final totalPath = Path()..moveTo(totalPts.first.dx, totalPts.first.dy);
    for (final p in totalPts.skip(1)) {
      totalPath.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(totalPath, totalPaint);

    if (n <= 16) {
      final dotFill = Paint()..color = Colors.white;
      final dotStroke = Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (final p in totalPts) {
        canvas.drawCircle(p, 2.6, dotFill);
        canvas.drawCircle(p, 2.6, dotStroke);
      }
    }

    // X 轴标签：首 / 中 / 尾
    void label(String text, double x, {bool alignEnd = false, bool alignStart = false}) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontSize: 9.5, color: faint)),
        textDirection: TextDirection.ltr,
      )..layout();
      var dx = x - tp.width / 2;
      if (alignEnd) dx = x - tp.width;
      if (alignStart) dx = x;
      tp.paint(canvas, Offset(dx, size.height - tp.height - 2));
    }

    final labels = <int>[0];
    if (n > 2) labels.add(n ~/ 2);
    if (n > 1) labels.add(n - 1);
    for (final i in labels.toSet()) {
      label(asStr(items[i]['bucket']), left + slot * (i + 0.5),
          alignEnd: i == 0 ? true : false, alignStart: i == n - 1 && n > 1 && i != 0 ? true : false);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => oldDelegate.items != items;
}

class _RankCard extends StatelessWidget {
  const _RankCard({required this.items, required this.emptyText});

  final List<MapEntry<String, int>> items;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final list = items.take(8).toList();
    if (list.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Center(child: Text(emptyText, style: AppText.small)),
      );
    }
    var maxV = 1;
    for (final e in list) {
      maxV = math.max(maxV, e.value);
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        children: list.map((e) {
          final frac = (e.value / maxV).clamp(0.04, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body.copyWith(fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${e.value}', style: AppText.bodyStrong.copyWith(color: AppColors.blue)),
                    const SizedBox(width: 3),
                    Text(context.t('次'), style: AppText.tiny),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: frac,
                    minHeight: 6,
                    backgroundColor: AppColors.surface,
                    valueColor: const AlwaysStoppedAnimation(AppColors.blue),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final isWx = asStr(item['domain']) == 'wx';
    final ok = asBool(item['ok']);
    final ip = asStr(item['ip']);
    final geo = asStr(item['geo']);
    final ms = asInt(item['latency_ms']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: TagChip(isWx ? t('公众号') : t('网盘'), kind: isWx ? TagKind.blue : TagKind.neutral),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asStr(item['title'], '—'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 3),
                Text(
                  '${fmtTime(item['ts'])}${ip.isEmpty ? '' : ' · $ip'}${geo.isEmpty ? '' : ' · $geo'}${ms > 0 ? ' · ${ms}ms' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: TagChip(ok ? t('成功') : t('失败'), kind: ok ? TagKind.blue : TagKind.ink),
          ),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final isWx = asStr(item['domain']) == 'wx';
    final ok = asBool(item['ok']);
    final ip = asStr(item['ip']);
    final geo = asStr(item['geo']);
    final ms = asInt(item['latency_ms']);
    final kind = asStr(item['kind']);
    final visitor = asStr(item['visitor']);
    String label;
    if (isWx) {
      label = t({
        'play_v1': '播放解析',
        'play_json': 'JSON 解析',
        'wxv': 'WXV 直链',
        'wxvjson': 'WXV JSON',
        'apikey_wxv': 'API Key 直链',
        'apikey_wxvjson': 'API Key JSON',
      }[kind] ?? kind);
    } else {
      label = t({
        'file_access': '直连访问',
        'file_list': '浏览目录',
        'login': '登录',
        'auto_login': '自动重登',
        'auto_login_fail': '自动重登失败',
        'check': '定时检查',
        'check_fail': '检查失败',
      }[kind] ?? kind);
    }
    final title = asStr(item['title']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(isWx ? Icons.article_outlined : Icons.cloud_outlined, size: 16, color: isWx ? AppColors.blue : AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$label${title.isEmpty ? '' : ' · $title'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              TagChip(ok ? t('成功') : t('失败'), kind: ok ? TagKind.blue : TagKind.ink),
            ],
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(fmtTime(item['ts']), style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400)),
              if (ip.isNotEmpty) Text(ip, style: AppText.mono.copyWith(fontSize: 11.5)),
              if (geo.isNotEmpty) Text(geo, style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400)),
              if (ms > 0) Text('${ms}ms', style: AppText.mono.copyWith(fontSize: 11.5, color: AppColors.faint)),
              TagChip(visitor == 'admin' ? t('网盘主人') : t('访客直连'), kind: TagKind.neutral),
            ],
          ),
        ],
      ),
    );
  }
}

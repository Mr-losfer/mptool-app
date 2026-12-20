import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/media_preview_page.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';

String audioIdOf(Map<String, dynamic> it) => asStr(it['mediaid'], asStr(it['vid'], asStr(it['id'])));

/// 多选后的底部操作栏。
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.count,
    required this.isVideo,
    required this.onClear,
    required this.onAction,
    this.onCustomCopy,
  });

  final int count;
  final bool isVideo;
  final VoidCallback onClear;
  final ValueChanged<String> onAction;
  final VoidCallback? onCustomCopy;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final actions = isVideo
        ? <MapEntry<String, String>>[
            const MapEntry('links', '复制已选链接'),
            const MapEntry('both', '标题＋直链'),
            const MapEntry('play', '标题＋链接'),
            const MapEntry('custom', '自定义模板'),
          ]
        : <MapEntry<String, String>>[
            const MapEntry('titles', '复制标题'),
            const MapEntry('ids', '音频ID'),
            const MapEntry('links', '链接'),
            const MapEntry('both', '标题＋链接'),
          ];
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [BoxShadow(color: Color(0x140A0F1A), blurRadius: 18, offset: Offset(0, -6))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(t('已选 {n} 项', args: {'n': '$count'}), style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                  const Spacer(),
                  GestureDetector(
                    onTap: onClear,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Text(t('取消选择'), style: AppText.small.copyWith(color: AppColors.blue, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: actions.map((a) {
                  return AppButton(
                    label: t(a.value),
                    small: true,
                    kind: a.key == 'links' && isVideo ? AppButtonKind.primary : AppButtonKind.soft,
                    onPressed: () {
                      if (a.key == 'custom') {
                        onCustomCopy?.call();
                      } else {
                        onAction(a.key);
                      }
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.label, required this.desc, required this.url, this.trailing});

  final String label;
  final String desc;
  final String url;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: label, style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                      TextSpan(text: ' · ${t(desc)}', style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.mono.copyWith(fontSize: 11, color: AppColors.faint),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing ??
              AppButton(
                label: t('复制'),
                small: true,
                kind: AppButtonKind.soft,
                icon: Icons.copy_rounded,
                onPressed: () async {
                  await copyText(url);
                  if (context.mounted) showToast(context, context.t('已复制链接'));
                },
              ),
        ],
      ),
    );
  }
}

/// 公众号视频 / 图片链接面板（专属播放器、JSON、加密链接、公开分享）。
class WxLinkSheet extends ConsumerStatefulWidget {
  const WxLinkSheet({super.key, required this.account, required this.item, required this.type});

  final WxAccount account;
  final Map<String, dynamic> item;
  final String type;

  @override
  ConsumerState<WxLinkSheet> createState() => _WxLinkSheetState();
}

class _WxLinkSheetState extends ConsumerState<WxLinkSheet> {
  Map<String, dynamic>? _token;
  bool _loading = false;
  bool _sharing = false;
  String _shareUrl = '';

  @override
  void initState() {
    super.initState();
    if (widget.type == 'video') _fetchToken();
  }

  String _originOf() {
    // 通过 ApiClient 的 baseUrl 获取当前站点地址。
    return ref.read(apiProvider).serverUrl;
  }

  String _withLine(String url) {
    final saved = ref.read(prefsProvider).getString('play_line');
    if (saved == null || saved.isEmpty) return url;
    try {
      final m = asMap(jsonDecode(saved));
      final name = asStr(m['name']);
      if (name.isEmpty) return url;
      return '$url&line=${Uri.encodeComponent(name)}';
    } catch (_) {
      return url;
    }
  }

  Future<void> _fetchToken() async {
    setState(() => _loading = true);
    try {
      final d = await ref.read(apiProvider).post('/api/accounts/${widget.account.id}/play_tokens', {
        'items': [
          {'vid': asStr(widget.item['vid']), 'url': asStr(widget.item['url']), 'title': asStr(widget.item['title'])}
        ],
      });
      final list = asMapList(d['tokens']);
      if (!mounted) return;
      setState(() => _token = list.isEmpty ? null : list.first);
    } catch (_) {
      // 加密参数失败不影响其余链接。
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createShare() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final it = widget.item;
      final isImage = widget.type == 'image';
      final isAudio = widget.type == 'audio';
      final d = await ref.read(apiProvider).post('/api/shares', {
        'kind': 'wx',
        'account_id': widget.account.id,
        'file_id': isAudio ? audioIdOf(it) : (asStr(it['vid']).isNotEmpty ? asStr(it['vid']) : asStr(it['id'])),
        'name': asStr(it['title'], asStr(it['name'], '未命名文件')),
        'size': 0,
        'ftype': isAudio ? 'audio' : (isImage ? 'image' : 'video'),
      });
      final url = '${_originOf()}${asStr(asMap(d['share'])['url'])}';
      if (!mounted) return;
      setState(() => _shareUrl = url);
      showToast(context, context.t('分享链接已生成'));
    } catch (e) {
      if (mounted) showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final it = widget.item;
    final origin = _originOf();
    final playerKey = ref.watch(meProvider).value?.user.playerKey ?? '';
    final vid = asStr(it['vid']);
    final title = asStr(it['title'], asStr(it['name'], '未命名文件'));
    final isImage = widget.type == 'image';
    final wxvUrl = playerKey.isNotEmpty
        ? '$origin/${Uri.encodeComponent(playerKey)}/wxv?id=${Uri.encodeComponent(vid)}'
        : '$origin/wxv?id=${Uri.encodeComponent(vid)}';
    final wxvJson = playerKey.isNotEmpty
        ? '$origin/${Uri.encodeComponent(playerKey)}/wxvjson?id=${Uri.encodeComponent(vid)}'
        : '$origin/wxvjson?id=${Uri.encodeComponent(vid)}';

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.82),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.h2),
            const SizedBox(height: 2),
            Text(vid.isEmpty ? asStr(it['id']) : vid, style: AppText.mono.copyWith(color: AppColors.faint)),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: isImage
                    ? [
                        _LinkRow(
                          label: t('图片直链'),
                          desc: 'CDN 原图地址',
                          url: asStr(it['url'], asStr(it['cover'])),
                        ),
                      ]
                    : [
                        _LinkRow(label: t('专属播放器'), desc: '专属接口 302 跳转直链，直接放播放器', url: _withLine(wxvUrl)),
                        const Divider(height: 1),
                        _LinkRow(label: t('专属 JSON'), desc: '专属接口返回各画质列表', url: wxvJson),
                        if (_token != null) ...[
                          const Divider(height: 1),
                          _LinkRow(
                            label: t('加密播放'),
                            desc: '加密参数 302 跳转',
                            url: _withLine('$origin${asStr(_token!['play'])}'),
                          ),
                          const Divider(height: 1),
                          _LinkRow(label: t('加密 JSON'), desc: '加密参数 JSON', url: '$origin${asStr(_token!['json'])}'),
                        ],
                        if (_loading && _token == null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blue)),
                                const SizedBox(width: 8),
                                Text(t('正在生成加密参数…'), style: AppText.small),
                              ],
                            ),
                          ),
                      ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('公开分享'), style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                        const SizedBox(height: 2),
                        Text(t('任何人可访问的播放页，可随时取消'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                        if (_shareUrl.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(_shareUrl, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.blue)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_shareUrl.isNotEmpty)
                    AppButton(
                      label: t('复制'),
                      small: true,
                      kind: AppButtonKind.soft,
                      icon: Icons.copy_rounded,
                      onPressed: () async {
                        await copyText(_shareUrl);
                        if (context.mounted) showToast(context, context.t('分享链接已复制'));
                      },
                    )
                  else
                    AppButton(
                      label: _sharing ? t('生成中…') : t('分享'),
                      small: true,
                      kind: AppButtonKind.soft,
                      icon: Icons.share_outlined,
                      loading: _sharing,
                      onPressed: _createShare,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              t('常规链接依赖本地索引（每日定时同步）；加密链接不依赖索引、推荐对外使用。'),
              style: AppText.tiny.copyWith(fontWeight: FontWeight.w400, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// 公众号音频面板：官方接口、本站中转、标题+链接、公开分享与播放。
class AudioSheet extends ConsumerStatefulWidget {
  const AudioSheet({super.key, required this.account, required this.item});

  final WxAccount account;
  final Map<String, dynamic> item;

  @override
  ConsumerState<AudioSheet> createState() => _AudioSheetState();
}

class _AudioSheetState extends ConsumerState<AudioSheet> {
  bool _sharing = false;
  String _shareUrl = '';

  Future<void> _createShare() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final it = widget.item;
      final d = await ref.read(apiProvider).post('/api/shares', {
        'kind': 'wx',
        'account_id': widget.account.id,
        'file_id': audioIdOf(it),
        'name': asStr(it['title'], asStr(it['name'], '未命名文件')),
        'size': 0,
        'ftype': 'audio',
      });
      final url = '${ref.read(apiProvider).serverUrl}${asStr(asMap(d['share'])['url'])}';
      if (!mounted) return;
      setState(() => _shareUrl = url);
      showToast(context, context.t('分享链接已生成'));
    } catch (e) {
      if (mounted) showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final it = widget.item;
    final origin = ref.read(apiProvider).serverUrl;
    final mid = audioIdOf(it);
    final title = asStr(it['title'], asStr(it['name'], '未命名文件'));
    final official = 'https://res.wx.qq.com/voice/getvoice?mediaid=$mid';
    final relay = '$origin/voice/${Uri.encodeComponent(mid)}';

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.82),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.h2),
            const SizedBox(height: 2),
            Text(mid, style: AppText.mono.copyWith(color: AppColors.faint)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: t('播放'),
                    icon: Icons.play_arrow_rounded,
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => MediaPreviewPage(title: title, subtitle: mid, url: relay, kind: 'audio'),
                      ));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  _LinkRow(label: t('官方接口'), desc: 'res.wx.qq.com getvoice 直链', url: official),
                  const Divider(height: 1),
                  _LinkRow(label: t('本站中转'), desc: '/voice/ 302 跳转', url: relay),
                  const Divider(height: 1),
                  _LinkRow(label: t('标题 + 中转链接'), desc: '名称,链接 一行式', url: '$title,$relay'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('公开分享'), style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                        const SizedBox(height: 2),
                        Text(t('任何人可访问的播放页，可随时取消'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                        if (_shareUrl.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(_shareUrl, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.blue)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_shareUrl.isNotEmpty)
                    AppButton(
                      label: t('复制'),
                      small: true,
                      kind: AppButtonKind.soft,
                      icon: Icons.copy_rounded,
                      onPressed: () async {
                        await copyText(_shareUrl);
                        if (context.mounted) showToast(context, context.t('分享链接已复制'));
                      },
                    )
                  else
                    AppButton(
                      label: _sharing ? t('生成中…') : t('分享'),
                      small: true,
                      kind: AppButtonKind.soft,
                      icon: Icons.share_outlined,
                      loading: _sharing,
                      onPressed: _createShare,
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

/// 已选视频的自定义模板批量复制。
class CustomCopySheet extends ConsumerStatefulWidget {
  const CustomCopySheet({
    super.key,
    required this.list,
    required this.wxvUrlOf,
    required this.fetchTokens,
    required this.origin,
  });

  final List<Map<String, dynamic>> list;
  final String Function(String vid) wxvUrlOf;
  final Future<Map<String, Map<String, dynamic>>> Function(List<Map<String, dynamic>>) fetchTokens;
  final String origin;

  @override
  ConsumerState<CustomCopySheet> createState() => _CustomCopySheetState();
}

class _CustomCopySheetState extends ConsumerState<CustomCopySheet> {
  final List<String> _fields = ['title', 'vid'];
  final _sepCtrl = TextEditingController(text: ',');
  bool _busy = false;

  static const _pool = ['title', 'vid', 'wxv', 'play', 'duration', 'create_time', 'cover'];

  @override
  void dispose() {
    _sepCtrl.dispose();
    super.dispose();
  }

  String _label(String f, AppStrings t) => t({
        'title': '标题',
        'vid': '视频ID',
        'wxv': '常规链接',
        'play': '加密链接',
        'duration': '时长(秒)',
        'create_time': '创建时间',
        'cover': '封面',
      }[f] ?? f);

  String _sample(String f) => {
        'title': '测试电影',
        'vid': 'wxv_3628765870748532738',
        'wxv': 'https://…/wxv?id=wxv_xx',
        'play': 'https://…/play_v1?vid=…',
        'duration': '186',
        'create_time': '2026-10-14',
        'cover': 'https://…/cover.jpg',
      }[f] ??
      '';

  void _move(int i, int d) {
    final j = i + d;
    if (j < 0 || j >= _fields.length) return;
    setState(() {
      final f = _fields.removeAt(i);
      _fields.insert(j, f);
    });
  }

  Future<void> _apply() async {
    if (_busy) return;
    if (_fields.isEmpty) {
      showToast(context, context.t('至少保留一个字段'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      Map<String, Map<String, dynamic>> byVid = {};
      if (_fields.contains('play')) {
        byVid = await widget.fetchTokens(widget.list);
      }
      final sep = _sepCtrl.text.trim().isEmpty ? ',' : _sepCtrl.text.trim();
      String valueOf(Map<String, dynamic> it, String f) {
        switch (f) {
          case 'title':
            return asStr(it['title']);
          case 'vid':
            return asStr(it['vid']);
          case 'wxv':
            return widget.wxvUrlOf(asStr(it['vid']));
          case 'play':
            final tk = byVid[asStr(it['vid'])];
            return tk == null ? '' : '${widget.origin}${asStr(tk['play'])}';
          case 'duration':
            return asStr(it['duration']);
          case 'create_time':
            return fmtDate(it['create_time']);
          case 'cover':
            return asStr(it['cover']);
        }
        return '';
      }

      final lines = widget.list.map((it) => _fields.map((f) => valueOf(it, f)).join(sep)).join('\n');
      await copyText(lines);
      if (mounted) {
        showToast(context, context.t('已复制 {n} 条自定义内容', args: {'n': '${widget.list.length}'}));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final sep = _sepCtrl.text.isEmpty ? ',' : _sepCtrl.text;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(t('自定义模板'), subtitle: t('已选 {n} 项', args: {'n': '${widget.list.length}'})),
            Text(t('点击添加字段，拖动（或用 ← →）调整顺序：'), style: AppText.small),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: _pool.map((f) {
                final added = _fields.contains(f);
                return TagChip(
                  _label(f, t),
                  kind: added ? TagKind.neutral : TagKind.blue,
                  icon: added ? Icons.check_rounded : Icons.add_rounded,
                  onTap: () {
                    if (added) {
                      if (_fields.length <= 1) {
                        showToast(context, t('至少保留一个字段'), error: true);
                        return;
                      }
                      setState(() => _fields.remove(f));
                    } else {
                      setState(() => _fields.add(f));
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Text(t('已选字段（拖动排序）：'), style: AppText.small),
            const SizedBox(height: 8),
            ...List.generate(_fields.length, (i) {
              final f = _fields[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
                child: Row(
                  children: [
                    Text('${i + 1}. ${_label(f, t)}', style: AppText.bodyStrong.copyWith(fontSize: 13)),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 17,
                      color: i == 0 ? AppColors.faint.withValues(alpha: 0.4) : AppColors.inkSoft,
                      onPressed: i == 0 ? null : () => _move(i, -1),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 17,
                      color: i == _fields.length - 1 ? AppColors.faint.withValues(alpha: 0.4) : AppColors.inkSoft,
                      onPressed: i == _fields.length - 1 ? null : () => _move(i, 1),
                      icon: const Icon(Icons.arrow_forward_rounded),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 17,
                      onPressed: () {
                        if (_fields.length <= 1) {
                          showToast(context, t('至少保留一个字段'), error: true);
                          return;
                        }
                        setState(() => _fields.removeAt(i));
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(t('分隔符'), style: AppText.small.copyWith(color: AppColors.inkSoft)),
                const SizedBox(width: 10),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _sepCtrl,
                    style: AppText.mono,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      hintText: ',',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('格式预览（每行）：'), style: AppText.tiny),
                  const SizedBox(height: 4),
                  Text(_fields.map(_sample).join(sep), style: AppText.mono.copyWith(fontSize: 11)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppButton(label: t('复制'), expanded: true, loading: _busy, icon: Icons.copy_rounded, onPressed: _apply),
          ],
        ),
      ),
    );
  }
}

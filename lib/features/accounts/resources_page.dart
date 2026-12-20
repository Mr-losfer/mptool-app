import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/strings.dart';
import '../../core/media_preview_page.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import 'resource_sheets.dart';

/// 公众号素材库：视频 / 音频 / 图片的浏览、搜索、分页与链接复制。
class ResourcesPage extends ConsumerStatefulWidget {
  const ResourcesPage({super.key, required this.accountId});

  final int accountId;

  @override
  ConsumerState<ResourcesPage> createState() => _ResourcesPageState();
}

class _ResourcesPageState extends ConsumerState<ResourcesPage> {
  WxAccount? _acc;
  bool _accLoading = true;
  String? _accError;

  String _type = 'video';
  String _query = '';
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  int _page = 1;
  int _pageSize = 10;
  int _total = 0;
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  int _seq = 0;

  final Map<String, Map<String, dynamic>> _selected = {};
  final Map<String, Map<String, dynamic>> _tokenCache = {};

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _msg(Object e) => e is ApiException ? e.message : e.toString();

  String get origin => ref.read(settingsProvider).serverUrl;

  String _keyOf(Map<String, dynamic> it) {
    if (_type == 'video') return asStr(it['vid'], asStr(it['id']));
    if (_type == 'audio') return audioIdOf(it);
    return asStr(it['id'], asStr(it['name']));
  }

  String wxvUrlOf(String vid) {
    final key = ref.read(meProvider).value?.user.playerKey ?? '';
    final base = key.isNotEmpty
        ? '$origin/${Uri.encodeComponent(key)}/wxv?id=${Uri.encodeComponent(vid)}'
        : '$origin/wxv?id=${Uri.encodeComponent(vid)}';
    return withLine(base);
  }



  String withLine(String url) {
    final saved = ref.read(prefsProvider).getString('play_line');
    if (saved == null || saved.isEmpty) return url;
    try {
      final name = asStr(asMap(jsonDecode(saved))['name']);
      if (name.isEmpty) return url;
      return '$url&line=${Uri.encodeComponent(name)}';
    } catch (_) {
      return url;
    }
  }

  Future<void> _loadAccount() async {
    setState(() {
      _accLoading = true;
      _accError = null;
    });
    try {
      final d = await ref.read(apiProvider).get('/api/accounts/${widget.accountId}/info');
      if (!mounted) return;
      setState(() => _acc = WxAccount.fromJson(d));
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accLoading = false;
        _accError = _msg(e);
      });
    }
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiProvider).get('/api/accounts/${widget.accountId}/resources', query: {
        'type': _type,
        'begin': (_page - 1) * _pageSize,
        'count': _pageSize,
        'query': _query,
      });
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = asMapList(d['items']);
        _total = asInt(d['total'], _items.length);
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      if (e is ApiException && e.status == 409 && _acc != null) {
        final a = _acc!;
        setState(() {
          _acc = WxAccount(
            id: a.id,
            nickname: a.nickname,
            alias: a.alias,
            userName: a.userName,
            headImg: a.headImg,
            biz: a.biz,
            status: 'expired',
            videoCount: a.videoCount,
            audioCount: a.audioCount,
            imageCount: a.imageCount,
            refreshAt: a.refreshAt,
            createdAt: a.createdAt,
            realtimeNotify: a.realtimeNotify,
            today: a.today,
            week: a.week,
            month: a.month,
            year: a.year,
          );
        });
      }
      setState(() {
        _error = _msg(e);
        _items = [];
        _total = 0;
      });
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String v) {
    setState(() {}); // 刷新清除按钮
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 420), () {
      final q = v.trim();
      if (q == _query) return;
      setState(() {
        _query = q;
        _page = 1;
        _selected.clear();
      });
      _load();
    });
  }

  void _setType(String ty) {
    if (ty == _type) return;
    setState(() {
      _type = ty;
      _page = 1;
      _selected.clear();
      _searchCtrl.clear();
      _query = '';
      _items = [];
    });
    _load();
  }

  void _setPage(int p) {
    final totalPages = (_total / _pageSize).ceil().clamp(1, 100000);
    if (p < 1 || p > totalPages) return;
    setState(() {
      _page = p;
      _selected.clear();
    });
    _load();
  }

  Future<void> _copy(String text, String label) async {
    if (text.isEmpty) return;
    final ok = await copyText(text);
    if (!mounted) return;
    final short = text.length > 40 ? '${text.substring(0, 40)}…' : text;
    showToast(context, ok ? '$label · $short' : context.t('复制失败'), error: !ok);
  }

  Future<Map<String, Map<String, dynamic>>> _fetchTokens(List<Map<String, dynamic>> list) async {
    final need = list.where((it) => !_tokenCache.containsKey(asStr(it['vid']))).toList();
    if (need.isNotEmpty) {
      final d = await ref.read(apiProvider).post('/api/accounts/${widget.accountId}/play_tokens', {
        'items': need.map((it) => {'vid': asStr(it['vid']), 'url': asStr(it['url']), 'title': asStr(it['title'])}).toList(),
      });
      for (final tk in asMapList(d['tokens'])) {
        _tokenCache[asStr(tk['vid'])] = tk;
      }
    }
    final out = <String, Map<String, dynamic>>{};
    for (final it in list) {
      final tk = _tokenCache[asStr(it['vid'])];
      if (tk != null) out[asStr(it['vid'])] = tk;
    }
    return out;
  }

  List<Map<String, dynamic>> get _selectedList {
    final ordered = _items.where((it) => _selected.containsKey(_keyOf(it))).toList();
    final orderedKeys = ordered.map(_keyOf).toSet();
    for (final entry in _selected.entries) {
      if (!orderedKeys.contains(entry.key)) ordered.add(entry.value);
    }
    return ordered;
  }

  Future<void> _openLinkSheet(Map<String, dynamic> it) async {
    await showAppSheet<void>(context, builder: (_) => WxLinkSheet(account: _acc!, item: it, type: _type));
  }

  Future<void> _openAudioSheet(Map<String, dynamic> it) async {
    await showAppSheet<void>(context, builder: (_) => AudioSheet(account: _acc!, item: it));
  }

  void _openPreview(Map<String, dynamic> it) {
    final vid = asStr(it['vid']);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MediaPreviewPage(
        title: asStr(it['title'], vid),
        subtitle: vid,
        url: wxvUrlOf(vid),
        kind: 'video',
      ),
    ));
  }

  void _openAudioPreview(Map<String, dynamic> it) {
    final id = audioIdOf(it);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MediaPreviewPage(
        title: asStr(it['title'], asStr(it['name'], id)),
        subtitle: id,
        url: '$origin/voice/${Uri.encodeComponent(id)}',
        kind: 'audio',
      ),
    ));
  }

  Future<void> _batchCopyVideo(String mode) async {
    final list = _selectedList;
    if (list.isEmpty) return;
    if (mode == 'links') {
      await _copy(list.map((x) => wxvUrlOf(asStr(x['vid']))).join('\n'),
          context.t('已复制 {n} 条专属直链', args: {'n': '${list.length}'}));
    } else if (mode == 'both') {
      await _copy(list.map((x) => '${asStr(x['title'])},${wxvUrlOf(asStr(x['vid']))}').join('\n'),
          context.t('已复制 {n} 条标题＋专属直链', args: {'n': '${list.length}'}));
    } else if (mode == 'play') {
      try {
        final tokens = await _fetchTokens(list);
        final lines = list.map((x) {
          final tk = tokens[asStr(x['vid'])];
          return tk == null ? '' : '${asStr(x['title'])},${withLine('$origin${asStr(tk['play'])}')}';
        }).where((e) => e.isNotEmpty).toList();
        await _copy(lines.join('\n'), context.t('已复制 {n} 条标题＋链接', args: {'n': '${lines.length}'}));
      } catch (e) {
        if (mounted) showToast(context, context.t(_msg(e)), error: true);
      }
    }
  }

  Future<void> _batchCopyAudio(String mode) async {
    final list = _selectedList;
    if (list.isEmpty) return;
    String official(Map<String, dynamic> it) => 'https://res.wx.qq.com/voice/getvoice?mediaid=${audioIdOf(it)}';
    if (mode == 'titles') {
      await _copy(list.map((x) => asStr(x['title'], asStr(x['name']))).join('\n'),
          context.t('已复制 {n} 个标题', args: {'n': '${list.length}'}));
    } else if (mode == 'ids') {
      await _copy(list.map(audioIdOf).join('\n'), context.t('已复制 {n} 个音频ID', args: {'n': '${list.length}'}));
    } else if (mode == 'links') {
      await _copy(list.map(official).join('\n'), context.t('已复制 {n} 条音频链接', args: {'n': '${list.length}'}));
    } else if (mode == 'both') {
      await _copy(list.map((x) => '${asStr(x['title'], asStr(x['name']))},${official(x)}').join('\n'),
          context.t('已复制 {n} 条标题＋链接', args: {'n': '${list.length}'}));
    }
  }

  Future<void> _openCustomCopy() async {
    await showAppSheet<void>(
      context,
      builder: (_) => CustomCopySheet(
        list: _selectedList,
        wxvUrlOf: (vid) => wxvUrlOf(vid),
        fetchTokens: (list) => _fetchTokens(list),
        origin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final canBatch = _type == 'video' || _type == 'audio';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 12, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 22),
                        tooltip: t('返回'),
                      ),
                      if (_acc != null) ...[
                        AppAvatar(name: _acc!.displayName, imageUrl: _acc!.headImg, size: 40),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _acc?.displayName ?? (_accLoading ? '…' : t('公众号不存在')),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.h2.copyWith(fontSize: 16.5),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    t('素材库浏览与播放链接生成'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.tiny.copyWith(fontWeight: FontWeight.w400),
                                  ),
                                ),
                                if (_acc != null && !_acc!.isActive) ...[
                                  const SizedBox(width: 6),
                                  TagChip(t('已失效'), kind: TagKind.ink),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_accError != null)
                  Expanded(child: ErrorView(message: _accError!, onRetry: _loadAccount))
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      children: [
                        SegmentedTabs(
                          tabs: [t('视频'), t('音频'), t('图片')],
                          index: _type == 'video' ? 0 : (_type == 'audio' ? 1 : 2),
                          dense: true,
                          onChanged: (i) => _setType(i == 0 ? 'video' : (i == 1 ? 'audio' : 'image')),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: _onSearchChanged,
                                textInputAction: TextInputAction.search,
                                style: AppText.body.copyWith(color: AppColors.ink),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: t('搜索${_type == 'video' ? '视频' : _type == 'audio' ? '音频' : '图片'}名称…'),
                                  prefixIcon: const Padding(
                                    padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                                    child: Icon(Icons.search_rounded, size: 18, color: AppColors.faint),
                                  ),
                                  prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                  suffixIcon: _searchCtrl.text.isEmpty
                                      ? null
                                      : IconButton(
                                          iconSize: 16,
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            _onSearchChanged('');
                                          },
                                          icon: const Icon(Icons.close_rounded, color: AppColors.faint),
                                        ),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            PopupMenuButton<int>(
                              initialValue: _pageSize,
                              tooltip: t('每页数量'),
                              color: AppColors.white,
                              surfaceTintColor: Colors.transparent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                              onSelected: (v) {
                                setState(() {
                                  _pageSize = v;
                                  _page = 1;
                                  _selected.clear();
                                });
                                _load();
                              },
                              itemBuilder: (_) => [10, 30, 60, 100]
                                  .map((v) => PopupMenuItem<int>(
                                        value: v,
                                        height: 38,
                                        child: Text(t('$v 条/页'),
                                            style: AppText.body.copyWith(color: v == _pageSize ? AppColors.blue : AppColors.ink)),
                                      ))
                                  .toList(),
                              child: Container(
                                height: 42,
                                padding: const EdgeInsets.symmetric(horizontal: 9),
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(AppRadius.md),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('$_pageSize', style: AppText.bodyStrong.copyWith(fontSize: 13)),
                                    const SizedBox(width: 1),
                                    const Icon(Icons.expand_more_rounded, size: 17, color: AppColors.muted),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(child: _buildBody(t, canBatch)),
                ],
              ],
            ),
            if (_selected.isNotEmpty && _accError == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SelectionBar(
                  count: _selected.length,
                  isVideo: _type == 'video',
                  onClear: () => setState(_selected.clear),
                  onAction: (m) {
                    if (_type == 'video') {
                      _batchCopyVideo(m);
                    } else {
                      _batchCopyAudio(m);
                    }
                  },
                  onCustomCopy: _type == 'video' ? _openCustomCopy : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppStrings t, bool canBatch) {
    if (_loading && _items.isEmpty) {
      return const SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: LoadingList(count: 5, height: 92),
      );
    }
    if (_error != null && _items.isEmpty) {
      final needVip = _error!.contains('会员') || _error!.toLowerCase().contains('vip');
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          ErrorView(message: _error!, onRetry: _load),
          if (needVip)
            Center(
              child: AppButton(
                label: t('前往开通会员'),
                icon: Icons.workspace_premium_outlined,
                onPressed: () => context.go('/mine'),
              ),
            ),
        ],
      );
    }
    final totalPages = (_total / _pageSize).ceil().clamp(1, 100000);

    if (_type == 'image') {
      return RefreshIndicator(
        color: AppColors.blue,
        onRefresh: _load,
        child: _items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  EmptyState(
                    icon: Icons.image_outlined,
                    title: t(_query.isNotEmpty ? '没有找到匹配的内容' : '该类型暂无素材'),
                  ),
                ],
              )
            : GridView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.88,
                ),
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final it = _items[i];
                  final url = asStr(it['url'], asStr(it['cover']));
                  return AppCard(
                    padding: EdgeInsets.zero,
                    onTap: () => _openLinkSheet(it),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.lg - 1)),
                            child: Container(
                              color: AppColors.surface,
                              child: url.isEmpty
                                  ? const Icon(Icons.image_outlined, color: AppColors.faint)
                                  : Image.network(url,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, color: AppColors.faint)),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                          child: Text(
                            asStr(it['name'], asStr(it['title'], '图片')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      );
    }

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 2, 16, canBatch && _selected.isNotEmpty ? 104 : 28),
        children: [
          if (canBatch && _items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 2, right: 2),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final all = _items.every((it) => _selected.containsKey(_keyOf(it)));
                  setState(() {
                    if (all) {
                      for (final it in _items) {
                        _selected.remove(_keyOf(it));
                      }
                    } else {
                      for (final it in _items) {
                        _selected[_keyOf(it)] = it;
                      }
                    }
                  });
                },
                child: Row(
                  children: [
                    Icon(
                      _items.every((it) => _selected.containsKey(_keyOf(it)))
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 19,
                      color: _items.every((it) => _selected.containsKey(_keyOf(it))) ? AppColors.blue : AppColors.faint,
                    ),
                    const SizedBox(width: 6),
                    Text(t('全选本页（共 {n} 条）', args: {'n': '$_total'}), style: AppText.small),
                  ],
                ),
              ),
            ),
          if (_items.isEmpty)
            EmptyState(
              icon: Icons.search_off_rounded,
              title: t(_query.isNotEmpty ? '没有找到匹配的内容' : '该类型暂无素材'),
            )
          else
            ...List.generate(_items.length, (i) {
              final it = _items[i];
              final key = _keyOf(it);
              final selected = _selected.containsKey(key);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ResourceTile(
                  item: it,
                  type: _type,
                  selected: selected,
                  showCheckbox: canBatch,
                  onToggleSelect: () {
                    setState(() {
                      if (selected) {
                        _selected.remove(key);
                      } else {
                        _selected[key] = it;
                      }
                    });
                  },
                  onCopyVid: () {
                    if (_type == 'video') {
                      _copy(asStr(it['vid']), context.t('已复制 WXV'));
                    } else {
                      _copy(audioIdOf(it), context.t('已复制音频ID'));
                    }
                  },
                  onLink: () => _type == 'audio' ? _openAudioSheet(it) : _openLinkSheet(it),
                  onPreview: () {
                    if (_type == 'video') {
                      _openPreview(it);
                    } else {
                      _openAudioPreview(it);
                    }
                  },
                  onPlayAudio: () => _openAudioSheet(it),
                ),
              );
            }),
          _Pager(page: _page, totalPages: totalPages, total: _total, onPage: _setPage),
        ],
      ),
    );
  }
}

class _ResourceTile extends StatelessWidget {
  const _ResourceTile({
    required this.item,
    required this.type,
    required this.selected,
    required this.showCheckbox,
    required this.onToggleSelect,
    required this.onCopyVid,
    required this.onLink,
    required this.onPreview,
    required this.onPlayAudio,
  });

  final Map<String, dynamic> item;
  final String type;
  final bool selected;
  final bool showCheckbox;
  final VoidCallback onToggleSelect;
  final VoidCallback onCopyVid;
  final VoidCallback onLink;
  final VoidCallback onPreview;
  final VoidCallback onPlayAudio;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final isVideo = type == 'video';
    final cover = asStr(item['cover']);
    final title = asStr(item['title'], asStr(item['name'], t('（无标题）')));
    final vid = asStr(item['vid']);
    final mediaid = asStr(item['mediaid']);
    final status = asStr(item['status']);
    final dur = fmtDuration(item['duration']);
    final date = fmtDate(item['create_time']);
    final size = asStr(item['size']);

    return AppCard(
      padding: const EdgeInsets.all(10),
      color: selected ? AppColors.blueSoft.withValues(alpha: 0.5) : AppColors.white,
      borderColor: selected ? AppColors.blueLine : AppColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showCheckbox)
                GestureDetector(
                  onTap: onToggleSelect,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6, top: 11),
                    child: Icon(
                      selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      size: 20,
                      color: selected ? AppColors.blue : AppColors.faint,
                    ),
                  ),
                ),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 82,
                  height: 48,
                  color: AppColors.surface,
                  child: cover.isEmpty
                      ? Icon(isVideo ? Icons.movie_outlined : Icons.headphones_outlined, size: 20, color: AppColors.faint)
                      : Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            isVideo ? Icons.movie_outlined : Icons.headphones_outlined,
                            size: 20,
                            color: AppColors.faint,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.bodyStrong.copyWith(fontSize: 13.5, height: 1.35),
                          ),
                        ),
                        if (isVideo && status.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          TagChip(t(status), kind: status == '已通过' ? TagKind.blue : TagKind.neutral),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 8,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isVideo && vid.isNotEmpty)
                          GestureDetector(
                            onTap: onCopyVid,
                            child: Text(vid, style: AppText.mono.copyWith(fontSize: 11.5, color: AppColors.blue)),
                          ),
                        if (!isVideo && mediaid.isNotEmpty)
                          GestureDetector(
                            onTap: onCopyVid,
                            child: Text(mediaid,
                                style: AppText.mono.copyWith(fontSize: 11.5, color: AppColors.blue),
                                overflow: TextOverflow.ellipsis),
                          ),
                        if (dur.isNotEmpty)
                          Text(dur, style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w500)),
                        if (date.isNotEmpty)
                          Text(date, style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400)),
                        if (size.isNotEmpty && size != '0')
                          Text(size, style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (isVideo)
            Row(
              children: [
                Expanded(
                  child: AppButton(label: 'WXV', icon: Icons.copy_rounded, small: true, kind: AppButtonKind.outline, expanded: true, onPressed: onCopyVid),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(label: t('播放链接'), icon: Icons.link_rounded, small: true, kind: AppButtonKind.soft, expanded: true, onPressed: onLink),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(label: t('预览'), icon: Icons.play_arrow_rounded, small: true, kind: AppButtonKind.outline, expanded: true, onPressed: onPreview),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: AppButton(label: t('播放'), icon: Icons.play_arrow_rounded, small: true, kind: AppButtonKind.soft, expanded: true, onPressed: onPreview),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(label: t('音频ID'), icon: Icons.copy_rounded, small: true, kind: AppButtonKind.outline, expanded: true, onPressed: onCopyVid),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(label: t('链接'), icon: Icons.link_rounded, small: true, kind: AppButtonKind.outline, expanded: true, onPressed: onPlayAudio),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({required this.page, required this.totalPages, required this.total, required this.onPage});

  final int page;
  final int totalPages;
  final int total;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    if (totalPages <= 1) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(child: Text(t('共 {n} 条', args: {'n': '$total'}), style: AppText.tiny)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t('第 {p} / {t} 页 · 共 {n} 条', args: {'p': '$page', 't': '$totalPages', 'n': '$total'}),
              style: AppText.small,
            ),
          ),
          AppButton(label: t('上一页'), small: true, kind: AppButtonKind.outline, onPressed: page <= 1 ? null : () => onPage(page - 1)),
          const SizedBox(width: 6),
          AppButton(label: t('下一页'), small: true, kind: AppButtonKind.outline, onPressed: page >= totalPages ? null : () => onPage(page + 1)),
        ],
      ),
    );
  }
}

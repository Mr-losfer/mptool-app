import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/media_preview_page.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import 'cloud_export_sheet.dart';
import 'cloud_link_sheet.dart';

class _Crumb {
  const _Crumb(this.id, this.name);
  final String id;
  final String name;
}

/// 网盘文件：面包屑、搜索、排序、重命名/删除、直链、分享、m3u8 与批量导出。
class CloudFilesPage extends ConsumerStatefulWidget {
  const CloudFilesPage({super.key, required this.accountId});

  final int accountId;

  @override
  ConsumerState<CloudFilesPage> createState() => _CloudFilesPageState();
}

class _CloudFilesPageState extends ConsumerState<CloudFilesPage> {
  CloudAccount? _acc;
  String? _accError;
  List<_Crumb> _crumbs = [];
  List<CloudFile> _folders = [];
  List<CloudFile> _files = [];
  int _total = 0;
  int _page = 1;
  static const int _pageSize = 60;
  bool _loading = true;
  String? _error;
  int _seq = 0;
  String _sortBy = 'default';

  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _searchQuery = '';
  List<Map<String, dynamic>> _searchItems = [];
  bool _searchLoading = false;

  final Map<String, CloudFile> _selected = {};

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
  String get _origin => ref.read(apiProvider).serverUrl;
  String get _curPath => _crumbs.length <= 1 ? '' : _crumbs.skip(1).map((c) => c.name).join('/');
  String get _curFolderId => _crumbs.isEmpty ? '-11' : _crumbs.last.id;

  Future<void> _loadAccount() async {
    try {
      final d = await ref.read(apiProvider).get('/api/clouds/${widget.accountId}/info');
      if (!mounted) return;
      _acc = CloudAccount.fromJson(d);
      _crumbs = [_Crumb(_acc!.rootId.isEmpty ? '-11' : _acc!.rootId, _acc!.rootName.isEmpty ? context.t('全部文件') : _acc!.rootName)];
      setState(() {});
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _accError = _msg(e));
    }
  }

  Future<void> _load({bool force = false}) async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiProvider).get('/api/clouds/${widget.accountId}/files', query: {
        'folder_id': _curFolderId,
        'path': _curPath,
        'page': _page,
        'size': _pageSize,
        if (force) 'force': 1,
      });
      if (!mounted || seq != _seq) return;
      final folders = asMapList(d['folders']).map((j) => CloudFile.fromJson(j, folder: true, accountId: widget.accountId, path: joinCloudPath(_curPath, asStr(j['name'])))).toList();
      final files = asMapList(d['files']).map((j) => CloudFile.fromJson(j, folder: false, accountId: widget.accountId, path: joinCloudPath(_curPath, asStr(j['name'])))).toList();
      setState(() {
        _folders = folders;
        _files = files;
        _total = asInt(d['total'], folders.length + files.length);
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = _msg(e);
        _folders = [];
        _files = [];
        _total = 0;
      });
      if (e is ApiException && e.status == 409 && _acc != null) {
        final a = _acc!;
        _acc = CloudAccount.fromJson({..._accountJson(a), 'status': 'expired'});
        if (mounted) setState(() {});
      }
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _accountJson(CloudAccount a) => {
        'id': a.id,
        'plugin': a.plugin,
        'plugin_name': a.pluginName,
        'root_id': a.rootId,
        'root_name': a.rootName,
        'username': a.username,
        'owner': a.owner,
        'nickname': a.nickname,
        'avatar': a.avatar,
        'status': a.status,
        'status_msg': a.statusMsg,
        'capacity': a.capacity,
        'available': a.available,
        'used': a.used,
        'file_count': a.fileCount,
        'last_check_at': a.lastCheckAt,
        'last_ok_at': a.lastOkAt,
        'created_at': a.createdAt,
        'resolve_today': a.resolveToday,
        'resolve_month': a.resolveMonth,
        'resolve_year': a.resolveYear,
        'fail_total': a.failTotal,
        'login_fail_total': a.loginFailTotal,
      };

  Future<void> _refreshAccount() async {
    if (_acc == null) return;
    final old = _acc!;
    try {
      final d = await ref.read(apiProvider).post('/api/clouds/${old.id}/refresh');
      _acc = CloudAccount.fromJson(asMap(d['account']));
      if (mounted) setState(() {});
      await _load(force: true);
      if (mounted) showToast(context, context.t('重新登录成功'));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  void _enterFolder(CloudFile f) {
    setState(() {
      _crumbs = [..._crumbs, _Crumb(f.id, f.name)];
      _page = 1;
      _selected.clear();
      _folders = [];
      _files = [];
    });
    _load();
  }

  void _goCrumb(int index) {
    if (index == _crumbs.length - 1) return;
    setState(() {
      _crumbs = _crumbs.sublist(0, index + 1);
      _page = 1;
      _selected.clear();
      _folders = [];
      _files = [];
    });
    _load();
  }

  void _onSearchChanged(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 380), () {
      final q = v.trim();
      if (q == _searchQuery) return;
      setState(() {
        _searchQuery = q;
        _searchItems = [];
      });
      if (q.isNotEmpty) _runSearch();
    });
  }

  Future<void> _runSearch() async {
    final q = _searchQuery;
    if (q.isEmpty) return;
    setState(() => _searchLoading = true);
    try {
      final d = await ref.read(apiProvider).get('/api/clouds/${widget.accountId}/search', query: {'q': q, 'limit': 100});
      if (!mounted || q != _searchQuery) return;
      setState(() => _searchItems = asMapList(d['items']));
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  Future<void> _rename(CloudFile f) async {
    final ctrl = TextEditingController(text: f.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('重命名')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: AppText.body.copyWith(color: AppColors.ink),
          decoration: InputDecoration(hintText: ctx.t('新名称')),
          onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('取消'), style: const TextStyle(color: AppColors.muted))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(ctx.t('保存'))),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || name == f.name || !mounted) return;
    try {
      await ref.read(apiProvider).post('/api/clouds/${widget.accountId}/files/rename', {
        'file_id': f.id,
        'name': name,
        'is_folder': f.isFolder,
        'path': f.path,
      });
      if (mounted) {
        showToast(context, context.t('已改名'));
        _load();
      }
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  Future<void> _delete(CloudFile f) async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('删除'),
      message: context.t('确定删除「{name}」？', args: {'name': f.name}),
      confirmText: context.t('删除'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(apiProvider).post('/api/clouds/${widget.accountId}/files/delete', {
        'file_id': f.id,
        'name': f.name,
        'is_folder': f.isFolder,
        'path': f.path,
      });
      _selected.remove(f.id);
      if (mounted) {
        showToast(context, context.t('已删除'));
        _load();
      }
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    }
  }

  Future<void> _openLink(CloudFile f) async {
    await showAppSheet<void>(context, builder: (_) => CloudLinkSheet(accountId: widget.accountId, file: f, curPath: _curPath));
  }

  void _openPreview(CloudFile f) {
    final kind = cloudMediaKind(f);
    if (kind == 'file') {
      _openLink(f);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MediaPreviewPage(
        title: f.name,
        subtitle: fmtSize(f.size),
        url: cloudDLink(_origin, widget.accountId, joinCloudPath(_curPath, f.name)),
        kind: kind,
      ),
    ));
  }

  Future<void> _openM3u8(CloudFile f) async {
    await showAppSheet<void>(context, builder: (_) => _M3u8Sheet(accountId: widget.accountId, folder: f, folderPath: joinCloudPath(_curPath, f.name)));
  }

  Future<void> _openExport() async {
    await showCloudExportSheet(
      context,
      accountId: widget.accountId,
      folderId: _curFolderId,
      folderPath: _curPath,
      selectedFiles: _selected.values.toList(),
    );
  }

  Future<void> _copySelected(String mode) async {
    final list = _selected.values.toList();
    if (list.isEmpty) return;
    final lines = list.map((f) {
      final p = joinCloudPath(_curPath, f.name);
      final d = cloudDLink(_origin, widget.accountId, p);
      if (mode == 'links') return d;
      return '${f.name},$d';
    }).join('\n');
    final ok = await copyText(lines);
    if (mounted) {
      showToast(context, ok ? context.t('已复制 {n} 条', args: {'n': '${list.length}'}) : context.t('复制失败'), error: !ok);
    }
  }

  Future<void> _showActions(CloudFile f) async {
    final t = context.l;
    await showAppSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(f.name, subtitle: f.isFolder ? t('文件夹') : fmtSize(f.size)),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                children: [
                  if (!f.isFolder) _ActionRow(icon: Icons.link_rounded, label: t('复制链接'), onTap: () { Navigator.pop(ctx); _openLink(f); }),
                  if (!f.isFolder) _ActionRow(icon: Icons.play_circle_outline_rounded, label: t('预览'), onTap: () { Navigator.pop(ctx); _openPreview(f); }),
                  if (f.isFolder) _ActionRow(icon: Icons.playlist_play_rounded, label: t('m3u8 播放入口'), onTap: () { Navigator.pop(ctx); _openM3u8(f); }),
                  _ActionRow(icon: Icons.drive_file_rename_outline_rounded, label: t('重命名'), onTap: () { Navigator.pop(ctx); _rename(f); }),
                  _ActionRow(icon: Icons.delete_outline_rounded, label: t('删除'), onTap: () { Navigator.pop(ctx); _delete(f); }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<CloudFile> _sorted(List<CloudFile> list) {
    final copy = [...list];
    switch (_sortBy) {
      case 'name':
        copy.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case 'name_desc':
        copy.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
      case 'size':
        copy.sort((a, b) => a.size.compareTo(b.size));
      case 'size_desc':
        copy.sort((a, b) => b.size.compareTo(a.size));
      case 'time':
        copy.sort((a, b) => b.updated.compareTo(a.updated));
      case 'num':
        copy.sort((a, b) {
          final na = int.tryParse(a.name.replaceAll(RegExp(r'\D'), '')) ?? 0;
          final nb = int.tryParse(b.name.replaceAll(RegExp(r'\D'), '')) ?? 0;
          return na.compareTo(nb);
        });
    }
    return copy;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final totalPages = ((_total + _pageSize - 1) ~/ _pageSize).clamp(1, 100000);
    final hasSelection = _selected.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // 顶部
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 6, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 22),
                        tooltip: t('返回'),
                      ),
                      if (_acc != null) ...[
                        AppAvatar(name: _acc!.displayName, imageUrl: _acc!.avatar, size: 38),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _acc?.displayName ?? '…',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.h2.copyWith(fontSize: 16),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _acc == null ? '' : t('文件浏览与 302 直链生成'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.tiny.copyWith(fontWeight: FontWeight.w400),
                                  ),
                                ),
                                if (_acc != null && !_acc!.isActive) ...[
                                  const SizedBox(width: 6),
                                  TagChip(t('已失效'), kind: TagKind.ink, onTap: _refreshAccount),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: t('批量导出'),
                        onPressed: _acc == null ? null : _openExport,
                        icon: const Icon(Icons.file_download_outlined, size: 21, color: AppColors.inkSoft),
                      ),
                      IconButton(
                        tooltip: t('强制刷新'),
                        onPressed: _loading ? null : () async {
                          await _load(force: true);
                          if (mounted) showToast(context, context.t('已从网盘重新拉取当前目录'));
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 21, color: AppColors.inkSoft),
                      ),
                    ],
                  ),
                ),
                if (_accError != null)
                  Expanded(child: ErrorView(message: _accError!, onRetry: _loadAccount))
                else ...[
                  // 面包屑
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
                    child: SizedBox(
                      height: 32,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _crumbs.length,
                        separatorBuilder: (_, _) => const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 2),
                          child: Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.faint),
                        ),
                        itemBuilder: (_, i) {
                          final active = i == _crumbs.length - 1;
                          return Center(
                            child: GestureDetector(
                              onTap: () => _goCrumb(i),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: active ? AppColors.blueSoft : Colors.transparent,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  i == 0 && _acc != null && _acc!.rootName.isNotEmpty ? t(_acc!.rootName) : _crumbs[i].name,
                                  style: AppText.bodyStrong.copyWith(
                                    fontSize: 12.5,
                                    color: active ? AppColors.blue : AppColors.muted,
                                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  // 搜索 + 排序
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: _onSearchChanged,
                            textInputAction: TextInputAction.search,
                            style: AppText.body.copyWith(color: AppColors.ink),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: t('搜索全盘文件 / 文件夹名称…'),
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
                        PopupMenuButton<String>(
                          initialValue: _sortBy,
                          tooltip: t('排序方式'),
                          color: AppColors.white,
                          surfaceTintColor: Colors.transparent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                          onSelected: (v) => setState(() => _sortBy = v),
                          itemBuilder: (_) => const [
                            MapEntry('default', '默认排序'),
                            MapEntry('name', '名称 A→Z'),
                            MapEntry('name_desc', '名称 Z→A'),
                            MapEntry('size', '大小 小→大'),
                            MapEntry('size_desc', '大小 大→小'),
                            MapEntry('time', '时间 新→旧'),
                            MapEntry('num', '编号 小→大'),
                          ].map((e) => PopupMenuItem<String>(
                                value: e.key,
                                height: 38,
                                child: Text(t(e.value), style: AppText.body.copyWith(color: e.key == _sortBy ? AppColors.blue : AppColors.ink)),
                              )).toList(),
                          child: Container(
                            height: 42,
                            width: 42,
                            decoration: BoxDecoration(
                              color: AppColors.white,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Icon(Icons.sort_rounded, size: 20, color: AppColors.inkSoft),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(child: _buildBody(t)),
                ],
              ],
            ),
            if (hasSelection && _searchQuery.isEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _CloudSelBar(
                  count: _selected.length,
                  onClear: () => setState(_selected.clear),
                  onCopyLinks: () => _copySelected('links'),
                  onCopyNamed: () => _copySelected('named'),
                  onExport: _openExport,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppStrings t) {
    if (_searchQuery.isNotEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
        children: [
          if (_searchLoading)
            const LoadingList(count: 3, height: 62)
          else if (_searchItems.isEmpty)
            EmptyState(icon: Icons.search_off_rounded, title: t('没有匹配结果'), description: t('无匹配结果（仅搜索已浏览收录过的文件，可进入目录刷新索引）'))
          else
            ..._searchItems.map((it) {
              final isFolder = asBool(it['is_folder']);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  onTap: () {
                    if (isFolder) {
                      _searchCtrl.clear();
                      _searchQuery = '';
                      _searchItems = [];
                      _enterFolder(CloudFile(
                        id: asStr(it['id']),
                        name: asStr(it['name']),
                        isFolder: true,
                        size: 0,
                        updated: '',
                        extra: const {},
                        path: asStr(it['path']),
                        accountId: widget.accountId,
                        kind: 'folder',
                      ));
                    } else {
                      final p = asStr(it['path'], asStr(it['name']));
                      final slash = p.lastIndexOf('/');
                      final dir = slash >= 0 ? p.substring(0, slash) : '';
                      final probe = CloudFile(
                        id: asStr(it['id']),
                        name: asStr(it['name']),
                        isFolder: false,
                        size: asInt(it['size']),
                        updated: '',
                        extra: const {},
                        path: p,
                        accountId: widget.accountId,
                        kind: '',
                      );
                      showAppSheet<void>(
                        context,
                        builder: (_) => CloudLinkSheet(
                          accountId: widget.accountId,
                          file: CloudFile(
                            id: probe.id,
                            name: probe.name,
                            isFolder: false,
                            size: probe.size,
                            updated: '',
                            extra: const {},
                            path: p,
                            accountId: widget.accountId,
                            kind: cloudMediaKind(probe),
                          ),
                          curPath: dir,
                        ),
                      );
                    }
                  },
                  child: Row(
                    children: [
                      Icon(isFolder ? Icons.folder_rounded : Icons.insert_drive_file_outlined,
                          size: 21, color: isFolder ? AppColors.blue : AppColors.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(asStr(it['name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                            if (asStr(it['path']).isNotEmpty)
                              Text(asStr(it['path']), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                          ],
                        ),
                      ),
                      if (!isFolder) Text(fmtSize(asInt(it['size'])), style: AppText.tiny.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
              );
            }),
        ],
      );
    }

    if (_loading && _folders.isEmpty && _files.isEmpty) {
      return const SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 2, 16, 24),
        child: LoadingList(count: 5, height: 62),
      );
    }
    if (_error != null && _folders.isEmpty && _files.isEmpty) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    final folders = _sorted(_folders);
    final files = _sorted(_files);
    final totalPages = ((_total + _pageSize - 1) ~/ _pageSize).clamp(1, 100000);

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 0, 16, _selected.isNotEmpty ? 104 : 28),
        children: [
          if (folders.isEmpty && files.isEmpty)
            EmptyState(
              icon: Icons.folder_open_rounded,
              title: t('这个文件夹是空的'),
              description: _acc != null && !_acc!.isActive ? t('已失效，请返回重新授权') : null,
              action: _acc != null && !_acc!.isActive
                  ? AppButton(label: t('重新登录'), small: true, onPressed: _refreshAccount)
                  : null,
            )
          else ...[
            if (folders.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
                child: Text('${t('文件夹')} · ${folders.length}', style: AppText.tiny.copyWith(fontWeight: FontWeight.w600)),
              ),
              ...folders.map((f) => _row(f, t, isFolder: true)),
            ],
            if (files.isNotEmpty) ...[
              Padding(
                padding: EdgeInsets.fromLTRB(2, folders.isEmpty ? 2 : 12, 2, 6),
                child: Text('${t('文件')} · ${files.length}', style: AppText.tiny.copyWith(fontWeight: FontWeight.w600)),
              ),
              ...files.map((f) => _row(f, t, isFolder: false)),
            ],
          ],
          if (totalPages > 1) _pager(totalPages, t),
        ],
      ),
    );
  }

  Widget _row(CloudFile f, AppStrings t, {required bool isFolder}) {
    final selected = _selected.containsKey(f.id);
    final kind = cloudMediaKind(f);
    final icon = isFolder
        ? Icons.folder_rounded
        : (kind == 'video'
            ? Icons.movie_outlined
            : kind == 'audio'
                ? Icons.headphones_outlined
                : kind == 'image'
                    ? Icons.image_outlined
                    : Icons.insert_drive_file_outlined);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 4, 8),
        color: selected ? AppColors.blueSoft.withValues(alpha: 0.5) : AppColors.white,
        borderColor: selected ? AppColors.blueLine : AppColors.border,
        onTap: () {
          if (isFolder) {
            _enterFolder(f);
          } else {
            _openLink(f);
          }
        },
        onLongPress: () => _showActions(f),
        child: Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() {
                  if (selected) {
                    _selected.remove(f.id);
                  } else {
                    _selected[f.id] = f;
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Icon(
                  selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                  size: 20,
                  color: selected ? AppColors.blue : AppColors.faint,
                ),
              ),
            ),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: isFolder ? AppColors.blueSoft : AppColors.surface, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 19, color: isFolder ? AppColors.blue : AppColors.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text(
                    isFolder ? t('文件夹') : '${f.size > 0 ? fmtSize(f.size) : ''}${f.updated.isNotEmpty ? ' · ${fmtTime(f.updated)}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400),
                  ),
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _showActions(f),
              icon: const Icon(Icons.more_horiz_rounded, size: 20, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pager(int totalPages, AppStrings t) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t('第 {p} / {t} 页 · 共 {n} 条', args: {'p': '$_page', 't': '$totalPages', 'n': '$_total'}),
              style: AppText.small,
            ),
          ),
          AppButton(
            label: t('上一页'),
            small: true,
            kind: AppButtonKind.outline,
            onPressed: _page <= 1 || _loading
                ? null
                : () {
                    setState(() {
                      _page -= 1;
                      _selected.clear();
                    });
                    _load();
                  },
          ),
          const SizedBox(width: 6),
          AppButton(
            label: t('下一页'),
            small: true,
            kind: AppButtonKind.outline,
            onPressed: _page >= totalPages || _loading
                ? null
                : () {
                    setState(() {
                      _page += 1;
                      _selected.clear();
                    });
                    _load();
                  },
          ),
        ],
      ),
    );
  }
}

class _CloudSelBar extends StatelessWidget {
  const _CloudSelBar({
    required this.count,
    required this.onClear,
    required this.onCopyLinks,
    required this.onCopyNamed,
    required this.onExport,
  });

  final int count;
  final VoidCallback onClear;
  final VoidCallback onCopyLinks;
  final VoidCallback onCopyNamed;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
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
              Row(
                children: [
                  Expanded(
                    child: AppButton(label: t('复制已选链接'), small: true, kind: AppButtonKind.soft, expanded: true, icon: Icons.link_rounded, onPressed: onCopyLinks),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: AppButton(label: t('已选（编号,链接）'), small: true, kind: AppButtonKind.soft, expanded: true, icon: Icons.copy_rounded, onPressed: onCopyNamed),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: AppButton(label: t('批量导出'), small: true, expanded: true, icon: Icons.file_download_outlined, onPressed: onExport),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppColors.inkSoft),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: AppText.bodyStrong)),
            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.faint),
          ],
        ),
      ),
    );
  }
}

/// 文件夹 m3u8 检查结果面板。
class _M3u8Sheet extends ConsumerStatefulWidget {
  const _M3u8Sheet({required this.accountId, required this.folder, required this.folderPath});

  final int accountId;
  final CloudFile folder;
  final String folderPath;

  @override
  ConsumerState<_M3u8Sheet> createState() => _M3u8SheetState();
}

class _M3u8SheetState extends ConsumerState<_M3u8Sheet> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiProvider).get('/api/clouds/${widget.accountId}/m3u8-check', query: {
        'folder_id': widget.folder.id,
        'path': widget.folderPath,
      });
      if (!mounted) return;
      setState(() => _info = d);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final origin = ref.read(apiProvider).serverUrl;
    final info = _info ?? const <String, dynamic>{};
    final mode = asStr(info['mode']);
    final items = asMapList(info['items']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(t('m3u8 播放入口'), subtitle: widget.folder.name),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Column(
                children: [
                  SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.blue)),
                  SizedBox(height: 10),
                  Text('正在校验目录结构…'),
                ],
              )),
            )
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _load, compact: true)
          else if (mode == 'single') ...[
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText('$origin${asStr(info['url'])}', style: AppText.mono.copyWith(fontSize: 11.5)),
                  const SizedBox(height: 10),
                  AppButton(
                    label: t('复制M3U8'),
                    small: true,
                    kind: AppButtonKind.soft,
                    icon: Icons.copy_rounded,
                    onPressed: () async {
                      await copyText('$origin${asStr(info['url'])}');
                      if (context.mounted) showToast(context, context.t('已复制 m3u8 地址'));
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(t('该文件夹为单集内容（直接包含分片），可填入支持 HLS 的播放器播放。'), style: AppText.small),
          ] else if (mode == 'episodes') ...[
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          SizedBox(width: 26, child: Text('${i + 1}', style: AppText.mono.copyWith(color: AppColors.faint))),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(asStr(items[i]['name']), style: AppText.bodyStrong.copyWith(fontSize: 13)),
                                Text('$origin${asStr(items[i]['url'])}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.mono.copyWith(fontSize: 10.5, color: AppColors.faint)),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            icon: const Icon(Icons.copy_rounded, color: AppColors.muted),
                            onPressed: () async {
                              await copyText('$origin${asStr(items[i]['url'])}');
                              if (context.mounted) showToast(context, context.t('已复制链接'));
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: t('复制全部（编号,链接 每行一条）'),
              icon: Icons.copy_rounded,
              expanded: true,
              onPressed: () async {
                final lines = List.generate(items.length, (i) => '${i + 1},$origin${asStr(items[i]['url'])}').join('\n');
                await copyText(lines);
                if (context.mounted) showToast(context, context.t('已复制 {n} 条M3U8链接', args: {'n': '${items.length}'}));
              },
            ),
          ] else ...[
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('目录结构不符合生成要求'), style: AppText.bodyStrong),
                  const SizedBox(height: 6),
                  Text(t('正确结构：剧集文件夹下为各集子文件夹，每集子文件夹内直接包含 index.m3u8（两级）。'), style: AppText.small),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

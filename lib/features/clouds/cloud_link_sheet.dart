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

String cloudFileExt(CloudFile f) {
  final name = f.name;
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  const known = [
    'mp4', 'm3u8', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'ts', 'm4v', 'webm', 'rmvb',
    'mp3', 'flac', 'wav', 'm4a', 'aac', 'ape', 'ogg', 'wma',
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'srt', 'ass', 'txt', 'pdf',
  ];
  return known.contains(ext) ? ext : 'mp4';
}

String cloudMediaKind(CloudFile f) {
  final ext = cloudFileExt(f);
  if (['mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'ts', 'm4v', 'webm', 'rmvb', 'm3u8'].contains(ext)) return 'video';
  if (['mp3', 'flac', 'wav', 'm4a', 'aac', 'ape', 'ogg', 'wma'].contains(ext)) return 'audio';
  if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext)) return 'image';
  return 'file';
}

String joinCloudPath(String curPath, String name) => curPath.isEmpty ? name : '$curPath/$name';

String cloudDLink(String origin, int accountId, String filePath) {
  final encoded = filePath.split('/').map(Uri.encodeComponent).join('/');
  return '$origin/d/$accountId/$encoded';
}

String cloudDfileLink(String origin, int accountId, CloudFile f) =>
    '$origin/dfile/$accountId/${Uri.encodeComponent(f.id)}.${cloudFileExt(f)}';

String cloudDjsonLink(String origin, int accountId, String filePath) {
  final encoded = filePath.split('/').map(Uri.encodeComponent).join('/');
  return '$origin/djson/$accountId/$encoded';
}

/// 网盘文件链接面板：播放链接 / ID 直链 / JSON 接口 / 公开分享。
class CloudLinkSheet extends ConsumerStatefulWidget {
  const CloudLinkSheet({
    super.key,
    required this.accountId,
    required this.file,
    required this.curPath,
  });

  final int accountId;
  final CloudFile file;
  final String curPath;

  @override
  ConsumerState<CloudLinkSheet> createState() => _CloudLinkSheetState();
}

class _CloudLinkSheetState extends ConsumerState<CloudLinkSheet> {
  bool _sharing = false;
  String _shareUrl = '';

  String get _origin => ref.read(apiProvider).serverUrl;

  String get _path => joinCloudPath(widget.curPath, widget.file.name);

  Future<void> _createShare() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final d = await ref.read(apiProvider).post('/api/shares', {
        'kind': 'cloud',
        'account_id': widget.accountId,
        'file_id': widget.file.id,
        'path': _path,
        'name': widget.file.name,
        'size': widget.file.size,
      });
      final url = '$_origin${asStr(asMap(d['share'])['url'])}';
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
    final f = widget.file;
    final origin = _origin;
    final rows = <List<String>>[
      [t('播放链接'), t('按路径 302 跳转直链，可直接放播放器'), cloudDLink(origin, widget.accountId, _path)],
      [t('ID 直链'), t('按文件 ID 跳转，改名/移动不影响；后缀按文件类型'), cloudDfileLink(origin, widget.accountId, f)],
      [t('JSON 接口'), '/djson/ 返回 {code,url,name,size}', cloudDjsonLink(origin, widget.accountId, _path)],
    ];
    final kind = cloudMediaKind(f);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.82),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.h2),
            const SizedBox(height: 2),
            Text('${fmtSize(f.size)} · ${f.id}', style: AppText.mono.copyWith(color: AppColors.faint)),
            const SizedBox(height: 12),
            if (kind == 'video' || kind == 'audio' || kind == 'image') ...[
              AppButton(
                label: t('预览'),
                icon: Icons.play_circle_outline_rounded,
                expanded: true,
                onPressed: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => MediaPreviewPage(
                      title: f.name,
                      subtitle: fmtSize(f.size),
                      url: cloudDLink(origin, widget.accountId, _path),
                      kind: kind,
                    ),
                  ));
                },
              ),
              const SizedBox(height: 12),
            ],
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(rows[i][0], style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                                const SizedBox(height: 2),
                                Text(rows[i][1], style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                                const SizedBox(height: 3),
                                Text(rows[i][2], maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.faint)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppButton(
                            label: t('复制'),
                            small: true,
                            kind: AppButtonKind.soft,
                            icon: Icons.copy_rounded,
                            onPressed: () async {
                              await copyText(rows[i][2]);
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

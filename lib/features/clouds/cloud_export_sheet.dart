import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/strings.dart';
import '../../core/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import 'cloud_link_sheet.dart';

/// 网盘批量导出：递归导出当前文件夹或仅导出勾选文件。
Future<void> showCloudExportSheet(
  BuildContext context, {
  required int accountId,
  required String folderId,
  required String folderPath,
  required List<CloudFile> selectedFiles,
}) async {
  final done = await showAppSheet<bool>(
    context,
    builder: (_) => _CloudExportSheet(
      accountId: accountId,
      folderId: folderId,
      folderPath: folderPath,
      selectedFiles: selectedFiles,
    ),
  );
  if (done == true && context.mounted) {
    showToast(context, context.t('导出任务已创建'));
    context.push('/tasks');
  }
}

class _CloudExportSheet extends ConsumerStatefulWidget {
  const _CloudExportSheet({
    required this.accountId,
    required this.folderId,
    required this.folderPath,
    required this.selectedFiles,
  });

  final int accountId;
  final String folderId;
  final String folderPath;
  final List<CloudFile> selectedFiles;

  @override
  ConsumerState<_CloudExportSheet> createState() => _CloudExportSheetState();
}

class _CloudExportSheetState extends ConsumerState<_CloudExportSheet> {
  int _type = 1;
  String _scope = 'folder';
  bool _fullUrl = true;
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    if (_scope == 'selected' && widget.selectedFiles.where((f) => !f.isFolder).isEmpty) {
      showToast(context, context.t('请先勾选要导出的文件'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final selected = widget.selectedFiles
          .where((f) => !f.isFolder)
          .map((f) => {
                'id': f.id,
                'name': f.name,
                'path': joinCloudPath(widget.folderPath, f.name),
                'size': f.size,
              })
          .toList();
      await ref.read(apiProvider).post('/api/tasks/export/cloud', {
        'account_id': widget.accountId,
        'folder_id': widget.folderId,
        'folder_path': widget.folderPath,
        'type': _type,
        'sort': 'default',
        'scope': _scope,
        'selected': selected,
        'full_url': _fullUrl,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final formats = <List<String>>[
      [t('标题 + 路径直链'), '测试电影,/d/1/kino/x.mp4'],
      [t('仅路径直链'), '/d/1/kino/x.mp4'],
      [t('标题 + ID直链'), '测试电影,/dfile/1/123456.mp4'],
      [t('CSV 表格'), '标题,路径,大小,文件ID,路径直链,ID直链'],
      [t('标题 + 两种直链（最全）'), '测试电影,/d/1/kino/x.mp4,/dfile/1/123456.mp4'],
    ];
    final fileCount = widget.selectedFiles.where((f) => !f.isFolder).length;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(t('批量导出'), subtitle: widget.folderPath.isEmpty ? t('根目录') : widget.folderPath),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t('导出格式'), style: AppText.bodyStrong),
                  const SizedBox(height: 8),
                  ...List.generate(formats.length, (i) {
                    final active = _type == i + 1;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        color: active ? AppColors.blueSoft : AppColors.white,
                        borderColor: active ? AppColors.blue : AppColors.border,
                        onTap: () => setState(() => _type = i + 1),
                        child: Row(
                          children: [
                            Icon(
                              active ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                              size: 18,
                              color: active ? AppColors.blue : AppColors.faint,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(formats[i][0], style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                                  const SizedBox(height: 2),
                                  Text(formats[i][1],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.mono.copyWith(fontSize: 11, color: active ? AppColors.blue : AppColors.faint)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Text(t('导出范围'), style: AppText.bodyStrong),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: AppCard(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          color: _scope == 'folder' ? AppColors.blueSoft : AppColors.white,
                          borderColor: _scope == 'folder' ? AppColors.blue : AppColors.border,
                          onTap: () => setState(() => _scope = 'folder'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(_scope == 'folder' ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                      size: 17, color: _scope == 'folder' ? AppColors.blue : AppColors.faint),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(t('整个文件夹'), style: AppText.bodyStrong.copyWith(fontSize: 13))),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(t('递归导出所选文件夹及全部子目录'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppCard(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          color: _scope == 'selected' ? AppColors.blueSoft : AppColors.white,
                          borderColor: _scope == 'selected' ? AppColors.blue : AppColors.border,
                          onTap: () => setState(() => _scope = 'selected'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(_scope == 'selected' ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                      size: 17, color: _scope == 'selected' ? AppColors.blue : AppColors.faint),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(t('仅勾选文件'), style: AppText.bodyStrong.copyWith(fontSize: 13))),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(t('已选 {n} 项', args: {'n': '$fileCount'}), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t('完整直链（含站点域名）'), style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                              Text(t('站内相对路径（/d/…）'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                            ],
                          ),
                        ),
                        Switch(
                          value: _fullUrl,
                          onChanged: (v) => setState(() => _fullUrl = v),
                          activeThumbColor: Colors.white,
                          activeTrackColor: AppColors.blue,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(t('任务后台执行，完成后到「任务中心」下载。'), style: AppText.tiny.copyWith(fontWeight: FontWeight.w400)),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: AppButton(label: t('取消'), kind: AppButtonKind.outline, onPressed: _busy ? null : () => Navigator.pop(context, false)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: AppButton(label: t('创建导出任务'), loading: _busy, onPressed: _submit),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

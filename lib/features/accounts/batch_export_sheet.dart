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

/// 公众号批量复制（VIP）：选择导出格式、范围并创建导出任务。
Future<void> showBatchExportSheet(BuildContext context, WidgetRef ref, WxAccount account) async {
  final me = ref.read(meProvider).value;
  if (me == null || !me.user.isVip) {
    final go = await showConfirmDialog(
      context,
      title: context.t('批量复制（VIP 专属）'),
      message: context.t('批量复制为 VIP 会员专属功能。是否立即前往购买 VIP 会员？'),
      confirmText: context.t('前往开通会员'),
    );
    if (go && context.mounted) context.go('/mine');
    return;
  }
  if (!context.mounted) return;
  final done = await showAppSheet<bool>(
    context,
    builder: (_) => _BatchExportSheet(account: account),
  );
  if (done == true && context.mounted) {
    showToast(context, context.t('任务已创建，正在前往任务中心'));
    context.push('/tasks');
  }
}

class _BatchExportSheet extends ConsumerStatefulWidget {
  const _BatchExportSheet({required this.account});

  final WxAccount account;

  @override
  ConsumerState<_BatchExportSheet> createState() => _BatchExportSheetState();
}

class _BatchExportSheetState extends ConsumerState<_BatchExportSheet> {
  int _type = 1;
  String _scope = 'all';
  int _from = 1;
  int _to = 1;
  bool _busy = false;
  List<String> _fields = ['title', 'url_wxv', 'url_play'];
  final _sepCtrl = TextEditingController(text: ',');

  static const _allFields = ['title', 'wxv', 'url_wxv', 'url_play', 'duration', 'create_time', 'cover'];

  @override
  void dispose() {
    _sepCtrl.dispose();
    super.dispose();
  }

  String _label(String f, AppStrings t) => t({
        'title': '标题',
        'wxv': 'WXV',
        'url_wxv': '专属直链',
        'url_play': '加密链接',
        'duration': '时长',
        'create_time': '时间',
        'cover': '封面',
      }[f] ?? f);

  String _sample(String f) => {
        'title': '测试电影',
        'wxv': 'wxv_3628765870748532738',
        'url_wxv': 'https://…/你的播放器Key/wxv?id=wxv_3628…',
        'url_play': 'https://…/play_v1?vid=…',
        'duration': '186',
        'create_time': '2026-10-14',
        'cover': 'https://…/cover.jpg',
      }[f] ??
      '';

  void _move(int index, int delta) {
    final j = index + delta;
    if (j < 0 || j >= _fields.length) return;
    setState(() {
      final item = _fields.removeAt(index);
      _fields.insert(j, item);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_scope == 'pages' && !(_from >= 1 && _to >= _from)) {
      showToast(context, context.t('页码范围不正确'), error: true);
      return;
    }
    if (_type == 6 && _fields.isEmpty) {
      showToast(context, context.t('自定义模板至少选择一个字段'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final d = await ref.read(apiProvider).post('/api/tasks/export', {
        'account_id': widget.account.id,
        'type': _type,
        'scope': _scope,
        'page_from': _from,
        'page_to': _to,
        'custom': {'fields': _fields, 'sep': _sepCtrl.text.trim().isEmpty ? ',' : _sepCtrl.text.trim()},
      });
      if (d['task'] == null && d['id'] == null) {
        // 接口可能直接返回任务字典，忽略，继续跳转。
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showToast(context, context.t(e is ApiException ? e.message : e.toString()), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final formats = <List<String>>[
      [t('标题 + 专属直链'), 'TestMovie,https://…/你的播放器Key/wxv?id=wxv_xx'],
      [t('标题 + WXV'), 'test,wxv_xx'],
      [t('标题 + 加密播放链接'), 'test,https://…/play_v1?vid=…'],
      [t('标题 + WXV + 专属 + 加密'), 'test,wxv_xx,专属直链,加密链接'],
      [t('CSV 表格'), '标题,封面,wxv,专属直链,加密链接,时长,时间'],
      [t('自定义模板'), t('自由选择字段与分隔符')],
    ];
    final preview = _fields.map(_sample).join(_sepCtrl.text.isEmpty ? ',' : _sepCtrl.text);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(t('批量复制 · {name}', args: {'name': widget.account.displayName})),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t('导出格式'), style: AppText.bodyStrong),
                  const SizedBox(height: 10),
                  ...List.generate(formats.length, (i) {
                    final val = i + 1;
                    final active = _type == val;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        color: active ? AppColors.blueSoft : AppColors.white,
                        borderColor: active ? AppColors.blue : AppColors.border,
                        onTap: () => setState(() => _type = val),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                active ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                size: 18,
                                color: active ? AppColors.blue : AppColors.faint,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(formats[i][0], style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                                  const SizedBox(height: 3),
                                  Text(
                                    formats[i][1],
                                    style: AppText.mono.copyWith(fontSize: 11, color: active ? AppColors.blue : AppColors.faint),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  if (_type == 6) ...[
                    const SizedBox(height: 6),
                    Text(t('点击添加字段，拖动（或用 ← →）调整顺序：'), style: AppText.small),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: _allFields.map((f) {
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
                    if (_fields.isEmpty)
                      Text(t('从上方点击添加字段'), style: AppText.tiny)
                    else
                      ...List.generate(_fields.length, (i) {
                        final f = _fields[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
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
                                color: AppColors.ink,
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
                          Text(preview, style: AppText.mono.copyWith(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(t('批量数量'), style: AppText.bodyStrong),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    onTap: () => setState(() => _scope = 'all'),
                    child: Row(
                      children: [
                        Icon(_scope == 'all' ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            size: 18, color: _scope == 'all' ? AppColors.blue : AppColors.faint),
                        const SizedBox(width: 10),
                        Text(t('全部（{n} 条）', args: {'n': '${widget.account.videoCount}'}), style: AppText.body),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    onTap: () => setState(() => _scope = 'pages'),
                    child: Row(
                      children: [
                        Icon(_scope == 'pages' ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            size: 18, color: _scope == 'pages' ? AppColors.blue : AppColors.faint),
                        const SizedBox(width: 10),
                        Text(t('第'), style: AppText.body),
                        const SizedBox(width: 6),
                        _PageInput(
                          value: _from,
                          onChanged: (v) => setState(() {
                            _from = v;
                            _scope = 'pages';
                          }),
                        ),
                        const SizedBox(width: 6),
                        Text(t('页 到 第'), style: AppText.body),
                        const SizedBox(width: 6),
                        _PageInput(
                          value: _to,
                          onChanged: (v) => setState(() {
                            _to = v;
                            _scope = 'pages';
                          }),
                        ),
                        const SizedBox(width: 6),
                        Text(t('页'), style: AppText.body),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('  ${t('（每页 50 条）')}', style: AppText.tiny),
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
                    child: AppButton(
                      label: t('取消'),
                      kind: AppButtonKind.outline,
                      onPressed: _busy ? null : () => Navigator.pop(context, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: t('确认提交任务'),
                      loading: _busy,
                      onPressed: _submit,
                    ),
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

class _PageInput extends StatefulWidget {
  const _PageInput({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_PageInput> createState() => _PageInputState();
}

class _PageInputState extends State<_PageInput> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
  }

  @override
  void didUpdateWidget(covariant _PageInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _ctrl.text != '${widget.value}') {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 54,
      child: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: AppText.mono.copyWith(color: AppColors.ink),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        ),
        onChanged: (v) => widget.onChanged(int.tryParse(v) ?? 1),
      ),
    );
  }
}

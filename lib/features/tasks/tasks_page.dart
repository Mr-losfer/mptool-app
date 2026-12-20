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

/// 任务中心：导出任务进度与结果获取。
class TasksPage extends ConsumerStatefulWidget {
  const TasksPage({super.key});

  @override
  ConsumerState<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends ConsumerState<TasksPage> {
  List<ExportTask> _tasks = [];
  bool _loading = true;
  String? _error;
  Timer? _timer;
  int? _fetchingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _msg(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await ref.read(apiProvider).get('/api/tasks');
      if (!mounted) return;
      final list = asMapList(d['tasks']).map(ExportTask.fromJson).toList();
      setState(() {
        _tasks = list;
        _error = null;
      });
      _schedulePoll();
    } catch (e) {
      if (!mounted) return;
      if (!silent) setState(() => _error = _msg(e));
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _schedulePoll() {
    _timer?.cancel();
    final active = _tasks.any((t) => t.status == 'pending' || t.status == 'running' || t.status == 'processing');
    if (!active) return;
    _timer = Timer(const Duration(seconds: 4), () => _load(silent: true));
  }

  Future<void> _copyResult(ExportTask t) async {
    if (_fetchingId != null) return;
    setState(() => _fetchingId = t.id);
    try {
      final text = await ref.read(apiProvider).getText('/api/tasks/${t.id}/download');
      final ok = await copyText(text);
      if (!mounted) return;
      showToast(context, ok ? context.t('已复制') : context.t('复制失败'), error: !ok);
    } catch (e) {
      if (mounted) showToast(context, context.t(_msg(e)), error: true);
    } finally {
      if (mounted) setState(() => _fetchingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(t('任务中心')),
        actions: [
          IconButton(
            tooltip: t('刷新'),
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, size: 21, color: AppColors.inkSoft),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.blue,
        backgroundColor: AppColors.white,
        onRefresh: _load,
        child: _loading && _tasks.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: const [LoadingList(count: 4, height: 104)],
              )
            : _error != null && _tasks.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 24),
                    children: [ErrorView(message: _error!, onRetry: _load)],
                  )
                : _tasks.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 60, 16, 24),
                        children: [
                          EmptyState(
                            icon: Icons.task_alt_rounded,
                            title: t('暂无任务'),
                            description: t('在公众号卡片点「批量复制」，或在网盘文件页点「批量导出」即可创建任务'),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                        children: [
                          ..._tasks.map((task) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _TaskCard(
                                  task: task,
                                  copying: _fetchingId == task.id,
                                  onCopy: () => _copyResult(task),
                                ),
                              )),
                        ],
                      ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.copying, required this.onCopy});

  final ExportTask task;
  final bool copying;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    final status = task.status;
    final done = status == 'done' || status == 'success' || status == 'finished';
    final failed = status == 'failed' || status == 'error';
    final label = done
        ? t('已完成')
        : failed
            ? t('失败')
            : (status == 'pending' ? t('排队中') : t('执行中'));
    final kind = t(task.kind == 'cloud' ? '网盘' : '公众号');
    final showProgress = !done && !failed && task.total > 0;
    final frac = task.total > 0 ? (task.done / task.total).clamp(0.0, 1.0) : 0.0;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(task.kind == 'cloud' ? Icons.cloud_outlined : Icons.article_outlined, size: 19, color: AppColors.blue),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${t(kind)} · ${t('批量导出')} #${task.id}', style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                    const SizedBox(height: 2),
                    Text(
                      fmtFullTime(task.createdAt),
                      style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
              TagChip(label, kind: done ? TagKind.blue : (failed ? TagKind.ink : TagKind.neutral)),
            ],
          ),
          if (showProgress) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: frac > 0 ? frac : null,
                minHeight: 6,
                backgroundColor: AppColors.surface,
                valueColor: const AlwaysStoppedAnimation(AppColors.blue),
              ),
            ),
            const SizedBox(height: 6),
            Text(t('进度 {done}/{total}', args: {'done': '${task.done}', 'total': '${task.total}'}), style: AppText.tiny.copyWith(color: AppColors.muted, fontWeight: FontWeight.w500)),
          ],
          if (done && task.resultName.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: Row(
                children: [
                  const Icon(Icons.description_outlined, size: 16, color: AppColors.blue),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(task.resultName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.mono.copyWith(fontSize: 11.5)),
                  ),
                ],
              ),
            ),
          ],
          if (failed && task.error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(t(task.error), style: AppText.small.copyWith(color: AppColors.ink)),
          ],
          if (done) ...[
            const SizedBox(height: 10),
            AppButton(
              label: t('复制结果'),
              icon: Icons.copy_all_rounded,
              small: true,
              expanded: true,
              kind: AppButtonKind.soft,
              loading: copying,
              onPressed: onCopy,
            ),
          ],
        ],
      ),
    );
  }
}

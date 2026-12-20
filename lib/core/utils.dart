import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme/app_theme.dart';

/// 复制文本到剪贴板并返回是否成功。
Future<bool> copyText(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return false;
  }
}

/// 轻量提示条。
void showToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(milliseconds: 2200),
      backgroundColor: error ? AppColors.ink : AppColors.ink.withValues(alpha: 0.94),
      content: Row(
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              color: error ? AppColors.blueLine : AppColors.blueLine, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(message, maxLines: 3, overflow: TextOverflow.ellipsis)),
        ],
      ),
    ),
  );
}

/// 统一确认弹窗（黑白蓝配色）。
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String? confirmText,
  String? cancelText,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: Text(cancelText ?? '取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: danger ? AppColors.ink : AppColors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          ),
          child: Text(confirmText ?? '确定'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

String fmtSize(num bytes) {
  final v = bytes.toDouble();
  if (v <= 0) return '—';
  if (v >= 1073741824) return '${(v / 1073741824).toStringAsFixed(2)} GB';
  if (v >= 1048576) return '${(v / 1048576).toStringAsFixed(1)} MB';
  if (v >= 1024) return '${(v / 1024).toStringAsFixed(0)} KB';
  return '${v.toInt()} B';
}

String _pad(int n) => n.toString().padLeft(2, '0');

/// 兼容 ISO 字符串与 Unix 秒级时间戳。
DateTime? parseAnyTime(dynamic v) {
  if (v == null) return null;
  if (v is int) {
    if (v <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true).toLocal();
  }
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  final n = int.tryParse(s);
  if (n != null) return DateTime.fromMillisecondsSinceEpoch(n * 1000, isUtc: true).toLocal();
  return DateTime.tryParse(s)?.toLocal();
}

String fmtDate(dynamic v) {
  final d = parseAnyTime(v);
  if (d == null) return '';
  return '${d.year}-${_pad(d.month)}-${_pad(d.day)}';
}

String fmtTime(dynamic v) {
  final d = parseAnyTime(v);
  if (d == null) return '—';
  return '${_pad(d.month)}-${_pad(d.day)} ${_pad(d.hour)}:${_pad(d.minute)}';
}

String fmtFullTime(dynamic v) {
  final d = parseAnyTime(v);
  if (d == null) return '—';
  return '${d.year}-${_pad(d.month)}-${_pad(d.day)} ${_pad(d.hour)}:${_pad(d.minute)}';
}

String fmtCheckTime(dynamic v) {
  final d = parseAnyTime(v);
  if (d == null) return '从未';
  final now = DateTime.now();
  final diff = now.difference(d);
  final hm = '${_pad(d.hour)}:${_pad(d.minute)}';
  if (!diff.isNegative && diff.inHours < 24) return hm;
  return '${_pad(d.month)}-${_pad(d.day)} $hm';
}

String fmtDuration(dynamic sec) {
  final n = int.tryParse(sec?.toString() ?? '') ?? 0;
  if (n <= 0) return '';
  final m = n ~/ 60;
  final s = n % 60;
  return '$m:${_pad(s)}';
}

/// 比较语义化版本号：返回 a 是否比 b 新。
bool isNewerVersion(String a, String b) {
  List<int> parse(String v) {
    final clean = v.replaceAll(RegExp(r'^[vV]'), '').split(RegExp(r'[-+]')).first;
    return clean.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  }

  final pa = parse(a);
  final pb = parse(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

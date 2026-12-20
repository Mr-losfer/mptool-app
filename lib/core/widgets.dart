import 'dart:convert';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import 'l10n/strings.dart';
import 'theme/app_theme.dart';

/// 统一弹出底部面板。
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: SafeArea(top: false, child: builder(ctx)),
    ),
  );
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color = AppColors.white,
    this.borderColor = AppColors.border,
    this.radius = AppRadius.lg,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color color;
  final Color borderColor;
  final double radius;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final bg = DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
      ),
      child: Padding(padding: padding, child: child),
    );
    final wrapped = onTap != null || onLongPress != null
        ? Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: onTap,
              onLongPress: onLongPress,
              child: bg,
            ),
          )
        : bg;
    // 用 Ink 效果时需让 Material 绘制在装饰之下：这里将 bg 包在 Material 内即可正常显示。
    return margin == null ? wrapped : Padding(padding: margin!, child: wrapped);
  }
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.kind = AppButtonKind.primary,
    this.expanded = false,
    this.height = 48,
    this.small = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final AppButtonKind kind;
  final bool expanded;
  final double height;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final Color? border;
    switch (kind) {
      case AppButtonKind.primary:
        bg = AppColors.blue;
        fg = Colors.white;
        border = null;
      case AppButtonKind.soft:
        bg = AppColors.blueSoft;
        fg = AppColors.blue;
        border = null;
      case AppButtonKind.outline:
        bg = AppColors.white;
        fg = AppColors.ink;
        border = AppColors.borderStrong;
      case AppButtonKind.ink:
        bg = AppColors.ink;
        fg = Colors.white;
        border = null;
      case AppButtonKind.ghost:
        bg = Colors.transparent;
        fg = AppColors.muted;
        border = null;
    }
    final disabled = onPressed == null || loading;
    final effectiveBg = disabled && kind != AppButtonKind.ghost ? bg.withValues(alpha: 0.45) : bg;
    final child = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: small ? 14 : 16,
            height: small ? 14 : 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: small ? 15 : 18, color: fg),
        if (loading || icon != null) SizedBox(width: small ? 5 : 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.button.copyWith(fontSize: small ? 12.5 : 14.5, color: fg),
          ),
        ),
      ],
    );
    final content = Container(
      height: small ? 34 : height,
      padding: EdgeInsets.symmetric(horizontal: small ? 10 : 18),
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(small ? 10 : AppRadius.md),
        border: border == null ? null : Border.all(color: border),
      ),
      child: child,
    );
    return Semantics(
      button: true,
      enabled: !disabled,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(small ? 10 : AppRadius.md),
          onTap: disabled ? null : onPressed,
          child: expanded ? SizedBox(width: double.infinity, child: content) : content,
        ),
      ),
    );
  }
}

enum AppButtonKind { primary, soft, outline, ink, ghost }

class TagChip extends StatelessWidget {
  const TagChip(this.text, {super.key, this.kind = TagKind.neutral, this.icon, this.onTap});

  final String text;
  final TagKind kind;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    Color? border;
    switch (kind) {
      case TagKind.blue:
        bg = AppColors.blueSoft;
        fg = AppColors.blue;
        border = null;
      case TagKind.neutral:
        bg = AppColors.surface;
        fg = AppColors.muted;
        border = null;
      case TagKind.ink:
        bg = AppColors.ink;
        fg = Colors.white;
        border = null;
      case TagKind.outlined:
        bg = AppColors.white;
        fg = AppColors.inkSoft;
        border = AppColors.border;
    }
    final w = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: border == null ? null : Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 3)],
          Text(text, style: AppText.tiny.copyWith(color: fg, fontWeight: FontWeight.w600)),
        ],
      ),
    );
    if (onTap == null) return w;
    return GestureDetector(onTap: onTap, child: w);
  }
}

enum TagKind { blue, neutral, ink, outlined }

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.h2),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: AppText.small),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 28 : 48, horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.blueSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, size: 28, color: AppColors.blue),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: AppText.bodyStrong),
            if (description != null) ...[
              const SizedBox(height: 6),
              Text(description!, textAlign: TextAlign.center, style: AppText.small),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry, this.compact = false});

  final String message;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 24 : 44, horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 34, color: AppColors.faint),
            const SizedBox(height: 10),
            Text(context.t(message), textAlign: TextAlign.center, style: AppText.bodyStrong),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              AppButton(label: context.t('重试'), onPressed: onRetry, kind: AppButtonKind.outline, small: true, icon: Icons.refresh_rounded),
            ],
          ],
        ),
      ),
    );
  }
}

class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, required this.name, this.imageUrl, this.size = 42, this.radius});

  final String name;
  final String? imageUrl;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final r = radius ?? size * 0.3;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.blueSoft,
        borderRadius: BorderRadius.circular(r),
      ),
      child: Text(
        (name.trim().isEmpty ? '?' : name.trim())[0].toUpperCase(),
        style: AppText.h3.copyWith(color: AppColors.blue, fontSize: size * 0.4),
      ),
    );
    if (imageUrl == null || imageUrl!.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: Image.network(
        imageUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) => progress == null ? child : fallback,
      ),
    );
  }
}

class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.maxLines = 1,
    this.suffix,
    this.prefixIcon,
    this.onSubmitted,
    this.autofillHints,
    this.mono = false,
    this.enabled = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int maxLines;
  final Widget? suffix;
  final IconData? prefixIcon;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final bool mono;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      maxLines: obscure ? 1 : maxLines,
      enabled: enabled,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      autofillHints: autofillHints,
      style: (mono ? AppText.mono : AppText.body).copyWith(color: AppColors.ink),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: prefixIcon == null
            ? null
            : Padding(padding: const EdgeInsetsDirectional.only(start: 14, end: 8), child: Icon(prefixIcon, size: 19, color: AppColors.faint)),
        prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        suffixIcon: suffix == null ? null : Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: suffix),
      ),
    );
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 7),
          child: Text(label!, style: AppText.small.copyWith(color: AppColors.inkSoft, fontWeight: FontWeight.w600)),
        ),
        field,
      ],
    );
  }
}

class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.tabs,
    required this.index,
    required this.onChanged,
    this.dense = false,
  });

  final List<String> tabs;
  final int index;
  final ValueChanged<int> onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final active = i == index;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                padding: EdgeInsets.symmetric(vertical: dense ? 8 : 10),
                decoration: BoxDecoration(
                  color: active ? AppColors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: active ? Border.all(color: AppColors.border) : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  tabs[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(
                    fontSize: dense ? 13 : 13.5,
                    color: active ? AppColors.ink : AppColors.muted,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class SheetHeader extends StatelessWidget {
  const SheetHeader(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.h2),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: AppText.small),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    this.emphasize = false,
    this.compact = false,
  });

  final String value;
  final String label;
  final bool emphasize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14, vertical: compact ? 10 : 12),
      decoration: BoxDecoration(
        color: emphasize ? AppColors.blueSoft : AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: emphasize ? AppColors.blueLine : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.h1.copyWith(
              fontSize: compact ? 17 : 20,
              color: emphasize ? AppColors.blue : AppColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.tiny),
        ],
      ),
    );
  }
}

class LoadingList extends StatelessWidget {
  const LoadingList({super.key, this.count = 4, this.height = 78});

  final int count;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        count,
        (i) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.border),
            ),
            child: const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blueLine),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.t(label), style: AppText.small),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: AppText.body.copyWith(color: valueColor ?? AppColors.ink, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// 解析 dataURL 或纯 base64 的图片（二维码等）。
class Base64Image extends StatelessWidget {
  const Base64Image({super.key, required this.data, this.fit = BoxFit.contain});

  final String data;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    try {
      final idx = data.indexOf('base64,');
      final raw = idx >= 0 ? data.substring(idx + 7) : data;
      final bytes = base64Decode(raw.replaceAll(RegExp(r'\s'), ''));
      return Image.memory(bytes, fit: fit, gaplessPlayback: true);
    } catch (_) {
      return const Icon(Icons.broken_image_outlined, size: 40, color: AppColors.faint);
    }
  }
}

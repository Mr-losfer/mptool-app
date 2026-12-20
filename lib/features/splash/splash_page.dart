import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/strings.dart';
import '../../core/settings.dart';
import '../../core/theme/app_theme.dart';

/// 启动页：展示品牌标识，随后按引导完成状态与登录态决定去向。
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _fade = CurvedAnimation(parent: _controller, curve: const Interval(0.1, 1, curve: Curves.easeOut));
    _scale = Tween<double>(begin: 0.88, end: 1).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    _controller.forward();
    _timer = Timer(const Duration(milliseconds: 1850), _goNext);
  }

  void _goNext() {
    if (!mounted) return;
    final s = ref.read(settingsProvider);
    if (!s.onboarded) {
      context.go('/onboarding');
    } else if (s.token.isEmpty) {
      context.go('/login');
    } else {
      context.go('/stats');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(
        children: [
          // 顶部极淡的蓝色光晕，增加层次但不喧宾夺主。
          Positioned(
            top: -140,
            right: -120,
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  AppColors.blue.withValues(alpha: 0.10),
                  AppColors.blue.withValues(alpha: 0),
                ]),
              ),
            ),
          ),
          Positioned(
            bottom: -160,
            left: -140,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  AppColors.blue.withValues(alpha: 0.07),
                  AppColors.blue.withValues(alpha: 0),
                ]),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 3),
                FadeTransition(
                  opacity: _fade,
                  child: ScaleTransition(
                    scale: _scale,
                    child: Column(
                      children: [
                        Container(
                          width: 108,
                          height: 108,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: AppColors.blueLine, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.blue.withValues(alpha: 0.12),
                                blurRadius: 32,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.asset('assets/img/logo.png', fit: BoxFit.cover),
                        ),
                        const SizedBox(height: 26),
                        Text(t('LS素材助手'), style: AppText.display.copyWith(fontSize: 28, letterSpacing: 0.5)),
                        const SizedBox(height: 10),
                        Text(
                          t('素材管理与视频直链工作台'),
                          style: AppText.body.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(flex: 4),
                FadeTransition(
                  opacity: _fade,
                  child: Column(
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blue),
                      ),
                      const SizedBox(height: 14),
                      Text('LOSFER STUDIO', style: AppText.tiny.copyWith(letterSpacing: 2.4, color: AppColors.faint)),
                    ],
                  ),
                ),
                const SizedBox(height: 44),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

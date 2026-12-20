import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';

/// 主框架：底部五栏导航（统计 / 公众号 / 网盘 / 分享 / 我的）。
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _items = <_TabItem>[
    _TabItem('统计', Icons.insights_rounded, Icons.insights_outlined),
    _TabItem('公众号', Icons.article_rounded, Icons.article_outlined),
    _TabItem('网盘', Icons.cloud_rounded, Icons.cloud_outlined),
    _TabItem('分享', Icons.ios_share_rounded, Icons.share_outlined),
    _TabItem('我的', Icons.person_rounded, Icons.person_outline_rounded),
  ];

  void _go(int index) {
    navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (navigationShell.currentIndex != 0) {
          _go(0);
        } else {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: navigationShell,
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: AppColors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 62,
              child: Row(
                children: List.generate(_items.length, (i) {
                  final item = _items[i];
                  final active = i == navigationShell.currentIndex;
                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: active,
                      label: t(item.label),
                      child: InkResponse(
                        onTap: () => _go(i),
                        radius: 36,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOut,
                              width: 44,
                              height: 28,
                              decoration: BoxDecoration(
                                color: active ? AppColors.blueSoft : Colors.transparent,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Icon(
                                active ? item.activeIcon : item.icon,
                                size: 21,
                                color: active ? AppColors.blue : AppColors.faint,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t(item.label),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.tiny.copyWith(
                                fontSize: 10.5,
                                color: active ? AppColors.blue : AppColors.faint,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem {
  const _TabItem(this.label, this.activeIcon, this.icon);
  final String label;
  final IconData activeIcon;
  final IconData icon;
}

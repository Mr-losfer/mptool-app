import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/l10n/strings.dart';
import 'core/settings.dart';
import 'core/theme/app_theme.dart';
import 'core/update/update_service.dart';
import 'features/accounts/accounts_page.dart';
import 'features/accounts/resources_page.dart';
import 'features/admin/admin_webview_page.dart';
import 'features/auth/login_page.dart';
import 'features/clouds/cloud_files_page.dart';
import 'features/clouds/clouds_page.dart';
import 'features/mine/mine_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/shares/shares_page.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_page.dart';
import 'features/stats/stats_page.dart';
import 'features/tasks/tasks_page.dart';
import 'features/update/update_sheet.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(settingsProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final s = ref.read(settingsProvider);
      final loc = state.matchedLocation;

      if (loc == '/') return null; // 启动页自行决定去向

      if (!s.onboarded) {
        return loc == '/onboarding' ? null : '/onboarding';
      }
      if (loc == '/onboarding') {
        return s.token.isEmpty ? '/login' : '/stats';
      }
      if (s.token.isEmpty && loc != '/login') return '/login';
      if (s.token.isNotEmpty && loc == '/login') return '/stats';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (c, s) => const SplashPage()),
      GoRoute(path: '/onboarding', builder: (c, s) => const OnboardingPage()),
      GoRoute(path: '/login', builder: (c, s) => const LoginPage()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/stats', builder: (c, s) => const StatsPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/accounts', builder: (c, s) => const AccountsPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/clouds', builder: (c, s) => const CloudsPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/shares', builder: (c, s) => const SharesPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/mine', builder: (c, s) => const MinePage()),
          ]),
        ],
      ),
      GoRoute(
        path: '/account/:id',
        builder: (c, s) => ResourcesPage(accountId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0),
      ),
      GoRoute(
        path: '/cloudfiles/:id',
        builder: (c, s) => CloudFilesPage(accountId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0),
      ),
      GoRoute(path: '/tasks', builder: (c, s) => const TasksPage()),
      GoRoute(path: '/admin', builder: (c, s) => const AdminWebviewPage()),
    ],
  );
  return router;
});

class MptoolApp extends ConsumerStatefulWidget {
  const MptoolApp({super.key});

  @override
  ConsumerState<MptoolApp> createState() => _MptoolAppState();
}

class _MptoolAppState extends ConsumerState<MptoolApp> {
  @override
  void initState() {
    super.initState();
    // 启动后静默检查一次更新，有新版本时弹出更新面板。
    WidgetsBinding.instance.addPostFrameCallback((_) => _silentUpdateCheck());
  }

  Future<void> _silentUpdateCheck() async {
    if (!mounted) return;
    final has = await ref.read(updateProvider.notifier).check();
    if (!mounted || !has) return;
    final s = ref.read(updateProvider);
    if (s.hasUpdate) {
      // 等首帧绘制完成后再弹面板，避免构建期间插入路由。
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (mounted) showUpdateSheet(context, auto: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.lang;
    final strings = AppStrings(lang);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: strings.t('LS素材助手'),
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(useAlkatip: lang != AppLang.zh),
      routerConfig: router,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return L10nScope(
          strings: strings,
          child: Directionality(
            textDirection: lang.rtl ? TextDirection.rtl : TextDirection.ltr,
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.25,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

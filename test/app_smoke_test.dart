import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mptool_app/core/l10n/strings.dart';
import 'package:mptool_app/core/settings.dart';
import 'package:mptool_app/core/theme/app_theme.dart';
import 'package:mptool_app/features/auth/login_page.dart';
import 'package:mptool_app/features/onboarding/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child, AppLang lang) {
  return Consumer(
    builder: (context, ref, _) {
      final current = ref.watch(settingsProvider).lang;
      final strings = AppStrings(current);
      return MaterialApp(
        theme: buildAppTheme(useAlkatip: current != AppLang.zh),
        home: L10nScope(
          strings: strings,
          child: Directionality(
            textDirection: current.rtl ? TextDirection.rtl : TextDirection.ltr,
            child: child,
          ),
        ),
      );
    },
  );
}

void main() {
  testWidgets('引导页：选择语言与切换哈萨克语（西里尔文）', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lang': 'zh'});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs)], child: _wrap(const OnboardingPage(), AppLang.zh)),
    );
    await tester.pumpAndSettle();
    expect(find.text('选择语言'), findsOneWidget);
    expect(find.text('ئۇيغۇرچە'), findsOneWidget);
    expect(find.text('Қазақша'), findsOneWidget);
    await tester.tap(find.text('Қазақша'));
    await tester.pumpAndSettle();
    expect(find.text('Тілді таңдаңыз'), findsOneWidget);
    expect(find.text('Келесі'), findsOneWidget);
  });

  testWidgets('引导页：下一步到服务器配置并测试连接区域渲染', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lang': 'zh'});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs)], child: _wrap(const OnboardingPage(), AppLang.zh)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('配置服务器'), findsOneWidget);
    expect(find.text('测试连接'), findsOneWidget);
  });

  testWidgets('登录页：三种登录方式与服务器入口', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lang': 'zh', 'app_onboarded': true});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs)], child: _wrap(const LoginPage(), AppLang.zh)),
    );
    await tester.pumpAndSettle();
    expect(find.text('密码登录'), findsOneWidget);
    expect(find.text('注册'), findsOneWidget);
    expect(find.text('Losfer 扫码'), findsOneWidget);
    expect(find.textContaining('mp.losfer.top'), findsOneWidget);
  });

  testWidgets('登录页：维吾尔语 RTL 渲染', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lang': 'ug', 'app_onboarded': true});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs)], child: _wrap(const LoginPage(), AppLang.ug)),
    );
    await tester.pumpAndSettle();
    final dir = Directionality.of(tester.element(find.byType(LoginPage)));
    expect(dir, TextDirection.rtl);
  });
}

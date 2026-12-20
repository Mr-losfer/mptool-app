import 'package:flutter_test/flutter_test.dart';
import 'package:mptool_app/core/l10n/strings.dart';
import 'package:mptool_app/core/utils.dart';

void main() {
  test('版本号比较与格式化工具', () {
    expect(isNewerVersion('1.0.1', '1.0.0'), isTrue);
    expect(isNewerVersion('1.0.0', '1.0.0'), isFalse);
    expect(fmtSize(1048576), '1.0 MB');
  });

  test('多语言词典回退', () {
    expect(AppStrings(AppLang.zh).t('我的公众号'), '我的公众号');
    expect(AppStrings(AppLang.ug).t('我的公众号'), isNot('我的公众号'));
    expect(AppStrings(AppLang.kk).t('选择语言'), 'Тілді таңдаңыз');
    expect(AppStrings(AppLang.kk).t('共 {n} 条', args: {'n': '3'}), 'Барлығы 3');
  });
}

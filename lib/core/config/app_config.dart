/// 应用级常量配置。
class AppConfig {
  AppConfig._();

  /// 应用展示名称。
  static const String appName = 'LS素材助手';

  /// 默认后端服务地址（可在引导页与登录页修改）。
  static const String defaultServer = 'https://mp.losfer.top';

  /// 软件更新所对接的 GitHub 仓库（全部 Release 发布于此）。
  static const String githubRepo = 'Mr-losfer/mptool-app';

  /// GitHub Release 下载加速代理前缀，失败时自动回退直连。
  static const String proxyPrefix = 'https://v4.gh-proxy.com/';

  /// Release API 的备用代理（v4 代理不支持 API 域名，使用 gh-proxy.com 兜底）。
  static const String apiProxyPrefix = 'https://gh-proxy.com/';

  /// 官方站点（用于帮助/关于展示）。
  static const String officialSite = 'https://t.losfer.cn';

  /// 引导页最低版本（用于展示）。
  static const String appVersion = '1.0.0';
}

# LS素材助手（mptool-app）

> LOSFER 素材管理助手的 Flutter 移动端（Android / iOS），对接 mptool 多用户素材管理与直链解析平台。

- 应用名称：**LS素材助手**
- 包名 / Bundle ID：`cn.losfer.mptool`
- 默认服务器：`https://mp.losfer.top`（可在引导页与登录页修改，支持所有自部署 mptool 站点）
- 软件更新仓库：本仓库的 [Releases](../../releases)（全部安装包均发布于此）

## 功能

| 模块 | 说明 |
|---|---|
| 启动页 & 引导页 | 首次启动三步引导：① 选择语言（中文 / 维吾尔语 / 哈萨克语西里尔文）② 配置服务器并测试连接 ③ 通知 / 安装权限与协议确认 |
| 登录注册 | 密码登录、注册、Losfer 扫码登录（含首次扫码注册 / 绑定已有账号） |
| 统计 | 概览指标、资源请求趋势图、公众号视频与网盘文件排名、账号健康度、配额用量、访问者 IP、最近访问、访问日志 |
| 公众号管理 | 公众号卡片墙、扫码授权 / 手动 token+cookie / API 添加、刷新、删除、高级设置（播放线路、失效实时通知）、批量复制（VIP，6 种格式）、素材库（视频 / 音频 / 图片，搜索、分页、链接复制、分享、预览播放） |
| 网盘管理 | 天翼云盘、移动云盘、123云盘等插件化接入，扫码 / 账密 / 短信登录，空间与账号信息、重新登录、编辑、删除；文件浏览、搜索、排序、重命名、删除、直链复制、公开分享、预览播放、m3u8 入口、批量复制与批量导出 |
| 分享管理 | 分享列表、浏览 / 下载统计、复制链接、取消 / 恢复 / 彻底删除 |
| 我的 | 个人资料、Losfer 绑定、本期配额、套餐对比与在线购买（易支付）、播放器 Key / 管理 API Key 管理、任务中心、账号安全（修改密码、绑定邮箱、修改邮箱）、切换语言、检查更新、退出登录 |
| 管理后台 | 管理员 / 超级账号在「我的」显示入口，使用内置浏览器打开站点后台并自动注入登录态 |
| 国际化 | 简体中文、ئۇيغۇرچە（RTL，ALKATIP Basma 字体）、Қазақша（西里尔文，ALKATIP Basma 字体） |
| 软件更新 | 读取本仓库最新 Release，优先通过 `https://v4.gh-proxy.com` 加速下载，失败自动回退直连；Android 支持应用内下载安装 |

## 界面规范

- 仅使用黑、白、蓝三色系（含中性灰阶），圆角卡片 + 细描边 + 轻量动效。
- 支持维吾尔语 RTL 自动镜像布局。

## 目录结构

```
lib/
├── main.dart / app.dart                  # 入口、主题与路由（GoRouter）
├── core/
│   ├── config/            # 应用常量（默认服务器、更新仓库、加速前缀）
│   ├── l10n/              # 三语词典（中文词条为键）与维吾尔语 / 哈萨克语（西里尔文）译文
│   ├── network/           # Dio 客户端、拦截器、类型化异常
│   ├── theme/             # 黑白蓝主题与排版
│   ├── update/            # GitHub Release 检查与加速下载
│   ├── models.dart        # 数据模型
│   ├── providers.dart     # Riverpod 状态（登录态、公众号、网盘、分享）
│   ├── settings.dart      # 语言 / 服务器 / 令牌持久化
│   ├── native.dart        # 原生桥接（通知权限、安装权限、安装 APK）
│   └── widgets.dart       # 通用组件
└── features/
    ├── splash/ onboarding/ auth/ shell/
    ├── stats/ accounts/ clouds/ shares/ mine/ tasks/ admin/ update/
```

## 本地构建

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release          # 需要 android/key.properties 指向签名证书
```

签名证书不入库，本地构建时在 `android/key.properties` 中配置：

```properties
storePassword=******
keyPassword=******
keyAlias=losfer
storeFile=/absolute/or/relative/path/losfer.jks
```

## 发布流程

推送 `v*` 标签后，GitHub Actions（`.github/workflows/release.yml`）会自动：

1. Ubuntu 运行器构建已签名的 Android APK；
2. macOS 运行器执行 `flutter build ios --release --no-codesign` 并打包未签名 IPA；
3. 创建 GitHub Release，上传 `LS-v<版本>.apk` 与 `LS-v<版本>-unsigned.ipa`。

```bash
git tag v1.0.0
git push origin v1.0.0
```

需要在仓库 Secrets 中配置：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`。

## 字体

维吾尔语与哈萨克语（西里尔文）使用 ALKATIP Basma 字体（`assets/fonts/ALKATIPBasma.ttf`）。

---

开发者：Mr-losfer · LOSFER工作室 · 官方：t.losfer.cn

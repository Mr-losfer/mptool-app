import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';
import '../models.dart';
import '../network/api_client.dart';
import '../utils.dart';

class UpdateState {
  const UpdateState({
    this.checking = false,
    this.info,
    this.error,
    this.dismissedTag,
    this.downloading = false,
    this.progress = 0,
    this.total = 0,
    this.installing = false,
    this.downloadedPath,
    this.downloadError,
  });

  final bool checking;
  final UpdateInfo? info;
  final String? error;

  /// 用户选择「稍后再说」的版本，避免同一版本反复弹窗。
  final String? dismissedTag;
  final bool downloading;
  final int progress;
  final int total;
  final bool installing;
  final String? downloadedPath;
  final String? downloadError;

  bool get hasUpdate => info != null && dismissedTag != info!.tag;

  UpdateState copyWith({
    bool? checking,
    UpdateInfo? info,
    bool clearInfo = false,
    String? error,
    bool clearError = false,
    String? dismissedTag,
    bool? downloading,
    int? progress,
    int? total,
    bool? installing,
    String? downloadedPath,
    String? downloadError,
    bool clearDownloadError = false,
  }) =>
      UpdateState(
        checking: checking ?? this.checking,
        info: clearInfo ? null : (info ?? this.info),
        error: clearError ? null : (error ?? this.error),
        dismissedTag: dismissedTag ?? this.dismissedTag,
        downloading: downloading ?? this.downloading,
        progress: progress ?? this.progress,
        total: total ?? this.total,
        installing: installing ?? this.installing,
        downloadedPath: downloadedPath ?? this.downloadedPath,
        downloadError: clearDownloadError ? null : (downloadError ?? this.downloadError),
      );
}

class UpdateService {
  UpdateService();

  static const _api = 'https://api.github.com/repos/${AppConfig.githubRepo}/releases/latest';

  Future<String> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return AppConfig.appVersion;
    }
  }

  /// 查询最新 Release。先直连 GitHub API，失败后经 gh-proxy 兜底。
  Future<UpdateInfo?> fetchLatest() async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 7),
        receiveTimeout: const Duration(seconds: 15),
        validateStatus: (_) => true,
        headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'LS-Material-Assistant'},
      ),
    );
    final candidates = <String>[
      _api,
      '${AppConfig.apiProxyPrefix}$_api',
    ];
    dynamic lastErr;
    for (final url in candidates) {
      try {
        final res = await dio.get<String>(url);
        if ((res.statusCode ?? 0) == 200 && res.data != null) {
          final j = jsonDecode(res.data!) as Map<String, dynamic>;
          return parseRelease(j);
        }
        lastErr = 'HTTP ${res.statusCode}';
      } catch (e) {
        lastErr = e;
      }
    }
    throw ApiException('检查失败：$lastErr');
  }

  static UpdateInfo parseRelease(Map<String, dynamic> j) {
    final tag = asStr(j['tag_name']);
    final name = asStr(j['name']);
    final version = tag.replaceAll(RegExp(r'^[vV]'), '').trim().isNotEmpty
        ? tag.replaceAll(RegExp(r'^[vV]'), '').trim()
        : name.replaceAll(RegExp(r'^[vV]'), '').trim();
    final assets = <UpdateAsset>[];
    if (j['assets'] is List) {
      for (final a in (j['assets'] as List)) {
        final m = asMap(a);
        final n = asStr(m['name']);
        final u = asStr(m['browser_download_url']);
        if (n.isEmpty || u.isEmpty || n.endsWith('.apk.sha256') || n.endsWith('.txt')) continue;
        assets.add(UpdateAsset(name: n, url: u, size: asInt(m['size'])));
      }
    }
    return UpdateInfo(
      tag: tag.isEmpty ? 'v$version' : tag,
      version: version,
      notes: asStr(j['body']),
      publishedAt: asStr(j['published_at']),
      assets: assets,
    );
  }

  /// 下载地址候选：先走 v4.gh-proxy.com 加速，失败自动回退 GitHub 直连。
  static List<String> downloadCandidates(String originalUrl) {
    final list = <String>[];
    if (originalUrl.startsWith('http')) {
      list.add('${AppConfig.proxyPrefix}$originalUrl');
      list.add(originalUrl);
    } else {
      list.add(originalUrl);
    }
    return list;
  }

  Future<File> downloadAsset({
    required UpdateAsset asset,
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final dir = await getApplicationSupportDirectory();
    final updateDir = Directory('${dir.path}/updates');
    if (!await updateDir.exists()) await updateDir.create(recursive: true);
    final safeName = asset.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final savePath = '${updateDir.path}/$safeName';
    Object? lastErr;
    for (final url in downloadCandidates(asset.url)) {
      try {
        final file = await ApiClient.downloadToFile(
          url: url,
          savePath: savePath,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
        if (await file.length() > 1024) return file;
        lastErr = '文件大小异常';
      } catch (e) {
        lastErr = e;
      }
    }
    throw ApiException('下载失败：$lastErr');
  }
}

final updateServiceProvider = Provider<UpdateService>((ref) => UpdateService());

class UpdateController extends Notifier<UpdateState> {
  @override
  UpdateState build() => const UpdateState();

  /// 检查更新；[silent] 为 true 时无更新不打扰用户。
  Future<bool> check() async {
    state = state.copyWith(checking: true, clearError: true, clearDownloadError: true);
    final service = ref.read(updateServiceProvider);
    try {
      final latest = await service.fetchLatest();
      final current = await service.currentVersion();
      if (latest != null && latest.version.isNotEmpty && isNewerVersion(latest.version, current)) {
        state = state.copyWith(checking: false, info: latest, clearError: true);
        return true;
      }
      state = state.copyWith(checking: false, clearInfo: true);
      return false;
    } catch (e) {
      state = state.copyWith(checking: false, error: e.toString().replaceFirst('ApiException: ', ''));
      return false;
    }
  }

  void dismiss() {
    final tag = state.info?.tag;
    if (tag != null) state = state.copyWith(dismissedTag: tag);
  }

  Future<File?> download({void Function(int received, int total)? onProgress}) async {
    final info = state.info;
    if (info == null) return null;
    final asset = Platform.isIOS ? (info.ipa ?? info.apk) : (info.apk ?? info.ipa);
    if (asset == null) {
      state = state.copyWith(downloadError: '下载地址无效');
      return null;
    }
    state = state.copyWith(downloading: true, progress: 0, total: asset.size, clearDownloadError: true);
    try {
      final file = await ref.read(updateServiceProvider).downloadAsset(
            asset: asset,
            onProgress: (r, t) {
              state = state.copyWith(progress: r, total: t > 0 ? t : asset.size);
              onProgress?.call(r, t);
            },
          );
      state = state.copyWith(downloading: false, downloadedPath: file.path, progress: 1, total: 1);
      return file;
    } catch (e) {
      state = state.copyWith(
        downloading: false,
        downloadError: e.toString().replaceFirst('ApiException: ', ''),
      );
      return null;
    }
  }

  void setInstalling(bool v) => state = state.copyWith(installing: v);
}

final updateProvider = NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

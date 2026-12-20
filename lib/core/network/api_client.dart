import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 统一的类型化接口异常。
class ApiException implements Exception {
  ApiException(this.message, {this.status, this.data});

  final String message;
  final int? status;
  final dynamic data;

  bool get unauthorized => status == 401;

  @override
  String toString() => message;
}

/// 后端 HTTP 客户端：Dio 单例 + JWT 拦截器 + 类型化异常。
class ApiClient {
  ApiClient({required this.serverUrl, required this.token, this.onUnauthorized}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: serverUrl,
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        headers: {'Accept': 'application/json'},
        responseType: ResponseType.json,
        validateStatus: (_) => true,
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final t = token;
          if (t.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $t';
            options.headers['X-Token'] = t;
          }
          handler.next(options);
        },
      ),
    );
  }

  final String serverUrl;
  final String token;
  final VoidCallback? onUnauthorized;
  late final Dio _dio;

  Dio get raw => _dio;

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) => _send('GET', path, query: query);

  Future<Map<String, dynamic>> post(String path, [dynamic body, Map<String, dynamic>? query]) =>
      _send('POST', path, body: body ?? <String, dynamic>{}, query: query);

  Future<Map<String, dynamic>> put(String path, [dynamic body]) => _send('PUT', path, body: body ?? <String, dynamic>{});

  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> _send(String method, String path, {dynamic body, Map<String, dynamic>? query}) async {
    Response res;
    try {
      res = await _dio.request(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method, contentType: body != null ? Headers.jsonContentType : null),
      );
    } on DioException catch (e) {
      throw ApiException(_friendlyDioError(e));
    } catch (_) {
      throw ApiException('网络连接失败，请检查服务是否在运行');
    }
    return _handle(res);
  }

  Map<String, dynamic> _handle(Response res) {
    final status = res.statusCode ?? 0;
    dynamic data = res.data;
    if (data is String && data.isNotEmpty) {
      try {
        data = jsonDecode(data);
      } catch (_) {/* 保留原始文本 */}
    }
    if (status == 401) {
      onUnauthorized?.call();
      final detail = data is Map ? data['detail'] : null;
      throw ApiException(detail is String && detail.isNotEmpty ? detail : '登录已失效', status: 401, data: data);
    }
    if (status >= 200 && status < 300) {
      if (data is Map) return Map<String, dynamic>.from(data);
      return {'data': data};
    }
    String msg = '请求失败 ($status)';
    if (data is Map && data['detail'] != null) {
      final d = data['detail'];
      msg = d is String ? d : jsonEncode(d);
    } else if (data is Map && data['message'] != null) {
      msg = data['message'].toString();
    }
    throw ApiException(msg, status: status, data: data);
  }

  String _friendlyDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '网络连接失败，请检查服务是否在运行';
      case DioExceptionType.connectionError:
        return '网络连接失败，请检查服务是否在运行';
      case DioExceptionType.badCertificate:
        return '证书校验失败';
      case DioExceptionType.cancel:
        return '请求已取消';
      default:
        return '网络连接失败，请检查服务是否在运行';
    }
  }

  /// 下载任务结果文件（返回文本内容）。
  Future<String> getText(String path) async {
    try {
      final res = await _dio.get<String>(path, options: Options(responseType: ResponseType.plain, validateStatus: (_) => true));
      if ((res.statusCode ?? 0) >= 400) {
        throw ApiException('请求失败 (${res.statusCode})', status: res.statusCode);
      }
      return res.data ?? '';
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('网络连接失败，请检查服务是否在运行');
    }
  }

  /// 探测服务器连通性并读取 /losfer 取证信息。
  static Future<Map<String, dynamic>> probe(String server) async {
    final client = ApiClient(serverUrl: server, token: '');
    final res = await client.get('/losfer');
    return res;
  }

  /// 通用文件下载（用于更新安装包），支持进度回调与超时。
  static Future<File> downloadToFile({
    required String url,
    required String savePath,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(minutes: 30),
        validateStatus: (_) => true,
        followRedirects: true,
      ),
    );
    final tmp = File('$savePath.part');
    if (await tmp.exists()) await tmp.delete();
    final res = await dio.download(
      url,
      tmp.path,
      onReceiveProgress: onProgress,
      cancelToken: cancelToken,
      options: Options(headers: {'User-Agent': 'LS-Material-Assistant'}),
    );
    if ((res.statusCode ?? 0) >= 400) {
      if (await tmp.exists()) await tmp.delete();
      throw ApiException('下载失败 (${res.statusCode})');
    }
    final out = File(savePath);
    if (await out.exists()) await out.delete();
    await tmp.rename(out.path);
    return out;
  }
}

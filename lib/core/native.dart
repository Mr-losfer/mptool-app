import 'dart:io';

import 'package:flutter/services.dart';

/// 原生能力桥接：通知权限 / 安装未知应用权限 / 安装 APK。
class NativeBridge {
  NativeBridge._();

  static const MethodChannel _ch = MethodChannel('cn.losfer.mptool/native');

  static bool get isAndroid => Platform.isAndroid;

  static Future<bool> areNotificationsEnabled() async {
    if (!isAndroid) return true;
    try {
      return await _ch.invokeMethod<bool>('areNotificationsEnabled') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    if (!isAndroid) return true;
    try {
      return await _ch.invokeMethod<bool>('requestNotificationPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> canInstallPackages() async {
    if (!isAndroid) return true;
    try {
      return await _ch.invokeMethod<bool>('canInstallPackages') ?? true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openInstallPermissionSettings() async {
    if (!isAndroid) return;
    try {
      await _ch.invokeMethod('openInstallPermissionSettings');
    } catch (_) {/* 忽略 */}
  }

  static Future<bool> installApk(String path) async {
    if (!isAndroid) return false;
    try {
      return await _ch.invokeMethod<bool>('installApk', {'path': path}) ?? false;
    } catch (_) {
      return false;
    }
  }
}

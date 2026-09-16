// ============================================================
// 系统导航栏/状态栏查询服务
// 来源：自己定义
//
// 通过 MethodChannel 调用原生 Android API 查询真实的系统栏高度，
// 解决部分厂商 ROM（如 vivo）不通过标准 WindowInsets 报告高度的问题。
// ============================================================

import 'package:flutter/services.dart';

/// 系统导航服务
class SystemNavService {
  // MethodChannel 通道名，必须与原生 MainActivity.kt 中一致
  static const MethodChannel _channel =
      MethodChannel('com.oddcam.odd_cam/system_nav');

  /// 获取系统导航栏高度（像素）。
  /// 如果设备使用手势导航，返回 0。
  static Future<double> getNavigationBarHeight() async {
    try {
      final int height = await _channel.invokeMethod('getNavigationBarHeight');
      return height.toDouble();
    } catch (e) {
      return 0;
    }
  }

  /// 获取系统状态栏高度（像素）。
  static Future<double> getStatusBarHeight() async {
    try {
      final int height = await _channel.invokeMethod('getStatusBarHeight');
      return height.toDouble();
    } catch (e) {
      return 0;
    }
  }

  /// 检测设备是否使用手势导航（而非三键导航栏）。
  static Future<bool> isGestureNavigation() async {
    try {
      final bool isGesture =
          await _channel.invokeMethod('isGestureNavigation');
      return isGesture;
    } catch (e) {
      return false;
    }
  }
}

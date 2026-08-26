import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

class OverlayService {
  static Future<bool> isPermissionGranted() async {
    try {
      return await FlutterOverlayWindow.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  static Future<bool?> requestPermission() async {
    try {
      return await FlutterOverlayWindow.requestPermission();
    } catch (_) {
      return false;
    }
  }

  static Future<void> showLockoutOverlay({
    required String reason,
    String? message,
  }) async {
    try {
      final bool granted = await isPermissionGranted();
      if (!granted) {
        return;
      }

      final bool isActive = await FlutterOverlayWindow.isActive();
      if (!isActive) {
        await FlutterOverlayWindow.showOverlay(
          enableDrag: false,
          flag: OverlayFlag.defaultFlag,
          alignment: OverlayAlignment.center,
          visibility: NotificationVisibility.visibilitySecret,
          positionGravity: PositionGravity.auto,
          height: WindowSize.fullCover,
          width: WindowSize.fullCover,
        );
      }

      await FlutterOverlayWindow.shareData({
        'action': 'lockout',
        'reason': reason,
        'message': message ?? 'Sit Straight & Hold the Screen Away!',
      });
    } catch (e) {
      debugPrint("Error showing lockout overlay: $e");
    }
  }

  static Future<void> closeOverlay() async {
    try {
      final bool isActive = await FlutterOverlayWindow.isActive();
      if (isActive) {
        await FlutterOverlayWindow.closeOverlay();
      }
    } catch (e) {
      debugPrint("Error closing overlay: $e");
    }
  }
}

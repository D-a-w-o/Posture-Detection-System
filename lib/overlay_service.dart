import 'app_blocker_service.dart';

class OverlayService {
  static Future<bool> isPermissionGranted() async {
    return await AppBlockerService.checkOverlayPermission();
  }

  static Future<bool?> requestPermission() async {
    await AppBlockerService.requestOverlayPermission();
    return await AppBlockerService.checkOverlayPermission();
  }
}

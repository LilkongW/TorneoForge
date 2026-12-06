import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

enum UpdateStatus {
  upToDate,
  flexibleAvailable,
  immediateRequired,
  notSupportedHere,
  error,
}

class UpdateCheckResult {
  final UpdateStatus status;
  final String message;
  final AppUpdateInfo? info;

  const UpdateCheckResult({
    required this.status,
    required this.message,
    this.info,
  });
}

/// Play Store compliant update checker using Google Play In-App Updates API.
/// Never downloads external APKs; safely handles non-Play-Store dev/debug installs.
class AppUpdateService {
  static Future<PackageInfo> getPackageInfo() => PackageInfo.fromPlatform();

  static Future<UpdateCheckResult> checkForPlayUpdate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const UpdateCheckResult(
        status: UpdateStatus.notSupportedHere,
        message: 'Las actualizaciones automáticas de Play Store solo aplican en Android.',
      );
    }

    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability == UpdateAvailability.updateAvailable) {
        if (info.immediateUpdateAllowed && info.updatePriority >= 4) {
          return UpdateCheckResult(
            status: UpdateStatus.immediateRequired,
            message: 'Hay una actualización importante disponible en Google Play.',
            info: info,
          );
        }
        if (info.flexibleUpdateAllowed) {
          return UpdateCheckResult(
            status: UpdateStatus.flexibleAvailable,
            message: 'Hay una nueva versión de TorneoForge en Google Play.',
            info: info,
          );
        }
        return UpdateCheckResult(
          status: UpdateStatus.immediateRequired,
          message: 'Actualización disponible en Google Play.',
          info: info,
        );
      }

      return UpdateCheckResult(
        status: UpdateStatus.upToDate,
        message: 'Ya tienes la última versión disponible.',
        info: info,
      );
    } catch (e) {
      return const UpdateCheckResult(
        status: UpdateStatus.notSupportedHere,
        message:
            'Instalación fuera de Google Play o sin conexión a Play Store (en producción se actualiza vía Google Play In-App Updates).',
      );
    }
  }

  static Future<bool> runFlexibleUpdate() async {
    try {
      final res = await InAppUpdate.startFlexibleUpdate();
      if (res == AppUpdateResult.success) {
        await InAppUpdate.completeFlexibleUpdate();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> runImmediateUpdate() async {
    try {
      final res = await InAppUpdate.performImmediateUpdate();
      return res == AppUpdateResult.success;
    } catch (_) {
      return false;
    }
  }
}

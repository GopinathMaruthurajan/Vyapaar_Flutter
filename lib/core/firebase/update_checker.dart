import 'dart:io';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/env.dart';
import 'firebase_setup.dart';

class UpdateChecker {
  UpdateChecker._();

  static const keyMandatory = 'is_mandatory_update';
  static const keyVersionCode = 'force_update_current_version_code';

  static bool needsUpdate({required bool mandatory, required String remoteCode, required int buildNumber}) =>
      mandatory && (int.tryParse(remoteCode.trim()) ?? 0) > buildNumber;

  static Uri get storeUri => Platform.isIOS
      ? Uri.parse(Env.appStoreId.isEmpty ? 'https://apps.apple.com/' : 'https://apps.apple.com/app/id${Env.appStoreId}')
      : Uri.parse('https://play.google.com/store/apps/details?id=com.bijlipay.merchant.flu');

  static Future<void> check(BuildContext context) async {
    if (!firebaseReady) return;
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setDefaults(const {keyMandatory: false, keyVersionCode: '1'});
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: Duration.zero, // Android fetches with cache 0 every launch
        ),
      );
      await rc.fetchAndActivate();
      final build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
      if (!needsUpdate(
        mandatory: rc.getBool(keyMandatory),
        remoteCode: rc.getString(keyVersionCode),
        buildNumber: build,
      )) {
        return;
      }
    } catch (e) {
      debugPrint('Update check skipped: $e');
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('New version available'),
          content: const Text('Please, update app to new version to continue.'),
          actions: [
            TextButton(
              onPressed: () => launchUrl(storeUri, mode: LaunchMode.externalApplication),
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }
}

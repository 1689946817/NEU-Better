import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/update/update_service.dart';
import 'package:neu_better_pro/core/plugins/plugin_service.dart';

void main() {
  test('published Android builds keep the installed fork package identity', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(
      gradle,
      contains('applicationId = "com.neubetterpro.neu_better_pro.bookingtest"'),
    );
    expect(gradle, contains('ANDROID_KEYSTORE_PATH'));
  });

  test('updates belong to the maintained fork', () {
    expect(UpdateService.repo, '1689946817/NEU-Better');
  });
  test('plugin URLs use the fork master, including mirrors', () {
    for (final url in PluginService.catalogUrls) {
      expect(url, contains('/1689946817/NEU-Better/master/plugins/index.json'));
      expect(url, isNot(contains('YYiLiC9')));
    }
  });
  test('displayed version matches the packaged version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!;
    expect(UpdateService.currentVersion, version.split('+').first);
    expect(UpdateService.currentVersion, '0.4.5');
  });
}

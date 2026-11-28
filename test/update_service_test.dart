import 'dart:io';

import 'package:dio/dio.dart';

import 'campus_card_protocol_test.dart' show FixtureAdapter, reply;

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/update/update_service.dart';

void main() {
  test('a same-sized error response is not a complete APK', () async {
    final dir = await Directory.systemTemp.createTemp('neu-updater-header-');
    try {
      final file = File('${dir.path}/release.apk');
      await file.writeAsBytes(List<int>.filled(1048577, 0x41));
      expect(UpdateInfo.isCompletePackage(file, 1048577), false);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('failed update check is distinct from already latest', () async {
    final dio = Dio()
      ..httpClientAdapter = FixtureAdapter(
        (_) => reply('offline', status: 503),
      );
    final service = UpdateService(dio: dio);
    expect(await service.check(), isNull);
    expect(service.checkFailed, true);
  });
  test('release asset includes official unauthenticated API fallback', () {
    final info = UpdateInfoParser.fromRelease({
      'tag_name': 'v0.4.6',
      'assets': [
        {
          'name': 'NEU-Better-android-arm64.apk',
          'browser_download_url': 'https://github.com/1689946817/NEU-Better/releases/download/v0.4.6/app.apk',
          'url': 'https://api.github.com/repos/1689946817/NEU-Better/releases/assets/123',
          'size': 1048577,
        },
      ],
    });
    expect(
      info!.androidApiUrl,
      'https://api.github.com/repos/1689946817/NEU-Better/releases/assets/123',
    );
  });
  test(
    'API returning JSON is rejected, next valid package is downloaded',
    () async {
      final attempted = <String>[];
      final dio = Dio()
        ..httpClientAdapter = FixtureAdapter((r) {
          attempted.add(r.uri.toString());
          if (attempted.length == 1) return reply('{"error":"not a package"}');
          expect(r.headers['Accept'], 'application/octet-stream');
          final bytes = List<int>.filled(1048577, 0)
            ..[0] = 0x50
            ..[1] = 0x4b;
          return ResponseBody.fromBytes(
            bytes,
            200,
            headers: {
              'content-length': ['1048577'],
            },
          );
        });
      final dir = await Directory.systemTemp.createTemp('neu-updater-test-');
      try {
        final target = File('${dir.path}/release.apk');
        await UpdateService(downloadDio: dio).download(
          'https://github.com/1689946817/NEU-Better/releases/download/v0.4.6/app.apk',
          target,
          fallbackUrl: 'https://api.github.com/repos/1689946817/NEU-Better/releases/assets/123',
          expectedSize: 1048577,
        );
        expect(attempted.length, 2);
        expect(await target.length(), 1048577);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  group('compareVersions', () {
    test('detects newer, equal and older versions', () {
      expect(compareVersions('0.2.0', '0.1.0'), greaterThan(0));
      expect(compareVersions('0.1.0', '0.2.0'), lessThan(0));
      expect(compareVersions('0.1.0', '0.1.0'), 0);
      expect(compareVersions('v0.1.0', '0.1.0'), 0);
      expect(compareVersions('1.0', '0.9.9'), greaterThan(0));
    });
  });

  group('UpdateInfoParser.fromRelease', () {
    test('parses tag, notes and picks platform assets', () {
      final info = UpdateInfoParser.fromRelease({
        'tag_name': 'v0.2.0',
        'body': '修复若干问题',
        'html_url': 'https://github.com/YYiLiC9/NEU-Better/releases/tag/v0.2.0',
        'assets': [
          {
            'name': 'NEU-Better-0.2.0-windows-x64.zip',
            'browser_download_url': 'https://example.com/win.zip',
          },
          {
            'name': 'NEU-Better-0.2.0-android.apk',
            'browser_download_url': 'https://example.com/app.apk',
          },
        ],
      });
      expect(info, isNotNull);
      expect(info!.version, '0.2.0');
      expect(info.notes, '修复若干问题');
      expect(info.windowsUrl, 'https://example.com/win.zip');
      expect(info.androidUrl, 'https://example.com/app.apk');
    });

    test('returns null without tag', () {
      expect(UpdateInfoParser.fromRelease({'body': 'x'}), isNull);
    });
  });
}

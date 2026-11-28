import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../release_config.dart';

/// 一次可用的更新信息（来自 GitHub Release）。
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.tagName,
    required this.notes,
    required this.pageUrl,
    this.windowsUrl,
    this.androidUrl,
    this.androidApiUrl,
    this.windowsApiUrl,
    this.windowsSize,
    this.androidSize,
  });

  /// 纯版本号，如 `0.2.0`（已去掉前缀 v 与 +build）。
  final String version;

  /// 原始 tag，如 `v0.2.0`。
  final String tagName;
  final String notes;
  final String pageUrl;

  /// Windows 安装包（zip）下载地址；无则 null。
  final String? windowsUrl;

  /// Android 安装包（apk）下载地址；无则 null。
  final String? androidUrl;
  final String? androidApiUrl, windowsApiUrl;

  /// 安装包字节大小（用于校验已下载文件是否完整）；未知为 null。
  final int? windowsSize;
  final int? androidSize;

  bool get hasAnyAsset => windowsUrl != null || androidUrl != null;

  /// 存放已下载安装包的稳定路径（按版本命名，便于命中复用）。
  static File packageFile(String version, {required bool android}) {
    final sep = Platform.pathSeparator;
    final name = 'NEU-Better-$version.${android ? 'apk' : 'zip'}';
    // Android：Directory.systemTemp 实际指向 code_cache，而 FileProvider 的
    // <cache-path> 只覆盖 cache/；下载到 code_cache 会导致安装时报
    // "Failed to find configured root that contains .../code_cache/..."。
    // 因此 Android 统一放到 cache/neu_better_updates（与 file_paths 的
    // <cache-path> 匹配），Windows 仍用系统临时目录。
    final base = Platform.isAndroid
        ? '${Directory.systemTemp.parent.path}${sep}cache$sep'
              'neu_better_updates'
        : '${Directory.systemTemp.path}${sep}neu_better_updates';
    return File('$base$sep$name');
  }

  /// 校验安装包长度和 ZIP/APK 文件头，拒绝被缓存的错误网页。
  static bool isCompletePackage(File file, int? expected) {
    try {
      if (!file.existsSync()) return false;
      final length = file.lengthSync();
      if (expected != null && expected > 0) {
        if (length != expected) return false;
      }
      if (length < 1024 * 1024) return false;
      final raf = file.openSync();
      final head = raf.readSync(2);
      raf.closeSync();
      return head.length == 2 && head[0] == 0x50 && head[1] == 0x4B;
    } catch (_) {
      return false;
    }
  }
}

/// 检查并下载 GitHub Release 更新。
///
/// 仓库公开，走 GitHub REST API（未认证限流约 60 次/小时，足够启动时检查）。
class UpdateService {
  UpdateService({Dio? dio, this.downloadDio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://api.github.com',
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
              responseType: ResponseType.plain,
              headers: {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'NEU-Better-Updater',
              },
            ),
          );

  final Dio _dio;
  final Dio? downloadDio;
  bool checkFailed = false;

  static const String repo = ReleaseConfig.repository;

  /// 当前应用版本（与 pubspec 的 version 保持一致，发布新版本时同步更新）。
  static const String currentVersion = ReleaseConfig.version;

  /// 返回比当前版本更新的 Release；已是最新或网络异常时返回 null。
  Future<UpdateInfo?> check() async {
    checkFailed = false;
    for (final url in _githubCandidates(
      'https://api.github.com/repos/$repo/releases/latest',
    )) {
      try {
        final response = await _dio.get<String>(url);
        if (response.statusCode != 200 || response.data == null) continue;
        final decoded = jsonDecode(response.data!);
        if (decoded is! Map) continue;
        final info = UpdateInfoParser.fromRelease(
          Map<String, dynamic>.from(decoded),
        );
        if (info == null) continue;
        if (compareVersions(info.version, currentVersion) <= 0) return null;
        return info;
      } catch (error) {
        if (url.startsWith('https://api.github.com/') &&
            error is DioException &&
            error.response?.statusCode == 404) {
          return null;
        }
        debugPrint('[update] check failed at $url: $error');
      }
    }
    checkFailed = true;
    return null;
  }

  /// GitHub 直连在部分地区不稳定：追加公共镜像前缀作为兜底（按顺序尝试）。
  static List<String> _githubCandidates(String url) {
    final list = <String>[url];
    if (url.contains('github.com') || url.contains('githubusercontent.com')) {
      list.add('https://ghfast.top/$url');
      list.add('https://gh-proxy.com/$url');
    }
    return list;
  }

  /// 下载 [url] 到 [target]。下载地址为大文件，单独用一个长超时 Dio。
  Future<void> download(
    String url,
    File target, {
    void Function(int received, int total)? onProgress,
    String? fallbackUrl,
    int? expectedSize,
  }) async {
    final dio =
        downloadDio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(minutes: 10),
            headers: {'User-Agent': 'NEU-Better-Updater'},
          ),
        );
    await target.parent.create(recursive: true);
    Object? lastError;
    final candidates = [url, ?fallbackUrl, ..._githubCandidates(url).skip(1)];
    for (final candidate in candidates) {
      try {
        await dio.download(
          candidate,
          target.path,
          onReceiveProgress: onProgress,
          options: Options(headers: {'Accept': 'application/octet-stream'}),
        );
        if (UpdateInfo.isCompletePackage(target, expectedSize)) return;
        lastError = const FormatException('下载结果不是完整安装包，已尝试其他下载入口');
      } catch (error) {
        lastError = error;
        debugPrint('[update] download failed at $candidate: $error');
      }
    }
    if (lastError != null) {
      throw Exception('$lastError');
    }
  }
}

/// 把 GitHub release JSON 解析成 [UpdateInfo]（独立出来便于单测）。
abstract final class UpdateInfoParser {
  static UpdateInfo? fromRelease(Map<String, dynamic> release) {
    final tag = (release['tag_name'] as String?)?.trim();
    if (tag == null || tag.isEmpty) return null;
    final version = normalizeVersion(tag);
    if (version.isEmpty) return null;

    final assets = release['assets'];
    String? windowsUrl;
    String? androidUrl;
    String? windowsApiUrl, androidApiUrl;
    int? windowsSize;
    int? androidSize;
    if (assets is List) {
      for (final raw in assets) {
        if (raw is! Map) continue;
        final name = (raw['name'] as String? ?? '').toLowerCase();
        final url = raw['browser_download_url'] as String?;
        if (url == null || url.isEmpty) continue;
        final apiUrl = raw['url'] is String
            ? Uri.tryParse(raw['url'] as String)
            : null;
        final trustedApiUrl =
            apiUrl != null &&
                apiUrl.scheme == 'https' &&
                apiUrl.host == 'api.github.com' &&
                apiUrl.port == 443 &&
                apiUrl.userInfo.isEmpty &&
                RegExp(
                  r'^/repos/' +
                      UpdateService.repo +
                      r'/releases/assets/[0-9]+$',
                ).hasMatch(apiUrl.path)
            ? apiUrl.toString()
            : null;
        final size = raw['size'];
        final sizeValue = size is int ? size : null;
        if (name.endsWith('.apk')) {
          androidUrl = url;
          androidApiUrl = trustedApiUrl;
          androidSize = sizeValue;
        } else if (name.endsWith('.zip') &&
            (name.contains('windows') || name.contains('win'))) {
          windowsUrl = url;
          windowsApiUrl = trustedApiUrl;
          windowsSize = sizeValue;
        }
      }
    }

    return UpdateInfo(
      version: version,
      tagName: tag,
      notes: (release['body'] as String? ?? '').trim(),
      pageUrl:
          (release['html_url'] as String? ??
                  'https://github.com/${UpdateService.repo}/releases')
              .trim(),
      windowsUrl: windowsUrl,
      androidUrl: androidUrl,
      androidApiUrl: androidApiUrl,
      windowsApiUrl: windowsApiUrl,
      windowsSize: windowsSize,
      androidSize: androidSize,
    );
  }

  /// 归一化版本号：去 v 前缀、去 +build、去 -pre 后缀。
  static String normalizeVersion(String raw) {
    var v = raw.trim().toLowerCase();
    if (v.startsWith('v')) v = v.substring(1);
    final plus = v.indexOf('+');
    if (plus >= 0) v = v.substring(0, plus);
    final dash = v.indexOf('-');
    if (dash >= 0) v = v.substring(0, dash);
    return v;
  }
}

String normalizeVersion(String raw) => UpdateInfoParser.normalizeVersion(raw);

/// 语义化版本比较：a>b 返回正数，a<b 返回负数，相等 0。缺位按 0 补齐。
int compareVersions(String a, String b) {
  final pa = _versionParts(a);
  final pb = _versionParts(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

List<int> _versionParts(String version) {
  final v = normalizeVersion(version);
  if (v.isEmpty) return const [0];
  return v
      .split('.')
      .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
}

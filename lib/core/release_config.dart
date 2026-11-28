/// Fork distribution settings. Keep version in sync with pubspec.yaml;
/// fork_release_test.dart enforces the agreement with packaged metadata.
abstract final class ReleaseConfig {
  static const repository = '1689946817/NEU-Better';
  static const version = '0.4.5';
  static const pluginBranch = 'master';
  static const pluginCatalog =
      'https://raw.githubusercontent.com/$repository/$pluginBranch/plugins/index.json';
  static const pluginCacheFile = 'plugins_catalog_1689946817.json';
}

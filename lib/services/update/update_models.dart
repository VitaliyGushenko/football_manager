import 'dart:convert';

import 'package:footballmanager_sim/coach_career_sim.dart' show stableHash;

/// Числовое сравнение версий: «1.10» новее «1.9».
int compareVersions(String a, String b) {
  final left = _parts(a);
  final right = _parts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final diff = (i < left.length ? left[i] : 0) - (i < right.length ? right[i] : 0);
    if (diff != 0) return diff > 0 ? 1 : -1;
  }
  return 0;
}

List<int> _parts(String value) => value
    .split(RegExp(r'[.+-]'))
    .map((part) => int.tryParse(part) ?? 0)
    .toList(growable: false);

/// versionCode по схеме major * 10000 + minor * 100 + patch.
/// 0.2.0 → 200, 0.2.1 → 201, 1.2.3 → 10203.
int versionCodeFromName(String versionName) {
  final parts = _parts(versionName);
  final major = parts.isNotEmpty ? parts[0] : 0;
  final minor = parts.length > 1 ? parts[1] : 0;
  final patch = parts.length > 2 ? parts[2] : 0;
  return major * 10000 + minor * 100 + patch;
}

class AppVersion {
  const AppVersion({required this.name, required this.code});

  final String name;
  final int code;

  factory AppVersion.fromChannel(dynamic value) {
    if (value is Map) {
      final name = value['versionName']?.toString() ?? '0.0.0';
      final code = (value['versionCode'] as num?)?.toInt() ?? versionCodeFromName(name);
      return AppVersion(name: name, code: code);
    }
    return const AppVersion(name: '0.0.0', code: 0);
  }

  @override
  String toString() => '$name ($code)';
}

class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.assetName,
    required this.sha256,
    required this.sizeBytes,
    required this.minSupportedVersionCode,
    required this.changelog,
    required this.channel,
    required this.force,
    required this.rolloutPercent,
  });

  final String versionName;
  final int versionCode;
  final String apkUrl;
  final String assetName;
  final String sha256;
  final int sizeBytes;
  final int minSupportedVersionCode;
  final String changelog;
  final String channel;
  final bool force;
  final int rolloutPercent;

  bool get isBeta => channel == 'beta';

  bool isNewerThan(AppVersion current) => versionCode > current.code;

  bool isForcedFor(AppVersion current) => force || current.code < minSupportedVersionCode;

  /// Детерминированное попадание устройства в поэтапный rollout (0–100%).
  bool isIncludedInRollout(String seed) {
    if (rolloutPercent >= 100) return true;
    if (rolloutPercent <= 0) return false;
    final bucket = stableHash('rollout|$seed|$versionCode') % 100;
    return bucket < rolloutPercent;
  }

  factory UpdateInfo.fromManifest(
    Map<String, dynamic> json, {
    required String fallbackApkUrl,
    String fallbackVersion = '',
    Set<String> extraHosts = const {},
  }) {
    final versionName = json['versionName']?.toString().trim().isNotEmpty == true
        ? json['versionName'].toString().trim()
        : fallbackVersion;
    final rawApkUrl = json['apkUrl']?.toString().trim();
    final preferredUrl = rawApkUrl == null || rawApkUrl.isEmpty ? fallbackApkUrl : rawApkUrl;
    final apkUrl = isAllowedApkUrl(preferredUrl, extraHosts: extraHosts)
        ? preferredUrl
        : (isAllowedApkUrl(fallbackApkUrl, extraHosts: extraHosts) ? fallbackApkUrl : preferredUrl);
    final rawAssetName = json['apkAsset']?.toString().trim();
    final safeAssetName = rawAssetName == null || rawAssetName.isEmpty
        ? 'coach-career-$versionName.apk'
        : rawAssetName;
    final assetName = RegExp(r'^[A-Za-z0-9._-]+\.apk$').hasMatch(safeAssetName)
        ? safeAssetName
        : 'coach-career-$versionName.apk';
    return UpdateInfo(
      versionName: versionName,
      versionCode: (json['versionCode'] as num?)?.toInt() ?? versionCodeFromName(versionName),
      apkUrl: apkUrl,
      assetName: assetName,
      sha256: (json['sha256']?.toString() ?? '').toLowerCase(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      minSupportedVersionCode: (json['minSupportedVersionCode'] as num?)?.toInt() ?? 0,
      changelog: json['changelog']?.toString() ?? '',
      channel: json['channel']?.toString() ?? 'stable',
      force: json['force'] == true,
      rolloutPercent: ((json['rolloutPercent'] as num?)?.toInt() ?? 100).clamp(0, 100),
    );
  }

  /// Домены, с которых разрешено скачивать APK обновлений.
  /// Тестовые домены (например, `example.test`) в продовый allowlist не входят:
  /// тесты передают их явно через `extraHosts`.
  static const Set<String> allowedApkHosts = {
    'github.com',
    'api.github.com',
    'objects.githubusercontent.com',
    'githubusercontent.com',
    'raw.githubusercontent.com',
  };

  static bool isAllowedApkUrl(String url, {Set<String> extraHosts = const {}}) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    bool matches(Set<String> hosts) =>
        hosts.any((allowed) => host == allowed || host.endsWith('.$allowed'));
    return matches(allowedApkHosts) || matches(extraHosts);
  }

  static UpdateInfo? tryParse(
    String source, {
    required String fallbackApkUrl,
    String fallbackVersion = '',
    Set<String> extraHosts = const {},
  }) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map<String, dynamic>) {
        return UpdateInfo.fromManifest(
          decoded,
          fallbackApkUrl: fallbackApkUrl,
          fallbackVersion: fallbackVersion,
          extraHosts: extraHosts,
        );
      }
    } catch (_) {
      // Битый манифест считаем отсутствующим.
    }
    return null;
  }
}

enum UpdateCheckStatus { available, upToDate, skipped, error }

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.current,
    this.update,
    this.message,
  });

  final UpdateCheckStatus status;
  final AppVersion current;
  final UpdateInfo? update;
  final String? message;

  bool get hasUpdate => update != null;
}

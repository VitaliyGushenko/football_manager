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

  /// Базовый versionCode без ABI-смещения split-per-abi.
  ///
  /// Flutter при `--split-per-abi` добавляет к versionCode APK смещение
  /// архитектуры (`+1000` armeabi-v7a, `+2000` arm64-v8a, `+4000` x86_64),
  /// поэтому [code] установленного APK нельзя напрямую сравнивать с базовым
  /// кодом версии (например, для forced/minSupported). Считаем базовый код
  /// из versionName.
  int get baseVersionCode {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return code;
    final parsed = versionCodeFromName(trimmed);
    return parsed > 0 ? parsed : code;
  }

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

/// Вариант APK под конкретную архитектуру (split-per-abi).
class UpdateApkVariant {
  const UpdateApkVariant({
    required this.apkUrl,
    required this.assetName,
    required this.sha256,
    required this.sizeBytes,
  });

  final String apkUrl;
  final String assetName;
  final String sha256;
  final int sizeBytes;

  static final RegExp _assetPattern = RegExp(r'^[A-Za-z0-9._-]+\.apk$');

  static UpdateApkVariant? tryParse(
    Map<String, dynamic> json, {
    required String fallbackVersion,
    Set<String> extraHosts = const {},
  }) {
    final url = json['apkUrl']?.toString().trim() ?? '';
    if (!UpdateInfo.isAllowedApkUrl(url, extraHosts: extraHosts)) return null;
    final rawAsset = json['apkAsset']?.toString().trim();
    final asset = rawAsset == null || rawAsset.isEmpty
        ? 'coach-career-$fallbackVersion.apk'
        : rawAsset;
    if (!_assetPattern.hasMatch(asset)) return null;
    return UpdateApkVariant(
      apkUrl: url,
      assetName: asset,
      sha256: (json['sha256']?.toString() ?? '').toLowerCase(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'apkUrl': apkUrl,
        'apkAsset': assetName,
        'sha256': sha256,
        'sizeBytes': sizeBytes,
      };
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
    this.variants = const {},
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

  /// APK под конкретные ABI (`arm64-v8a`, `armeabi-v7a`, `x86_64`). Пусто в
  /// старых манифестах и тестах — тогда используется основной APK.
  final Map<String, UpdateApkVariant> variants;

  /// Вариант под архитектуру [abi] с учётом алиасов (`arm64`, `arm`, `x64`).
  UpdateApkVariant? variantForAbi(String? abi) {
    if (abi == null || variants.isEmpty) return null;
    final normalized = abi.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    final direct = variants[normalized];
    if (direct != null) return direct;
    final aliased = switch (normalized) {
      'arm64' || 'aarch64' => 'arm64-v8a',
      'arm' || 'armv7' || 'armeabi' => 'armeabi-v7a',
      'x64' || 'x86-64' || 'amd64' => 'x86_64',
      _ => normalized,
    };
    return variants[aliased];
  }

  /// Копия с URL/именем/хэшем/размером выбранного варианта под [abi].
  /// Неизвестная архитектура или отсутствие вариантов — основной APK.
  UpdateInfo forAbi(String? abi) {
    final variant = variantForAbi(abi);
    if (variant == null) return this;
    return UpdateInfo(
      versionName: versionName,
      versionCode: versionCode,
      apkUrl: variant.apkUrl,
      assetName: variant.assetName,
      sha256: variant.sha256,
      sizeBytes: variant.sizeBytes,
      minSupportedVersionCode: minSupportedVersionCode,
      changelog: changelog,
      channel: channel,
      force: force,
      rolloutPercent: rolloutPercent,
      variants: variants,
    );
  }

  bool get isBeta => channel == 'beta';

  /// Сравнение по versionName: versionCode установленного APK из
  /// --split-per-abi содержит ABI-смещение, а versionCode манифеста может
  /// дополнительно включать запас для старых клиентов.
  bool isNewerThan(AppVersion current) =>
      compareVersions(versionName, current.name) > 0;

  bool isForcedFor(AppVersion current) =>
      force || current.baseVersionCode < minSupportedVersionCode;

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
    final variants = <String, UpdateApkVariant>{};
    final rawVariants = json['variants'];
    if (rawVariants is Map) {
      for (final entry in rawVariants.entries) {
        final raw = entry.value;
        if (raw is! Map) continue;
        final variant = UpdateApkVariant.tryParse(
          raw.cast<String, dynamic>(),
          fallbackVersion: versionName,
          extraHosts: extraHosts,
        );
        if (variant != null) variants[entry.key.toString().toLowerCase()] = variant;
      }
    }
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
      variants: variants,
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

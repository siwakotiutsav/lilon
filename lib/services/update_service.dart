import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/platform_support.dart';

enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  noReleaseYet,
  rateLimited,
  offlineOrError,
}

class ReleaseInfo {
  final String tagName;
  final String version;
  final String releaseNotes;
  final String apkDownloadUrl;
  final String apkFileName;
  final int apkSizeBytes;
  final String htmlUrl;

  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.apkFileName,
    required this.apkSizeBytes,
    required this.htmlUrl,
  });
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final String message;
  final ReleaseInfo? release;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    required this.message,
    this.release,
  });
}

/// Strictly manual, zero-token updater targeting the public LILON repo:
/// https://api.github.com/repos/siwakotiutsav/lilon/releases/latest
/// Never makes background requests and never stores any GitHub token/PAT.
class UpdateService {
  static const String publicReleasesRepo = 'siwakotiutsav/lilon';
  static const String latestReleaseEndpoint =
      'https://api.github.com/repos/$publicReleasesRepo/releases/latest';

  final http.Client? _injectedClient;
  final Future<String> Function()? _versionProvider;

  UpdateService({
    http.Client? client,
    Future<String> Function()? versionProvider,
  })  : _injectedClient = client,
        _versionProvider = versionProvider;

  /// Returns the expected native installer extension for the current OS.
  static String expectedAssetExtensionForCurrentPlatform() {
    if (PlatformSupport.isWindows) return '.exe';
    if (PlatformSupport.isMacOS) return '.dmg';
    if (PlatformSupport.isLinux) return '.deb';
    if (PlatformSupport.isAndroid) return '.apk';
    return '';
  }

  /// Selects the exact native installer asset for the current OS.
  /// NEVER falls back to `.apk` on Windows, macOS, or Linux!
  static Map<String, dynamic>? selectAssetForCurrentPlatform(
    List<dynamic> assets,
  ) {
    final ext = expectedAssetExtensionForCurrentPlatform();
    if (ext.isEmpty) return null;

    final matches = <Map<String, dynamic>>[];
    for (final rawAsset in assets) {
      if (rawAsset is! Map<String, dynamic>) continue;
      final name = (rawAsset['name'] as String? ?? '').toLowerCase();
      if (name.endsWith(ext)) {
        matches.add(rawAsset);
      }
    }
    if (matches.isEmpty) return null;

    if (PlatformSupport.isWindows) {
      for (final m in matches) {
        final n = (m['name'] as String? ?? '').toLowerCase();
        if (n.contains('windows-x64-setup') || n.contains('setup')) return m;
      }
    } else if (PlatformSupport.isAndroid) {
      for (final m in matches) {
        final n = (m['name'] as String? ?? '').toLowerCase();
        if (n.contains('android.apk')) return m;
      }
    }
    return matches.first;
  }

  Future<String> getInstalledVersion() async {
    if (_versionProvider != null) {
      return _versionProvider();
    }
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '4.5.4';
    }
  }

  /// Manually queries the public GitHub Releases API (anonymous, zero tokens).
  Future<UpdateCheckResult> checkForUpdates() async {
    final currentVersion = await getInstalledVersion();
    final client = _injectedClient ?? http.Client();

    try {
      final response = await client
          .get(
            Uri.parse(latestReleaseEndpoint),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'LILON-Client/4.5.4',
            },
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 404) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.noReleaseYet,
          currentVersion: currentVersion,
          message:
              'You\'re on v$currentVersion. No newer public APK release has been published yet.',
        );
      }

      if (response.statusCode == 403 || response.statusCode == 429) {
        final remaining = response.headers['x-ratelimit-remaining'];
        final isRateLimit = response.statusCode == 429 ||
            remaining == '0' ||
            response.body.toLowerCase().contains('rate limit');
        if (isRateLimit) {
          return UpdateCheckResult(
            status: UpdateCheckStatus.rateLimited,
            currentVersion: currentVersion,
            message:
                'GitHub public API rate limit reached for your network. Please wait a bit and try again.',
          );
        }
      }

      if (response.statusCode != 200) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.offlineOrError,
          currentVersion: currentVersion,
          message:
              'Could not reach public GitHub Releases (HTTP ${response.statusCode}). Try again later.',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final tagName = (data['tag_name'] as String? ?? '').trim();
      final body = (data['body'] as String? ?? '').trim();
      final htmlUrl = (data['html_url'] as String? ?? '').trim();
      final assets = (data['assets'] as List<dynamic>? ?? []);

      final cleanRemoteVersion = _normalizeVersion(tagName);
      final isNewer = isVersionNewer(
        remoteVersion: cleanRemoteVersion,
        localVersion: currentVersion,
      );

      if (!isNewer) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
          message: "You're on the latest version! (v$currentVersion)",
        );
      }

      final matchedAsset = selectAssetForCurrentPlatform(assets);
      final expectedExt = expectedAssetExtensionForCurrentPlatform();
      final releasesLink = htmlUrl.isNotEmpty
          ? htmlUrl
          : 'https://github.com/$publicReleasesRepo/releases';

      if (matchedAsset == null ||
          (matchedAsset['browser_download_url'] as String? ?? '').isEmpty) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.offlineOrError,
          currentVersion: currentVersion,
          message:
              'Release $tagName is available, but no ${PlatformSupport.platformDisplayName} installer ($expectedExt) is attached yet. Download directly from $releasesLink',
        );
      }

      final release = ReleaseInfo(
        tagName: tagName,
        version: cleanRemoteVersion,
        releaseNotes:
            body.isEmpty ? 'Bug fixes and curriculum improvements.' : body,
        apkDownloadUrl: matchedAsset['browser_download_url'] as String,
        apkFileName:
            (matchedAsset['name'] as String?) ?? 'lilon-update$expectedExt',
        apkSizeBytes: (matchedAsset['size'] as int?) ?? 0,
        htmlUrl: releasesLink,
      );

      return UpdateCheckResult(
        status: UpdateCheckStatus.updateAvailable,
        currentVersion: currentVersion,
        message: 'New version $tagName is available!',
        release: release,
      );
    } on TimeoutException {
      return UpdateCheckResult(
        status: UpdateCheckStatus.offlineOrError,
        currentVersion: currentVersion,
        message:
            'Update check timed out. Check your internet connection and try again.',
      );
    } on SocketException {
      return UpdateCheckResult(
        status: UpdateCheckStatus.offlineOrError,
        currentVersion: currentVersion,
        message:
            'You appear to be offline. Connect to the internet to manually check for updates.',
      );
    } on http.ClientException {
      return UpdateCheckResult(
        status: UpdateCheckStatus.offlineOrError,
        currentVersion: currentVersion,
        message:
            'Network unavailable. Connect to the internet to check for updates.',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.offlineOrError,
        currentVersion: currentVersion,
        message: 'Update check failed: $e',
      );
    } finally {
      if (_injectedClient == null) {
        client.close();
      }
    }
  }

  /// Downloads the public APK directly via `browser_download_url` with progress
  /// updates and returns the saved local file path.
  Future<String> downloadApk({
    required ReleaseInfo release,
    required void Function(double progress, int receivedBytes, int totalBytes)
        onProgress,
  }) async {
    final client = _injectedClient ?? http.Client();
    try {
      final request = http.Request('GET', Uri.parse(release.apkDownloadUrl));
      request.headers['User-Agent'] = 'LILON-Client/4.3.0';
      final response = await client.send(request).timeout(
            const Duration(seconds: 30),
          );

      if (response.statusCode != 200) {
        throw HttpException(
          'APK download failed (HTTP ${response.statusCode})',
        );
      }

      final total = response.contentLength ?? release.apkSizeBytes;
      final dir = await getTemporaryDirectory();
      final outPath = p.join(dir.path, release.apkFileName);
      final file = File(outPath);
      final sink = file.openWrite();

      int received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        final ratio = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
        onProgress(ratio, received, total);
      }
      await sink.flush();
      await sink.close();
      return outPath;
    } finally {
      if (_injectedClient == null) {
        client.close();
      }
    }
  }

  /// Launches the Android system package installer for the downloaded APK
  /// (or opens the downloaded desktop package cleanly on desktop OSes).
  Future<OpenResult> installApk(String apkPath) {
    if (!PlatformSupport.supportsApkDirectInstall) {
      return OpenFilex.open(apkPath);
    }
    return OpenFilex.open(
      apkPath,
      type: 'application/vnd.android.package-archive',
    );
  }

  static String _normalizeVersion(String raw) {
    final trimmed = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    return trimmed.split('+').first.split('-').first;
  }

  /// Compares semantic versions like 2.0.0 > 1.2.0.
  static bool isVersionNewer({
    required String remoteVersion,
    required String localVersion,
  }) {
    final remoteParts = _parseSemver(remoteVersion);
    final localParts = _parseSemver(localVersion);
    if (remoteParts == null || localParts == null) return false;

    for (int i = 0; i < 3; i++) {
      if (remoteParts[i] > localParts[i]) return true;
      if (remoteParts[i] < localParts[i]) return false;
    }
    return false;
  }

  static List<int>? _parseSemver(String raw) {
    final clean = _normalizeVersion(raw);
    final parts = clean.split('.');
    if (parts.isEmpty) return null;
    final nums = <int>[];
    for (int i = 0; i < 3; i++) {
      final token = i < parts.length ? parts[i] : '0';
      final n = int.tryParse(token);
      if (n == null) return null;
      nums.add(n);
    }
    return nums;
  }
}

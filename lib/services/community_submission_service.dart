import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/community_pronunciation_models.dart';

class AudioValidationReport {
  final bool isValid;
  final String? errorMessage;
  final double durationSec;
  final int sizeBytes;
  final double rms;
  final double clippingRatio;
  final String sha256Hex;

  const AudioValidationReport({
    required this.isValid,
    this.errorMessage,
    this.durationSec = 0.0,
    this.sizeBytes = 0,
    this.rms = 0.0,
    this.clippingRatio = 0.0,
    this.sha256Hex = '',
  });
}

class BatchSubmissionResult {
  final String batchId;
  final int acceptedCount;
  final int rejectedCount;
  final String publicationStatus;
  final bool uploadedToBackend;
  final List<CommunityRecordingEntry> publishedEntries;

  const BatchSubmissionResult({
    required this.batchId,
    required this.acceptedCount,
    required this.rejectedCount,
    required this.publicationStatus,
    required this.uploadedToBackend,
    required this.publishedEntries,
  });
}

class BackendHealthStatus {
  final bool healthy;
  final String status;
  final String repository;
  final int minBatchSize;
  final bool githubPushConfigured;
  final String? errorMessage;

  const BackendHealthStatus({
    required this.healthy,
    this.status = 'unknown',
    this.repository = '',
    this.minBatchSize = 20,
    this.githubPushConfigured = false,
    this.errorMessage,
  });
}

/// Manages contributor invitation sessions (zero GitHub tokens in app!),
/// client-side WAV acoustic validation, local unfinished batch persistence,
/// temporary assignment reservations, minimum-20 batch submission, and real
/// contributor progress history.
class CommunitySubmissionService {
  /// Default live production Render backend URL (overrideable via
  /// `--dart-define=LILON_BACKEND_URL=http://...` for local development).
  static const String defaultProductionBackendUrl = String.fromEnvironment(
    'LILON_BACKEND_URL',
    defaultValue: 'https://lilon-submission-backend.onrender.com',
  );

  /// Generous timeout (90s) to handle Render Free Tier cold-start wake-up (~50s).
  static const Duration coldStartTimeout = Duration(seconds: 90);
  static const String wakeUpNotice =
      'Waking up community server (may take up to 60s)...';

  static const int minFileBytes = 1024;
  static const int maxFileBytes = 2 * 1024 * 1024;
  static const double minDurationSec = 0.25;
  static const double maxDurationSec = 15.0;
  static const double minRms = 0.008;
  static const double maxClippingRatio = 0.05;

  final http.Client _http;
  final Future<Directory> Function()? _dirResolver;

  CommunitySubmissionService({
    http.Client? httpClient,
    Future<Directory> Function()? directoryResolver,
  })  : _http = httpClient ?? http.Client(),
        _dirResolver = directoryResolver;

  Future<Directory> _rootDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_contributor_workspace'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<File> _sessionFile() async =>
      File(p.join((await _rootDir()).path, 'contributor_session.json'));

  Future<File> _historyFile() async =>
      File(p.join((await _rootDir()).path, 'contribution_history.json'));

  Future<File> _batchFile(String languageId, String dialectId) async =>
      File(p.join((await _rootDir()).path, 'draft_${languageId}_$dialectId.json'));

  Future<ContributorSession?> loadSession() async {
    final f = await _sessionFile();
    if (!f.existsSync()) return null;
    try {
      return ContributorSession.fromJson(
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession(ContributorSession session) async {
    final f = await _sessionFile();
    f.writeAsStringSync(jsonEncode(session.toJson()), flush: true);
  }

  Future<void> clearSession() async {
    final f = await _sessionFile();
    if (f.existsSync()) f.deleteSync();
  }

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static bool isValidEmail(String email) => _emailRegex.hasMatch(email.trim());

  /// Verifies `/api/v1/health` with a generous 90s cold-start timeout for
  /// Render Free Tier wake-up.
  Future<BackendHealthStatus> checkBackendHealth({String? backendUrl}) async {
    final target = (backendUrl ?? defaultProductionBackendUrl)
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
    if (target.isEmpty) {
      return const BackendHealthStatus(
        healthy: false,
        errorMessage: 'Offline local mode (no community server configured).',
      );
    }
    try {
      final resp = await _http
          .get(
            Uri.parse('$target/api/v1/health'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(coldStartTimeout);
      if (resp.statusCode != 200) {
        return BackendHealthStatus(
          healthy: false,
          errorMessage: 'Server returned HTTP ${resp.statusCode}.',
        );
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final status = (body['status'] as String?) ?? 'unknown';
      return BackendHealthStatus(
        healthy: status == 'ok',
        status: status,
        repository: (body['repository'] as String?) ?? '',
        minBatchSize: (body['min_batch_size'] as int?) ?? 20,
        githubPushConfigured: (body['github_push_configured'] as bool?) ?? false,
      );
    } catch (e) {
      return BackendHealthStatus(
        healthy: false,
        errorMessage: 'Could not reach server: $e',
      );
    }
  }

  /// Simple contributor identification (Section 8):
  /// Generates display-only `LILON-Name` plus a unique internal ID so duplicate
  /// names never collide. Stores email strictly privately — NEVER published in
  /// GitHub or audio manifests!
  Future<ContributorSession> registerContributor({
    required String name,
    required String email,
    required String languageId,
    required String dialectId,
    String? displayPseudonym,
    String preferredMascotId = 'parrot',
    VoiceCategory voiceCategory = VoiceCategory.other,
    String backendUrl = '',
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.length < 2) {
      throw const FormatException('Please enter your name (at least 2 characters).');
    }
    if (!isValidEmail(cleanEmail)) {
      throw const FormatException('Please enter a valid email address.');
    }

    final displaySource = (displayPseudonym != null && displayPseudonym.trim().isNotEmpty)
        ? displayPseudonym.trim()
        : cleanName;
    final displayId = ContributorSession.formatDisplayId(displaySource);

    if (backendUrl.trim().isNotEmpty) {
      final base = backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final resp = await _http
          .post(
            Uri.parse('$base/api/v1/contributors/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': displaySource,
              'email': cleanEmail,
              'language_id': languageId,
              'dialect_id': dialectId,
            }),
          )
          .timeout(coldStartTimeout);
      if (resp.statusCode != 200) {
        throw StateError(
          'Contributor registration failed (HTTP ${resp.statusCode}).',
        );
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final session = ContributorSession(
        contributorId: body['contributor_id'] as String,
        displayId: (body['display_id'] as String?) ?? displayId,
        pseudonym: displaySource,
        privateEmail: cleanEmail,
        spokenLanguageId: languageId,
        spokenDialectId: dialectId,
        preferredMascotId: preferredMascotId,
        voiceCategory: voiceCategory,
        sessionToken: (body['session_token'] as String?) ?? '',
        backendUrl: base,
        inviteVerified: true,
      );
      await saveSession(session);
      return session;
    }

    // Offline / local contributor session with unique internal ID per email+name
    final digest =
        sha256.convert(utf8.encode('$cleanEmail:$displaySource')).toString();
    final session = ContributorSession(
      contributorId: 'contrib_${digest.substring(0, 12)}',
      displayId: displayId,
      pseudonym: displaySource,
      privateEmail: cleanEmail,
      spokenLanguageId: languageId,
      spokenDialectId: dialectId,
      preferredMascotId: preferredMascotId,
      voiceCategory: voiceCategory,
      sessionToken: 'local_${digest.substring(12, 24)}',
      backendUrl: '',
      inviteVerified: true,
    );
    await saveSession(session);
    return session;
  }

  /// Verifies an invited contributor code via the secure backend proxy (or
  /// local pilot verification when running strictly offline with a pilot code).
  /// Never stores or uses GitHub access tokens in the Flutter client!
  Future<ContributorSession> verifyInviteCode({
    required String inviteCode,
    required String pseudonym,
    String preferredMascotId = 'gopi',
    String backendUrl = '',
  }) async {
    final cleanCode = inviteCode.trim();
    final cleanAlias =
        pseudonym.trim().isEmpty ? 'Community Contributor' : pseudonym.trim();
    if (cleanCode.length < 6) {
      throw const FormatException('Please enter a valid contributor invite code.');
    }

    if (backendUrl.trim().isNotEmpty) {
      final base = backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final resp = await _http
          .post(
            Uri.parse('$base/api/v1/auth/verify-invite'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'invite_code': cleanCode,
              'pseudonym': cleanAlias,
            }),
          )
          .timeout(coldStartTimeout);
      if (resp.statusCode != 200) {
        throw StateError('Invite code was rejected by the submission server (HTTP ${resp.statusCode}).');
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final session = ContributorSession(
        contributorId: body['contributor_id'] as String,
        pseudonym: (body['pseudonym'] as String?) ?? cleanAlias,
        preferredMascotId: preferredMascotId,
        sessionToken: (body['session_token'] as String?) ?? '',
        backendUrl: base,
        inviteVerified: true,
      );
      await saveSession(session);
      return session;
    }

    // Trusted local pilot mode when no remote backend URL is configured yet
    if (!cleanCode.toUpperCase().startsWith('LILON-')) {
      throw StateError(
        'Invalid pilot invite code. Trusted pilot codes start with "LILON-".',
      );
    }
    final digest =
        sha256.convert(utf8.encode('$cleanCode:$cleanAlias')).toString();
    final session = ContributorSession(
      contributorId: 'contrib_${digest.substring(0, 12)}',
      pseudonym: cleanAlias,
      preferredMascotId: preferredMascotId,
      sessionToken: 'local_pilot_${digest.substring(12, 24)}',
      backendUrl: '',
      inviteVerified: true,
    );
    await saveSession(session);
    return session;
  }

  /// Requests temporary expiring reservations from the submission backend so
  /// simultaneous contributors avoid recording the exact same missing words.
  Future<Set<String>> fetchBusyReservations({
    required ContributorSession session,
    required String languageId,
    required String dialectId,
    required List<String> candidateWordIds,
  }) async {
    if (session.backendUrl.isEmpty || candidateWordIds.isEmpty) {
      return const {};
    }
    try {
      final resp = await _http
          .post(
            Uri.parse('${session.backendUrl}/api/v1/reservations/claim'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${session.sessionToken}',
            },
            body: jsonEncode({
              'language_id': languageId,
              'dialect_id': dialectId,
              'word_ids': candidateWordIds.take(30).toList(),
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return const {};
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      return (decoded['already_reserved_word_ids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toSet();
    } catch (_) {
      return const {};
    }
  }

  /// Pure technical pre-flight WAV acoustic validator (Section 11).
  /// Never claims to verify pronunciation correctness or fluency.
  static AudioValidationReport validateWavBytes(
    Uint8List bytes, {
    Set<String> existingHashes = const {},
  }) {
    if (bytes.length < minFileBytes || bytes.length > maxFileBytes) {
      return AudioValidationReport(
        isValid: false,
        errorMessage:
            'File size out of range (${bytes.length} bytes; require 1 KB – 2 MB).',
        sizeBytes: bytes.length,
      );
    }
    if (bytes.length < 44 ||
        String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
        String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
      return const AudioValidationReport(
        isValid: false,
        errorMessage: 'Invalid audio format: expected RIFF/WAVE PCM.',
      );
    }

    final bd = ByteData.sublistView(bytes);
    int offset = 12;
    int audioFormat = 0;
    int channels = 0;
    int sampleRate = 0;
    int bitsPerSample = 0;
    int dataOffset = -1;
    int dataSize = 0;

    while (offset + 8 <= bytes.length) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final bodyStart = offset + 8;
      if (chunkId == 'fmt ' && bodyStart + 16 <= bytes.length) {
        audioFormat = bd.getUint16(bodyStart, Endian.little);
        channels = bd.getUint16(bodyStart + 2, Endian.little);
        sampleRate = bd.getUint32(bodyStart + 4, Endian.little);
        bitsPerSample = bd.getUint16(bodyStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        dataOffset = bodyStart;
        dataSize = math.min(chunkSize, bytes.length - bodyStart);
        break;
      }
      offset = bodyStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (audioFormat != 1 || bitsPerSample != 16 || (channels != 1 && channels != 2)) {
      return const AudioValidationReport(
        isValid: false,
        errorMessage: 'Audio must be 16-bit PCM WAV (mono or stereo).',
      );
    }
    if (sampleRate < 16000 || sampleRate > 48000 || dataOffset < 0 || dataSize <= 0) {
      return AudioValidationReport(
        isValid: false,
        errorMessage: 'Unsupported sample rate ($sampleRate Hz) or missing audio data.',
      );
    }

    final frameBytes = channels * 2;
    final numFrames = dataSize ~/ frameBytes;
    final durationSec = numFrames / sampleRate;
    if (durationSec < minDurationSec || durationSec > maxDurationSec) {
      return AudioValidationReport(
        isValid: false,
        errorMessage:
            'Recording duration ${durationSec.toStringAsFixed(2)}s out of allowed range (0.25s – 15s).',
        durationSec: durationSec,
        sizeBytes: bytes.length,
      );
    }

    double sqSum = 0.0;
    int clipped = 0;
    for (int f = 0; f < numFrames; f++) {
      final pos = dataOffset + f * frameBytes;
      double sample = bd.getInt16(pos, Endian.little) / 32768.0;
      if (channels == 2) {
        sample = (sample + bd.getInt16(pos + 2, Endian.little) / 32768.0) * 0.5;
      }
      sqSum += sample * sample;
      if (sample.abs() >= 0.995) clipped++;
    }

    final rms = math.sqrt(sqSum / math.max(1, numFrames));
    if (rms < minRms) {
      return AudioValidationReport(
        isValid: false,
        errorMessage:
            'Recording is silent or too quiet (RMS ${rms.toStringAsFixed(4)}). Please speak closer to the mic.',
        durationSec: durationSec,
        sizeBytes: bytes.length,
        rms: rms,
      );
    }

    final clipRatio = clipped / math.max(1, numFrames);
    if (clipRatio > maxClippingRatio) {
      return AudioValidationReport(
        isValid: false,
        errorMessage:
            'Excessive audio clipping detected (${(clipRatio * 100).toStringAsFixed(1)}%). Please retry.',
        durationSec: durationSec,
        sizeBytes: bytes.length,
        rms: rms,
        clippingRatio: clipRatio,
      );
    }

    final digest = sha256.convert(bytes).toString();
    if (existingHashes.contains(digest)) {
      return AudioValidationReport(
        isValid: false,
        errorMessage: 'Duplicate audio file content detected. Please record a fresh pronunciation.',
        durationSec: durationSec,
        sizeBytes: bytes.length,
        rms: rms,
        clippingRatio: clipRatio,
        sha256Hex: digest,
      );
    }

    return AudioValidationReport(
      isValid: true,
      durationSec: durationSec,
      sizeBytes: bytes.length,
      rms: rms,
      clippingRatio: clipRatio,
      sha256Hex: digest,
    );
  }

  Future<AudioValidationReport> validateWavFile(
    String filePath, {
    Set<String> existingHashes = const {},
  }) async {
    final f = File(filePath);
    if (!f.existsSync()) {
      return const AudioValidationReport(
        isValid: false,
        errorMessage: 'Recording file not found.',
      );
    }
    return validateWavBytes(
      f.readAsBytesSync(),
      existingHashes: existingHashes,
    );
  }

  /// Copies a validated recording into persistent local draft storage and
  /// saves the unfinished batch so contributors can resume later (Sections 5 & 6).
  Future<SavedRecordingBatch> saveRecordingToDraftBatch({
    required ContributorSession session,
    required String languageId,
    required String dialectId,
    required CommunityPromptItem prompt,
    required String tempAudioPath,
    required AudioValidationReport validation,
  }) async {
    final root = await _rootDir();
    final clipsDir = Directory(p.join(root.path, 'draft_clips', languageId, dialectId));
    if (!clipsDir.existsSync()) clipsDir.createSync(recursive: true);

    final destPath = p.join(
      clipsDir.path,
      '${prompt.wordId}_${DateTime.now().millisecondsSinceEpoch}.wav',
    );
    File(tempAudioPath).copySync(destPath);

    final existing = await loadDraftBatch(languageId, dialectId);
    final updatedList = List<DraftBatchRecording>.from(
      existing?.recordings ?? const [],
    );
    // Replace only if this same contributor re-recorded the same word in this draft
    updatedList.removeWhere((r) => r.wordId == prompt.wordId);
    updatedList.add(
      DraftBatchRecording(
        wordId: prompt.wordId,
        itemType: prompt.itemType,
        text: prompt.text,
        translation: prompt.translation,
        localAudioPath: destPath,
        sha256: validation.sha256Hex,
        durationSec: validation.durationSec,
        sizeBytes: validation.sizeBytes,
        recordedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    final batch = SavedRecordingBatch(
      languageId: languageId,
      dialectId: dialectId,
      contributorId: session.contributorId,
      recordings: updatedList,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    (await _batchFile(languageId, dialectId))
        .writeAsStringSync(jsonEncode(batch.toJson()), flush: true);
    return batch;
  }

  Future<SavedRecordingBatch?> loadDraftBatch(
    String languageId,
    String dialectId,
  ) async {
    final f = await _batchFile(languageId, dialectId);
    if (!f.existsSync()) return null;
    try {
      final batch = SavedRecordingBatch.fromJson(
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
      );
      final live = batch.recordings
          .where((r) => File(r.localAudioPath).existsSync())
          .toList();
      return SavedRecordingBatch(
        languageId: batch.languageId,
        dialectId: batch.dialectId,
        contributorId: batch.contributorId,
        recordings: live,
        updatedAtMs: batch.updatedAtMs,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearDraftBatch(String languageId, String dialectId) async {
    final f = await _batchFile(languageId, dialectId);
    if (f.existsSync()) f.deleteSync();
  }

  Future<List<ContributionHistoryRecord>> loadHistory() async {
    final f = await _historyFile();
    if (!f.existsSync()) return const [];
    try {
      final list = jsonDecode(f.readAsStringSync()) as List<dynamic>;
      return list
          .map(
            (e) => ContributionHistoryRecord.fromJson(e as Map<String, dynamic>),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> appendContributionHistory(
    ContributionHistoryRecord record,
  ) =>
      _appendHistory(record);

  Future<void> _appendHistory(ContributionHistoryRecord record) async {
    final list = List<ContributionHistoryRecord>.from(await loadHistory());
    list.insert(0, record);
    (await _historyFile()).writeAsStringSync(
      jsonEncode(list.map((e) => e.toJson()).toList()),
      flush: true,
    );
  }

  /// Submits a completed recording batch enforcing:
  ///   - Invited contributor authentication
  ///   - Minimum 20 recordings (with `<20` remaining verified prompts exception)
  ///   - Unlimited recordings above 20
  ///   - Explicit 5-part consent (public playback, redistribution, offline, no AI training, non-retractable offline notice)
  ///   - Technical validation of every clip
  Future<BatchSubmissionResult> submitBatch({
    required ContributorSession session,
    required SavedRecordingBatch batch,
    required int remainingUncoveredPrompts,
    required ContributorConsent consent,
  }) async {
    if (!session.inviteVerified || session.contributorId.isEmpty) {
      throw StateError('Only invited contributors may submit recordings.');
    }
    if (!consent.isComplete) {
      throw StateError(
        'Please confirm all required publication consent & no-AI-training checkboxes.',
      );
    }

    final requiredMin = ContributionPriorityEngine.minimumBatchSize(
      remainingUncoveredPrompts: remainingUncoveredPrompts,
    );
    if (batch.recordings.length < requiredMin) {
      throw StateError(
        'Batch requires at least $requiredMin recordings (currently ${batch.recordings.length}).',
      );
    }

    final seenHashes = <String>{};
    final validDrafts = <DraftBatchRecording>[];
    int rejected = 0;
    for (final rec in batch.recordings) {
      final check = await validateWavFile(
        rec.localAudioPath,
        existingHashes: seenHashes,
      );
      if (!check.isValid) {
        rejected++;
        continue;
      }
      seenHashes.add(check.sha256Hex);
      validDrafts.add(rec);
    }

    if (validDrafts.length < requiredMin) {
      throw StateError(
        'Only ${validDrafts.length} recordings passed technical validation (minimum $requiredMin required).',
      );
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    String batchId =
        'batch_${batch.languageId}_${DateTime.now().millisecondsSinceEpoch}';
    bool uploadedToBackend = false;

    if (session.backendUrl.isNotEmpty) {
      final recPayload = <Map<String, dynamic>>[];
      for (final r in validDrafts) {
        final bytes = await File(r.localAudioPath).readAsBytes();
        recPayload.add({
          'word_id': r.wordId,
          'item_type': r.itemType,
          'text': r.text,
          'audio_base64': base64Encode(bytes),
        });
      }
      final resp = await _http
          .post(
            Uri.parse('${session.backendUrl}/api/v1/submissions'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${session.sessionToken}',
            },
            body: jsonEncode({
              'language_id': batch.languageId,
              'dialect_id': batch.dialectId,
              'preferred_mascot_id': session.preferredMascotId,
              'voice_category': session.voiceCategory.wire,
              'remaining_uncovered_count': remainingUncoveredPrompts,
              'consent': consent.toJson(),
              'recordings': recPayload,
            }),
          )
          .timeout(coldStartTimeout);

      if (resp.statusCode != 200) {
        String detail = '';
        try {
          final errJson = jsonDecode(resp.body) as Map<String, dynamic>;
          detail = (errJson['message'] as String?) ??
              (errJson['error'] as String?) ??
              '';
        } catch (_) {}
        final suffix = detail.isNotEmpty ? ' — $detail' : '';
        throw StateError(
          'Submission server rejected batch (HTTP ${resp.statusCode})$suffix',
        );
      }
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      batchId = (decoded['batch_id'] as String?) ?? batchId;
      uploadedToBackend = true;
    }

    // Build published COMMUNITY_CONTRIBUTED entries (NEVER NATIVE_SPEAKER_VERIFIED)
    final publishedEntries = validDrafts.map((d) {
      final shortSha = d.sha256.length >= 6 ? d.sha256.substring(0, 6) : d.sha256;
      return CommunityRecordingEntry(
        recordingId:
            '${batch.languageId}_${batch.dialectId}_${d.wordId}_${session.contributorId}_$shortSha',
        contributorId: session.contributorId,
        contributorPseudonym: session.effectiveDisplayId,
        preferredMascotId: session.preferredMascotId,
        voiceCategory: session.voiceCategory,
        languageId: batch.languageId,
        dialectId: batch.dialectId,
        wordId: d.wordId,
        itemType: d.itemType,
        text: d.text,
        localPath: d.localAudioPath,
        sha256: d.sha256,
        durationSec: d.durationSec,
        sizeBytes: d.sizeBytes,
        submittedAtUtc: nowIso,
        validationStatus: 'TECHNICAL_PASS',
        publicationStatus: PublicationStatus.communityContributed,
      );
    }).toList();

    await _appendHistory(
      ContributionHistoryRecord(
        batchId: batchId,
        languageId: batch.languageId,
        dialectId: batch.dialectId,
        contributorId: session.contributorId,
        submittedCount: batch.recordings.length,
        publishedCount: publishedEntries.length,
        status: PublicationStatus.communityContributed.wire,
        submittedAtUtc: nowIso,
      ),
    );
    await clearDraftBatch(batch.languageId, batch.dialectId);

    return BatchSubmissionResult(
      batchId: batchId,
      acceptedCount: publishedEntries.length,
      rejectedCount: rejected,
      publicationStatus: PublicationStatus.communityContributed.wire,
      uploadedToBackend: uploadedToBackend,
      publishedEntries: publishedEntries,
    );
  }
}

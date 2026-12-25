import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'whisper_model_manager.dart';

/// Abstraction for offline multilingual Whisper speech recognition so UI &
/// session controllers run on the persistent background isolate in production
/// and deterministic fakes in tests.
abstract class WhisperTranscriber {
  bool get isReady;
  String? get activeLanguageCode;
  Future<void> ensureInitialized(
    WhisperModelPaths paths, {
    String languageCode = 'es',
  });
  Future<String> transcribe(Float32List samples, {int sampleRate = 16000});
  Future<void> dispose();
}

/// Persistent background-isolate `sherpa_onnx` Whisper engine supporting
/// dynamic explicit language configuration (`es`, `en`, `ne`, `hi`, `zh`) —
/// never hardcoding Spanish and never loading multiple large models in RAM.
class WhisperIsolateEngine implements WhisperTranscriber {
  /// Documented language codes supported by multilingual OpenAI Whisper models
  /// within LILON's catalog. Indigenous languages NOT supported by Whisper
  /// (Tamang, Nepal Bhasa, Gurung, Magar, Limbu, Tharu, etc.) are rejected here!
  static const Set<String> whisperSupportedLanguageCodes = {
    'es',
    'en',
    'ne',
    'hi',
    'zh',
  };

  Isolate? _isolate;
  SendPort? _workerSendPort;
  ReceivePort? _mainReceivePort;
  StreamSubscription<dynamic>? _mainSub;

  Completer<void>? _initCompleter;
  final Map<int, Completer<String>> _pendingRequests = {};
  int _nextRequestId = 1;
  bool _ready = false;
  WhisperModelPaths? _loadedPaths;
  String? _activeLanguageCode;

  @override
  bool get isReady => _ready;

  @override
  String? get activeLanguageCode => _activeLanguageCode;

  @override
  Future<void> ensureInitialized(
    WhisperModelPaths paths, {
    String languageCode = 'es',
  }) async {
    final normalizedLang = languageCode.trim().toLowerCase();
    if (!whisperSupportedLanguageCodes.contains(normalizedLang)) {
      throw UnsupportedError(
        'Multilingual Whisper does not have verified support for language code "$normalizedLang".',
      );
    }

    if (_ready &&
        _activeLanguageCode == normalizedLang &&
        _loadedPaths?.encoderPath == paths.encoderPath &&
        _loadedPaths?.decoderPath == paths.decoderPath) {
      return;
    }

    if (_initCompleter != null) {
      await _initCompleter!.future;
      if (_ready &&
          _activeLanguageCode == normalizedLang &&
          _loadedPaths?.encoderPath == paths.encoderPath) {
        return;
      }
    }

    final completer = Completer<void>();
    _initCompleter = completer;

    try {
      await _disposeWorkerOnly();

      final mainPort = ReceivePort();
      _mainReceivePort = mainPort;

      final handshake = Completer<SendPort>();
      _mainSub = mainPort.listen((message) {
        if (message is SendPort && !handshake.isCompleted) {
          handshake.complete(message);
          return;
        }
        if (message is Map) {
          final type = message['type'] as String?;
          if (type == 'init_ok') {
            _ready = true;
            _loadedPaths = paths;
            _activeLanguageCode = normalizedLang;
            if (!completer.isCompleted) completer.complete();
          } else if (type == 'init_error') {
            _ready = false;
            final err = message['error'] as String? ?? 'Whisper init failed';
            if (!completer.isCompleted) {
              completer.completeError(Exception(err));
            }
          } else if (type == 'decode_result') {
            final id = message['id'] as int;
            final text = message['text'] as String? ?? '';
            final req = _pendingRequests.remove(id);
            req?.complete(text);
          } else if (type == 'decode_error') {
            final id = message['id'] as int;
            final err = message['error'] as String? ?? 'Decode error';
            final req = _pendingRequests.remove(id);
            req?.completeError(Exception(err));
          }
        }
      });

      _isolate = await Isolate.spawn<SendPort>(
        _whisperWorkerMain,
        mainPort.sendPort,
        debugName: 'LilonWhisperWorker',
      );

      _workerSendPort =
          await handshake.future.timeout(const Duration(seconds: 10));

      _workerSendPort!.send({
        'cmd': 'init',
        'encoder': paths.encoderPath,
        'decoder': paths.decoderPath,
        'tokens': paths.tokensPath,
        'language': normalizedLang,
        'task': 'transcribe',
        'numThreads': 2,
      });

      await completer.future.timeout(const Duration(seconds: 30));
    } catch (e) {
      _ready = false;
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
      rethrow;
    } finally {
      _initCompleter = null;
    }
  }

  @override
  Future<String> transcribe(
    Float32List samples, {
    int sampleRate = 16000,
  }) async {
    if (!_ready || _workerSendPort == null) {
      throw StateError('WhisperIsolateEngine is not initialized');
    }
    if (samples.isEmpty) return '';

    final id = _nextRequestId++;
    final completer = Completer<String>();
    _pendingRequests[id] = completer;

    final transferable = TransferableTypedData.fromList([
      samples.buffer.asUint8List(
        samples.offsetInBytes,
        samples.lengthInBytes,
      ),
    ]);

    _workerSendPort!.send({
      'cmd': 'decode',
      'id': id,
      'samples': transferable,
      'sampleRate': sampleRate,
    });

    return completer.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        _pendingRequests.remove(id);
        return '';
      },
    );
  }

  Future<void> _disposeWorkerOnly() async {
    _ready = false;
    _loadedPaths = null;
    _activeLanguageCode = null;
    for (final c in _pendingRequests.values) {
      if (!c.isCompleted) c.complete('');
    }
    _pendingRequests.clear();

    try {
      _workerSendPort?.send({'cmd': 'dispose'});
    } catch (_) {}
    _workerSendPort = null;

    await _mainSub?.cancel();
    _mainSub = null;
    _mainReceivePort?.close();
    _mainReceivePort = null;

    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  @override
  Future<void> dispose() async {
    await _disposeWorkerOnly();
  }
}

void _whisperWorkerMain(SendPort mainPort) {
  final workerPort = ReceivePort();
  mainPort.send(workerPort.sendPort);

  sherpa.OfflineRecognizer? recognizer;
  bool bindingsInitialized = false;

  workerPort.listen((message) {
    if (message is! Map) return;
    final cmd = message['cmd'] as String?;

    if (cmd == 'init') {
      try {
        if (!bindingsInitialized) {
          sherpa.initBindings();
          bindingsInitialized = true;
        }
        recognizer?.free();
        recognizer = null;

        final config = sherpa.OfflineRecognizerConfig(
          model: sherpa.OfflineModelConfig(
            whisper: sherpa.OfflineWhisperModelConfig(
              encoder: message['encoder'] as String,
              decoder: message['decoder'] as String,
              language: message['language'] as String? ?? 'es',
              task: message['task'] as String? ?? 'transcribe',
            ),
            tokens: message['tokens'] as String,
            modelType: 'whisper',
            numThreads: message['numThreads'] as int? ?? 2,
            debug: false,
          ),
        );

        recognizer = sherpa.OfflineRecognizer(config);
        mainPort.send({'type': 'init_ok'});
      } catch (e) {
        debugPrint('Whisper worker init error: $e');
        mainPort.send({'type': 'init_error', 'error': e.toString()});
      }
      return;
    }

    if (cmd == 'decode') {
      final id = message['id'] as int;
      try {
        final rec = recognizer;
        if (rec == null) {
          mainPort.send({'type': 'decode_result', 'id': id, 'text': ''});
          return;
        }

        final ttd = message['samples'] as TransferableTypedData;
        final byteBuffer = ttd.materialize();
        final samples = byteBuffer.asFloat32List();
        final sampleRate = message['sampleRate'] as int? ?? 16000;

        final stream = rec.createStream();
        try {
          stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
          rec.decode(stream);
          final rawText = rec.getResult(stream).text.trim();
          final cleaned = rawText
              .replaceAll(RegExp(r'\[[^\]]*\]'), '')
              .replaceAll(RegExp(r'\([^\)]*\)'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          mainPort.send({'type': 'decode_result', 'id': id, 'text': cleaned});
        } finally {
          stream.free();
        }
      } catch (e) {
        mainPort.send({
          'type': 'decode_error',
          'id': id,
          'error': e.toString(),
        });
      }
      return;
    }

    if (cmd == 'dispose') {
      try {
        recognizer?.free();
      } catch (_) {}
      recognizer = null;
      workerPort.close();
      return;
    }
  });
}

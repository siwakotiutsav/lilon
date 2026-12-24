import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'whisper_model_manager.dart';

/// Abstraction for offline Spanish speech transcription so UI & session
/// controllers can run on the real persistent Whisper background isolate in
/// production and deterministic fakes in tests.
abstract class WhisperTranscriber {
  bool get isReady;
  Future<void> ensureInitialized(WhisperModelPaths paths);
  Future<String> transcribe(Float32List samples, {int sampleRate = 16000});
  Future<void> dispose();
}

/// Persistent background-isolate `sherpa_onnx` Whisper engine strictly locked to
/// Spanish (`language: 'es'`, `task: 'transcribe'`).
///
/// Keeping the recognizer alive inside a dedicated worker [Isolate] guarantees:
/// 1. Zero UI-thread jank or dropped frames during model loading or decoding.
/// 2. Instant subsequent decodes without re-reading ONNX weights from disk.
class WhisperIsolateEngine implements WhisperTranscriber {
  Isolate? _isolate;
  SendPort? _workerSendPort;
  ReceivePort? _mainReceivePort;
  StreamSubscription<dynamic>? _mainSub;

  Completer<void>? _initCompleter;
  final Map<int, Completer<String>> _pendingRequests = {};
  int _nextRequestId = 1;
  bool _ready = false;
  WhisperModelPaths? _loadedPaths;

  @override
  bool get isReady => _ready;

  @override
  Future<void> ensureInitialized(WhisperModelPaths paths) async {
    if (_ready &&
        _loadedPaths?.encoderPath == paths.encoderPath &&
        _loadedPaths?.decoderPath == paths.decoderPath) {
      return;
    }

    if (_initCompleter != null) {
      return _initCompleter!.future;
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
        debugName: 'SpanishWhisperWorker',
      );

      _workerSendPort = await handshake.future
          .timeout(const Duration(seconds: 10));

      _workerSendPort!.send({
        'cmd': 'init',
        'encoder': paths.encoderPath,
        'decoder': paths.decoderPath,
        'tokens': paths.tokensPath,
        'language': 'es', // Strictly Spanish-locked!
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

    // Transfer raw Float32 bytes cleanly across isolate boundary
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

/// Top-level worker isolate entry point.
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
          // Strip occasional Whisper non-speech bracket annotations like [Música] or (risas)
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

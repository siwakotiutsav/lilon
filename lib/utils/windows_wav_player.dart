import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';

typedef _GetProcessHeapNative = IntPtr Function();
typedef _GetProcessHeapDart = int Function();

typedef _HeapAllocNative = Pointer<Uint16> Function(
  IntPtr hHeap,
  Uint32 dwFlags,
  IntPtr dwBytes,
);
typedef _HeapAllocDart = Pointer<Uint16> Function(
  int hHeap,
  int dwFlags,
  int dwBytes,
);

typedef _HeapFreeNative = Int32 Function(
  IntPtr hHeap,
  Uint32 dwFlags,
  Pointer<Uint16> lpMem,
);
typedef _HeapFreeDart = int Function(
  int hHeap,
  int dwFlags,
  Pointer<Uint16> lpMem,
);

typedef _PlaySoundWNative = Int32 Function(
  Pointer<Uint16> pszSound,
  IntPtr hmod,
  Uint32 fdwSound,
);
typedef _PlaySoundWDart = int Function(
  Pointer<Uint16> pszSound,
  int hmod,
  int fdwSound,
);

/// Zero-dependency native Windows PCM `.wav` player backed by `winmm.dll`'s
/// `PlaySoundW(SND_FILENAME | SND_ASYNC | SND_NODEFAULT)`.
///
/// Bypasses `audioplayers_windows` / Windows MediaFoundation `IMFMediaEngine`
/// issues with 16 kHz mono WAVs and stalled `seek(0)` calls, guaranteeing
/// crisp, full-duration, non-blocking playback of unmodified `.wav` files on
/// Windows 10/11.
class WindowsNativeWavPlayer {
  static const int _sndAsync = 0x0001;
  static const int _sndNoDefault = 0x0002;
  static const int _sndFilename = 0x00020000;

  static _GetProcessHeapDart? _getProcessHeap;
  static _HeapAllocDart? _heapAlloc;
  static _HeapFreeDart? _heapFree;
  static _PlaySoundWDart? _playSoundW;
  static bool _loadAttempted = false;

  static bool get isSupported => Platform.isWindows && _ensureLoaded();

  static bool _ensureLoaded() {
    if (!Platform.isWindows) return false;
    if (_loadAttempted) return _playSoundW != null;
    _loadAttempted = true;
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final winmm = DynamicLibrary.open('winmm.dll');
      _getProcessHeap = kernel32.lookupFunction<_GetProcessHeapNative,
          _GetProcessHeapDart>('GetProcessHeap');
      _heapAlloc =
          kernel32.lookupFunction<_HeapAllocNative, _HeapAllocDart>('HeapAlloc');
      _heapFree =
          kernel32.lookupFunction<_HeapFreeNative, _HeapFreeDart>('HeapFree');
      _playSoundW =
          winmm.lookupFunction<_PlaySoundWNative, _PlaySoundWDart>('PlaySoundW');
      return true;
    } catch (e) {
      debugPrint('WindowsNativeWavPlayer unavailable (falling back): $e');
      _playSoundW = null;
      return false;
    }
  }

  /// Plays an unmodified local `.wav` file asynchronously via `winmm.dll`.
  /// Returns `true` if Windows accepted and started native playback.
  static bool playWavFileAsync(String filePath) {
    if (!isSupported) return false;
    final heap = _getProcessHeap!();
    if (heap == 0) return false;

    final units = filePath.codeUnits;
    final byteLen = (units.length + 1) * 2;
    final ptr = _heapAlloc!(heap, 0, byteLen);
    if (ptr == nullptr) return false;

    try {
      final view = ptr.asTypedList(units.length + 1);
      for (int i = 0; i < units.length; i++) {
        view[i] = units[i];
      }
      view[units.length] = 0; // UTF-16 null terminator

      final ok = _playSoundW!(
        ptr,
        0,
        _sndFilename | _sndAsync | _sndNoDefault,
      );
      debugPrint(
        'LILON WinMM PlaySoundW -> result=$ok path=$filePath',
      );
      return ok != 0;
    } catch (e) {
      debugPrint('LILON WinMM PlaySoundW error: $e');
      return false;
    } finally {
      _heapFree!(heap, 0, ptr);
    }
  }

  /// Stops any currently playing `PlaySoundW` sound cleanly.
  static void stop() {
    if (!isSupported) return;
    try {
      _playSoundW!(nullptr, 0, 0);
    } catch (_) {}
  }
}

import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';

/// Native helpers from windows/runner/desktop.cpp. Everything does nothing
/// where they don't exist: other systems, and `flutter test`.
abstract final class WindowsDesktop {
  static final DynamicLibrary? _runner = () {
    if (!Platform.isWindows) return null;
    final exe = DynamicLibrary.executable();
    return exe.providesSymbol('FocusTrackBlock') ? exe : null;
  }();

  static bool get available => _runner != null;

  /// Minimises [window] and puts FocusTrack in front.
  static final void Function(int window) block =
      _runner?.lookupFunction<Void Function(IntPtr), void Function(int)>(
        'FocusTrackBlock',
      ) ??
      (_) {};

  static final void Function(int) _setLocked =
      _runner?.lookupFunction<Void Function(Int32), void Function(int)>(
        'FocusTrackSetLocked',
      ) ??
      (_) {};

  /// While locked, quitting is off and FocusTrack starts again if ended.
  static void setLocked(bool locked) => _setLocked(locked ? 1 : 0);

  static final void Function(int, int, int) _setTitleBar =
      _runner?.lookupFunction<
        Void Function(Uint32, Uint32, Int32),
        void Function(int, int, int)
      >('FocusTrackSetTitleBar') ??
      (_, _, _) {};

  static void setTitleBar(ui.Color fill, ui.Color ink, {required bool dark}) =>
      _setTitleBar(
        fill.toARGB32() & 0xFFFFFF,
        ink.toARGB32() & 0xFFFFFF,
        dark ? 1 : 0,
      );

  static final void Function(Pointer<Utf16>, Pointer<Utf16>) _notify =
      _runner?.lookupFunction<
        Void Function(Pointer<Utf16>, Pointer<Utf16>),
        void Function(Pointer<Utf16>, Pointer<Utf16>)
      >('FocusTrackNotify') ??
      (_, _) {};

  static void notify(String title, String text) => using(
    (arena) => _notify(
      title.toNativeUtf16(allocator: arena),
      text.toNativeUtf16(allocator: arena),
    ),
  );

  static final int Function() _starts =
      _runner?.lookupFunction<Int32 Function(), int Function()>(
        'FocusTrackStartsWithWindows',
      ) ??
      () => 0;
  static final void Function(int) _setStarts =
      _runner?.lookupFunction<Void Function(Int32), void Function(int)>(
        'FocusTrackSetStartsWithWindows',
      ) ??
      (_) {};

  static bool get startsWithWindows => _starts() != 0;
  static set startsWithWindows(bool on) => _setStarts(on ? 1 : 0);

  static final _icon = _runner
      ?.lookupFunction<
        Int32 Function(Pointer<Utf16>, Int32, Pointer<Uint8>),
        int Function(Pointer<Utf16>, int, Pointer<Uint8>)
      >('FocusTrackIcon');

  /// The icon of the program at [path].
  static Future<ui.Image?> icon(String path) async {
    const size = 64;
    final draw = _icon;
    if (draw == null) return null;
    final pixels = using((arena) {
      final buffer = arena<Uint8>(size * size * 4);
      return draw(path.toNativeUtf16(allocator: arena), size, buffer) == 0
          ? null
          : ui.ImmutableBuffer.fromUint8List(
              buffer.asTypedList(size * size * 4).sublist(0),
            );
    });
    if (pixels == null) return null;
    final descriptor = ui.ImageDescriptor.raw(
      await pixels,
      width: size,
      height: size,
      pixelFormat: ui.PixelFormat.bgra8888,
    );
    final codec = await descriptor.instantiateCodec();
    return (await codec.getNextFrame()).image;
  }
}

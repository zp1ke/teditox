import 'dart:convert';
import 'dart:typed_data';

import 'package:charset_converter/charset_converter.dart';

/// Text produced by [EncodingService.decode], with the charset actually used.
///
/// Carrying the encoding back avoids a second detection pass over the whole
/// buffer and lets callers report the truth even when a fallback kicked in.
class DecodeResult {
  /// Creates a decode result.
  const DecodeResult(this.text, this.encoding, {this.fellBack = false});

  /// Decoded text.
  final String text;

  /// Charset the text was decoded with.
  final String encoding;

  /// True when the detected charset failed and UTF-8 was substituted.
  final bool fellBack;
}

/// A charset conversion the platform could not perform.
///
/// Only raised for an explicitly requested charset. Silent UTF-8 fallback used
/// to leave the status bar claiming an encoding that was never applied.
class EncodingException implements Exception {
  /// Creates a conversion failure for [encoding].
  const EncodingException(this.encoding, this.message);

  /// Charset that could not be used.
  final String encoding;

  /// Underlying message.
  final String? message;

  @override
  String toString() => 'EncodingException($encoding, $message)';
}

/// Detection outcome: the charset, plus the decoded text when the bytes turned
/// out to be strict UTF-8 so the caller does not have to decode them again.
class _Detection {
  const _Detection(this.encoding, [this.utf8Text]);

  final String encoding;
  final String? utf8Text;
}

/// Service for encoding and decoding text with various character sets.
class EncodingService {
  /// Ordered list for selection UI.
  final List<String> supported = [
    'utf-8',
    'utf-16le',
    'utf-16be',
    'iso-8859-1',
    'windows-1252',
    'us-ascii',
  ];

  /// Decode a list of bytes into a string.
  ///
  /// When [forcedEncoding] is given it is used as-is and a failure raises
  /// [EncodingException]: the user asked for that charset, so quietly handing
  /// back UTF-8 mojibake would be worse than an error. Auto-detected charsets
  /// still fall back to UTF-8, reported via [DecodeResult.fellBack].
  ///
  /// Detection and decoding share a single pass over [bytes]. The common case
  /// (BOM-less valid UTF-8, including plain ASCII) decodes exactly once; the
  /// previous implementation validated with a full throwaway decode, detected
  /// again from `FileService`, and then decoded a third time.
  Future<DecodeResult> decode(List<int> bytes, {String? forcedEncoding}) async {
    if (forcedEncoding != null) {
      return DecodeResult(
        await _convert(bytes, forcedEncoding, allowMalformedUtf8: true),
        forcedEncoding,
      );
    }

    final detection = _detect(bytes);
    final reused = detection.utf8Text;
    if (reused != null) return DecodeResult(reused, 'utf-8');

    try {
      final text = await _convert(bytes, detection.encoding);
      return DecodeResult(text, detection.encoding);
    } on Exception {
      // Detection is a heuristic, so an unexpected charset failure degrades
      // rather than blocking the open.
      return DecodeResult(
        utf8.decode(bytes, allowMalformed: true),
        'utf-8',
        fellBack: true,
      );
    }
  }

  /// Encode a string into a list of bytes using the specified encoding.
  ///
  /// Throws [EncodingException] when [encoding] cannot be used, rather than
  /// silently writing UTF-8 under a different label.
  Future<List<int>> encode(String text, String encoding) async {
    try {
      return switch (encoding) {
        'utf-8' => utf8.encode(text),
        String() => await CharsetConverter.encode(encoding, text),
      };
    } on Exception catch (e) {
      throw EncodingException(encoding, e.toString());
    }
  }

  /// Detect the encoding of a list of bytes.
  ///
  /// A BOM wins. Otherwise valid UTF-8 (including ASCII) stays UTF-8 so a
  /// normal text file is not labelled Latin-1. Invalid UTF-8 is scored as
  /// Windows-1252 when it contains bytes that encoding uses for punctuation,
  /// and ISO-8859-1 otherwise. UTF-16 without a BOM is recognised when one
  /// half of the sample is NULs.
  String detectEncoding(List<int> bytes) => _detect(bytes).encoding;

  _Detection _detect(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return const _Detection('utf-8');
    }
    if (bytes.length >= 2) {
      if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
        return const _Detection('utf-16le');
      }
      if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
        return const _Detection('utf-16be');
      }
    }
    // Must run before the UTF-8 test: UTF-16 ASCII ("A\0B\0") is also valid
    // UTF-8, so a strict decode would silently win and keep the NULs.
    final utf16 = _utf16WithoutBom(bytes);
    if (utf16 != null) return _Detection(utf16);
    try {
      // Strict: throws on the first invalid sequence, and the result is reused
      // by decode() so the buffer is not walked twice.
      return _Detection('utf-8', utf8.decode(bytes));
    } on FormatException {
      return _Detection(
        _hasWindows1252Punctuation(bytes) ? 'windows-1252' : 'iso-8859-1',
      );
    }
  }

  Future<String> _convert(
    List<int> bytes,
    String encoding, {
    bool allowMalformedUtf8 = false,
  }) async {
    if (encoding == 'utf-8') {
      return utf8.decode(bytes, allowMalformed: allowMalformedUtf8);
    }
    try {
      return await CharsetConverter.decode(encoding, Uint8List.fromList(bytes));
    } on Exception catch (e) {
      throw EncodingException(encoding, e.toString());
    }
  }
}

/// Windows-1252 uses these for printable characters. ISO-8859-1 treats the
/// same bytes as controls, so their presence is a strong CP1252 signal.
const _windows1252Punctuation = <int>{
  0x80,
  0x82,
  0x83,
  0x84,
  0x85,
  0x86,
  0x87,
  0x88,
  0x89,
  0x8A,
  0x8B,
  0x8C,
  0x8E,
  0x91,
  0x92,
  0x93,
  0x94,
  0x95,
  0x96,
  0x97,
  0x98,
  0x99,
  0x9A,
  0x9B,
  0x9C,
  0x9E,
  0x9F,
};

bool _hasWindows1252Punctuation(List<int> bytes) {
  for (final byte in bytes) {
    if (_windows1252Punctuation.contains(byte)) return true;
  }
  return false;
}

/// Returns a UTF-16 encoding when one byte of each pair is NUL, or null.
String? _utf16WithoutBom(List<int> bytes) {
  if (bytes.length < 8 || bytes.length.isOdd) return null;
  final sample = bytes.length < 64 ? bytes.length : 64;
  var evenNulls = 0;
  var oddNulls = 0;
  for (var i = 0; i < sample; i++) {
    if (bytes[i] != 0) continue;
    if (i.isEven) {
      evenNulls++;
    } else {
      oddNulls++;
    }
  }
  final pairs = sample ~/ 2;
  if (oddNulls >= pairs * 3 ~/ 4 && evenNulls == 0) return 'utf-16le';
  if (evenNulls >= pairs * 3 ~/ 4 && oddNulls == 0) return 'utf-16be';
  return null;
}

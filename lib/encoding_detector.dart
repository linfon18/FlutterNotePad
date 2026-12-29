import 'dart:convert';
import 'package:fast_gbk/fast_gbk.dart';

/// 支持的文本编码类型
enum TextEncodingKind {
  utf8,
  utf8Bom,
  utf16le,
  utf16be,
  gbk,
  latin1,
}

/// 解码结果，包含文本内容与检测到的编码
class DecodedText {
  final String text;
  final TextEncodingKind encoding;

  const DecodedText({required this.text, required this.encoding});
}

/// 编码检测器 - 自动检测并解码各种编码的文本
class EncodingDetector {
  /// 检测编码并返回解码结果（包含编码信息）
  static DecodedText decodeWithInfo(List<int> bytes) {
    if (bytes.isEmpty) {
      return const DecodedText(text: '', encoding: TextEncodingKind.utf8);
    }

    // 1. 检查 BOM
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return DecodedText(
        text: utf8.decode(bytes.sublist(3), allowMalformed: true),
        encoding: TextEncodingKind.utf8Bom,
      );
    }
    if (bytes.length >= 2) {
      if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
        return DecodedText(
          text: _decodeUtf16(bytes.sublist(2), bigEndian: true),
          encoding: TextEncodingKind.utf16be,
        );
      }
      if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
        return DecodedText(
          text: _decodeUtf16(bytes.sublist(2), bigEndian: false),
          encoding: TextEncodingKind.utf16le,
        );
      }
    }

    // 2. 无 BOM 的 UTF-16 启发式检测
    final utf16Kind = _detectUtf16WithoutBom(bytes);
    if (utf16Kind != null) {
      final utf16Text = _decodeUtf16(
        bytes,
        bigEndian: utf16Kind == TextEncodingKind.utf16be,
      );
      if (!_containsGarbledText(utf16Text)) {
        return DecodedText(text: utf16Text, encoding: utf16Kind);
      }
    }

    // 3. 尝试 UTF-8 解码并验证
    final utf8Result = _tryDecodeUTF8(bytes);
    if (utf8Result.isValid) {
      return DecodedText(
        text: utf8Result.text,
        encoding: TextEncodingKind.utf8,
      );
    }

    // 4. 尝试 GBK 解码
    if (_hasChineseEncodingPattern(bytes)) {
      final gbkText = _tryGbk(bytes);
      if (gbkText != null) {
        return DecodedText(text: gbkText, encoding: TextEncodingKind.gbk);
      }
    }

    final gbkFallback = _tryGbk(bytes);
    if (gbkFallback != null) {
      return DecodedText(text: gbkFallback, encoding: TextEncodingKind.gbk);
    }

    // 5. 回退到 Latin-1 (单字节编码，不会失败)
    if (utf8Result.validLatin1) {
      return DecodedText(
        text: latin1.decode(bytes, allowInvalid: true),
        encoding: TextEncodingKind.latin1,
      );
    }

    return DecodedText(
      text: utf8Result.text,
      encoding: TextEncodingKind.utf8,
    );
  }

  /// 检测字节数据的编码并解码为字符串
  static String decodeWithAutoDetect(List<int> bytes) {
    return decodeWithInfo(bytes).text;
  }

  /// 判断是否为二进制文件（文本编辑器不应直接打开）
  static bool isBinary(List<int> bytes) {
    if (bytes.isEmpty) return false;

    // UTF-8 / UTF-16 BOM 视为文本
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return false;
    }
    if (bytes.length >= 2 &&
        ((bytes[0] == 0xFE && bytes[1] == 0xFF) ||
            (bytes[0] == 0xFF && bytes[1] == 0xFE))) {
      return false;
    }
    final utf16Kind = _detectUtf16WithoutBom(bytes);
    if (utf16Kind != null) {
      final text = _decodeUtf16(
        bytes,
        bigEndian: utf16Kind == TextEncodingKind.utf16be,
      );
      if (!_containsGarbledText(text)) return false;
    }

    final limit = bytes.length < 8192 ? bytes.length : 8192;
    for (int i = 0; i < limit; i++) {
      if (bytes[i] == 0) return true;
    }
    return false;
  }

  /// 按指定编码保存文本
  static List<int> encode(String text, TextEncodingKind kind) {
    switch (kind) {
      case TextEncodingKind.utf8:
        return utf8.encode(text);
      case TextEncodingKind.utf8Bom:
        return <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(text)];
      case TextEncodingKind.utf16le:
        return _encodeUtf16(text, bigEndian: false);
      case TextEncodingKind.utf16be:
        return _encodeUtf16(text, bigEndian: true);
      case TextEncodingKind.gbk:
        return gbk.encode(text);
      case TextEncodingKind.latin1:
        return latin1.encode(text);
    }
  }

  /// 获取编码显示名称
  static String label(TextEncodingKind kind) {
    switch (kind) {
      case TextEncodingKind.utf8:
        return 'UTF-8';
      case TextEncodingKind.utf8Bom:
        return 'UTF-8 BOM';
      case TextEncodingKind.utf16le:
        return 'UTF-16 LE';
      case TextEncodingKind.utf16be:
        return 'UTF-16 BE';
      case TextEncodingKind.gbk:
        return 'GBK';
      case TextEncodingKind.latin1:
        return 'Latin-1';
    }
  }

  /// 编码字符串为 GBK 字节
  static List<int> encodeGBK(String text) {
    return gbk.encode(text);
  }

  static String? _tryGbk(List<int> bytes) {
    try {
      final text = gbk.decode(bytes);
      if (!_containsGarbledText(text)) {
        return text;
      }
    } catch (_) {
      // GBK 解码失败
    }
    return null;
  }

  static String _decodeUtf16(List<int> bytes, {required bool bigEndian}) {
    final length = bytes.length ~/ 2;
    final units = List<int>.filled(length, 0);
    for (int i = 0; i < length; i++) {
      final b1 = bytes[i * 2];
      final b2 = bytes[i * 2 + 1];
      units[i] = bigEndian ? ((b1 << 8) | b2) : (b1 | (b2 << 8));
    }
    return String.fromCharCodes(units);
  }

  static List<int> _encodeUtf16(String text, {required bool bigEndian}) {
    final result = <int>[];
    if (bigEndian) {
      result.add(0xFE);
      result.add(0xFF);
    } else {
      result.add(0xFF);
      result.add(0xFE);
    }
    for (final unit in text.codeUnits) {
      if (bigEndian) {
        result.add((unit >> 8) & 0xFF);
        result.add(unit & 0xFF);
      } else {
        result.add(unit & 0xFF);
        result.add((unit >> 8) & 0xFF);
      }
    }
    return result;
  }

  static TextEncodingKind? _detectUtf16WithoutBom(List<int> bytes) {
    if (bytes.length < 4 || bytes.length.isOdd) return null;
    final sampleLength = bytes.length < 1024 ? bytes.length : 1024;
    int evenZero = 0;
    int oddZero = 0;
    int pairs = 0;
    for (int i = 0; i + 1 < sampleLength; i += 2) {
      if (bytes[i] == 0) evenZero++;
      if (bytes[i + 1] == 0) oddZero++;
      pairs++;
    }
    if (pairs < 2) return null;
    final evenRatio = evenZero / pairs;
    final oddRatio = oddZero / pairs;
    if (oddRatio > 0.4 && evenRatio < 0.05) {
      return TextEncodingKind.utf16le;
    }
    if (evenRatio > 0.4 && oddRatio < 0.05) {
      return TextEncodingKind.utf16be;
    }
    return null;
  }

  static _DecodeResult _tryDecodeUTF8(List<int> bytes) {
    try {
      final text = utf8.decode(bytes, allowMalformed: false);
      if (_containsGarbledText(text)) {
        return _DecodeResult(
          text: text,
          isValid: false,
          validLatin1: _isLatin1Friendly(bytes),
        );
      }
      return _DecodeResult(text: text, isValid: true, validLatin1: true);
    } catch (_) {
      return _DecodeResult(
        text: utf8.decode(bytes, allowMalformed: true),
        isValid: false,
        validLatin1: _isLatin1Friendly(bytes),
      );
    }
  }

  static bool _isLatin1Friendly(List<int> bytes) {
    // 全部字节都可由 Latin-1 表示；但若大量高位字节更像 GBK 已在前面尝试过
    return bytes.every((b) => b <= 0xFF);
  }

  static bool _hasChineseEncodingPattern(List<int> bytes) {
    int gbkPatternCount = 0;
    int totalDoubleByte = 0;
    final limit = bytes.length < 65536 ? bytes.length : 65536;

    for (int i = 0; i < limit - 1; i++) {
      final b1 = bytes[i];
      final b2 = bytes[i + 1];
      if (b1 >= 0x80) {
        totalDoubleByte++;
        if ((b1 >= 0xB0 && b1 <= 0xF7) &&
            ((b2 >= 0xA1 && b2 <= 0xFE) || (b2 >= 0x40 && b2 <= 0x7E))) {
          gbkPatternCount++;
        }
      }
    }

    if (totalDoubleByte > 10 &&
        gbkPatternCount > totalDoubleByte * 0.5) {
      return true;
    }
    return false;
  }

  static bool _containsGarbledText(String text) {
    final length = text.length;
    if (length == 0) return false;
    int replacementCount = 0;
    int controlCharCount = 0;
    for (int i = 0; i < length; i++) {
      final c = text.codeUnitAt(i);
      if (c == 0xFFFD) {
        replacementCount++;
      } else if (c < 32 && c != 9 && c != 10 && c != 13) {
        controlCharCount++;
      }
    }
    if (replacementCount > length * 0.01) return true;
    if (controlCharCount > length * 0.05) return true;
    return false;
  }
}

class _DecodeResult {
  final String text;
  final bool isValid;
  final bool validLatin1;

  _DecodeResult({
    required this.text,
    required this.isValid,
    required this.validLatin1,
  });
}

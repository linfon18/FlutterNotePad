import 'package:flutter/material.dart';

class LogHighlighter {
  static final RegExp _timestampPattern = RegExp(
    r'^\d{4}[-/]\d{2}[-/]\d{2}[\sT]\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:?\d{2})?',
  );

  static const List<String> _errorPatterns = [
    'error',
    'fatal',
    'critical',
    'exception',
    'failed',
  ];
  static const List<String> _warnPatterns = ['warn', 'warning'];
  static const List<String> _infoPatterns = ['info', 'information'];
  static const List<String> _debugPatterns = ['debug', 'trace'];

  static const TextStyle _darkTimestamp =
      TextStyle(color: Color(0xFF888888), fontFamily: 'Consolas');
  static const TextStyle _lightTimestamp =
      TextStyle(color: Color(0xFF666666), fontFamily: 'Consolas');
  static const TextStyle _darkNormal =
      TextStyle(color: Color(0xFFE6E1E5), fontFamily: 'Consolas');
  static const TextStyle _lightNormal =
      TextStyle(color: Color(0xFF1D1B20), fontFamily: 'Consolas');
  static const TextStyle _darkError =
      TextStyle(color: Color(0xFFFF6B6B), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _lightError =
      TextStyle(color: Color(0xFFD32F2F), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _darkWarn =
      TextStyle(color: Color(0xFFFFD93D), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _lightWarn =
      TextStyle(color: Color(0xFFF9A825), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _darkInfo =
      TextStyle(color: Color(0xFF6BCB77), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _lightInfo =
      TextStyle(color: Color(0xFF388E3C), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _darkDebug =
      TextStyle(color: Color(0xFF4D96FF), fontFamily: 'Consolas', fontWeight: FontWeight.w600);
  static const TextStyle _lightDebug =
      TextStyle(color: Color(0xFF1976D2), fontFamily: 'Consolas', fontWeight: FontWeight.w600);

  static List<TextSpan> highlight(String text, bool isDark) {
    if (text.isEmpty) return const [];
    final spans = <TextSpan>[];
    final lines = text.split('\n');
    final normalStyle = isDark ? _darkNormal : _lightNormal;
    final timestampStyle = isDark ? _darkTimestamp : _lightTimestamp;
    final errorStyle = isDark ? _darkError : _lightError;
    final warnStyle = isDark ? _darkWarn : _lightWarn;
    final infoStyle = isDark ? _darkInfo : _lightInfo;
    final debugStyle = isDark ? _darkDebug : _lightDebug;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.isNotEmpty) {
        final lowerLine = line.toLowerCase();
        TextStyle lineStyle = normalStyle;
        if (_containsAny(lowerLine, _errorPatterns)) {
          lineStyle = errorStyle;
        } else if (_containsAny(lowerLine, _warnPatterns)) {
          lineStyle = warnStyle;
        } else if (_containsAny(lowerLine, _infoPatterns)) {
          lineStyle = infoStyle;
        } else if (_containsAny(lowerLine, _debugPatterns)) {
          lineStyle = debugStyle;
        }

        final timestampMatch = _timestampPattern.firstMatch(line);
        if (timestampMatch != null) {
          spans.add(TextSpan(
            text: line.substring(0, timestampMatch.end),
            style: timestampStyle,
          ));
          if (timestampMatch.end < line.length) {
            spans.add(TextSpan(
              text: line.substring(timestampMatch.end),
              style: lineStyle,
            ));
          }
        } else {
          spans.add(TextSpan(text: line, style: lineStyle));
        }
      }
      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return spans;
  }

  static bool _containsAny(String source, List<String> patterns) {
    for (final pattern in patterns) {
      if (source.contains(pattern)) return true;
    }
    return false;
  }

  static bool isLogFile(String filename) {
    if (filename.isEmpty) return false;
    final name = filename.replaceAll('\\', '/').split('/').last.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : '';
    return ext == 'log' ||
        name.contains('.log.') ||
        name.contains('error') ||
        name.contains('debug');
  }
}

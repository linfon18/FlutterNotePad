import 'package:flutter/material.dart';

/// C# 语法高亮器（缓存样式 + 跨行注释/逐字字符串支持）
class CSharpHighlighter {
  static const Set<String> _keywords = {
    'abstract', 'as', 'base', 'bool', 'break', 'byte', 'case', 'catch',
    'char', 'checked', 'class', 'const', 'continue', 'decimal', 'default',
    'delegate', 'do', 'double', 'else', 'enum', 'event', 'explicit',
    'extern', 'false', 'finally', 'fixed', 'float', 'for', 'foreach',
    'goto', 'if', 'implicit', 'in', 'int', 'interface', 'internal',
    'is', 'lock', 'long', 'namespace', 'new', 'null', 'object',
    'operator', 'out', 'override', 'params', 'private', 'protected',
    'public', 'readonly', 'ref', 'return', 'sbyte', 'sealed', 'short',
    'sizeof', 'stackalloc', 'static', 'string', 'struct', 'switch',
    'this', 'throw', 'true', 'try', 'typeof', 'uint', 'ulong',
    'unchecked', 'unsafe', 'ushort', 'using', 'virtual', 'void',
    'volatile', 'while', 'async', 'await', 'var', 'dynamic',
    'add', 'alias', 'ascending', 'descending', 'from', 'get',
    'global', 'group', 'into', 'join', 'let', 'orderby', 'partial',
    'remove', 'select', 'set', 'value', 'where', 'yield',
  };

  static const Set<String> _types = {
    'object', 'string', 'bool', 'byte', 'sbyte', 'char', 'decimal',
    'double', 'float', 'int', 'uint', 'long', 'ulong', 'short',
    'ushort', 'void', 'DateTime', 'TimeSpan', 'Guid', 'Uri',
    'Task', 'Action', 'Func', 'IEnumerable', 'IList', 'List',
    'Dictionary', 'HashSet', 'Queue', 'Stack', 'Array',
    'Nullable', 'ValueTuple', 'Tuple', 'Exception',
    'StringBuilder', 'Stream', 'FileStream', 'MemoryStream',
    'BinaryReader', 'BinaryWriter', 'StreamReader', 'StreamWriter',
    'TextReader', 'TextWriter', 'Console', 'Math', 'Convert',
    'Enum', 'Delegate', 'MulticastDelegate',
  };

  static const Set<String> _preprocessor = {
    '#define', '#undef', '#if', '#elif', '#else', '#endif',
    '#warning', '#error', '#line', '#region', '#endregion',
    '#pragma', '#nullable',
  };

  static const TextStyle _keywordStyle =
      TextStyle(color: Color(0xFF569CD6), fontWeight: FontWeight.bold);
  static const TextStyle _typeStyle = TextStyle(color: Color(0xFF4EC9B0));
  static const TextStyle _stringStyle = TextStyle(color: Color(0xFFCE9178));
  static const TextStyle _commentStyle =
      TextStyle(color: Color(0xFF6A9955), fontStyle: FontStyle.italic);
  static const TextStyle _numberStyle = TextStyle(color: Color(0xFFB5CEA8));
  static const TextStyle _preprocessorStyle =
      TextStyle(color: Color(0xFF9B9B9B), fontWeight: FontWeight.bold);

  static const TextStyle _lightKeywordStyle =
      TextStyle(color: Color(0xFF0000FF), fontWeight: FontWeight.bold);
  static const TextStyle _lightTypeStyle = TextStyle(color: Color(0xFF267F99));
  static const TextStyle _lightStringStyle = TextStyle(color: Color(0xFFA31515));
  static const TextStyle _lightCommentStyle =
      TextStyle(color: Color(0xFF008000), fontStyle: FontStyle.italic);
  static const TextStyle _lightNumberStyle = TextStyle(color: Color(0xFF098658));
  static const TextStyle _lightPreprocessorStyle =
      TextStyle(color: Color(0xFF808080), fontWeight: FontWeight.bold);

  /// 检测文件是否为 C# 文件
  static bool isCSharpFile(String filePath) {
    final lower = filePath.toLowerCase();
    return lower.endsWith('.cs') || lower.endsWith('.csx');
  }

  /// 高亮 C# 代码
  static List<TextSpan> highlight(String text, bool isDark) {
    if (text.isEmpty) return const [];
    final spans = <TextSpan>[];
    final lines = text.split('\n');
    final state = _HighlightState();
    final palette = isDark ? _Palette.dark : _Palette.light;

    for (var i = 0; i < lines.length; i++) {
      _highlightLine(lines[i], palette, state, spans);
      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return spans;
  }

  static void _highlightLine(
    String line,
    _Palette palette,
    _HighlightState state,
    List<TextSpan> spans,
  ) {
    final length = line.length;
    int i = 0;

    // 跨行注释续接
    if (state.inBlockComment) {
      final endIndex = line.indexOf('*/');
      if (endIndex == -1) {
        spans.add(TextSpan(text: line, style: palette.comment));
        return;
      }
      spans.add(TextSpan(
        text: line.substring(0, endIndex + 2),
        style: palette.comment,
      ));
      i = endIndex + 2;
      state.inBlockComment = false;
    }

    // 跨行逐字字符串续接
    if (state.inVerbatimString) {
      int start = i;
      bool closed = false;
      while (i < length) {
        final code = line.codeUnitAt(i);
        if (code == 34) {
          if (i + 1 < length && line.codeUnitAt(i + 1) == 34) {
            i += 2;
            continue;
          }
          i++;
          closed = true;
          break;
        }
        i++;
      }
      spans.add(TextSpan(text: line.substring(start, i), style: palette.string));
      if (!closed) return;
      state.inVerbatimString = false;
    }

    bool seenToken = false;

    while (i < length) {
      final code = line.codeUnitAt(i);

      // 空白
      if (code == 32 || code == 9 || code == 13) {
        final start = i;
        i++;
        while (i < length) {
          final next = line.codeUnitAt(i);
          if (next != 32 && next != 9 && next != 13) break;
          i++;
        }
        spans.add(TextSpan(text: line.substring(start, i)));
        continue;
      }

      // 单行注释
      if (code == 47 && i + 1 < length && line.codeUnitAt(i + 1) == 47) {
        spans.add(TextSpan(text: line.substring(i), style: palette.comment));
        break;
      }

      // 多行注释开始
      if (code == 47 && i + 1 < length && line.codeUnitAt(i + 1) == 42) {
        final start = i;
        i += 2;
        final endIndex = line.indexOf('*/', i);
        if (endIndex == -1) {
          spans.add(TextSpan(text: line.substring(start), style: palette.comment));
          state.inBlockComment = true;
          break;
        }
        i = endIndex + 2;
        spans.add(TextSpan(text: line.substring(start, i), style: palette.comment));
        continue;
      }

      // 逐字字符串 @"..." 以及 $@"..." / @$"..."
      final isVerbatimPrefix = code == 64 &&
          i + 1 < length &&
          line.codeUnitAt(i + 1) == 34;
      final isInterpolatedVerbatim = i + 2 < length &&
          ((code == 36 &&
                  line.codeUnitAt(i + 1) == 64 &&
                  line.codeUnitAt(i + 2) == 34) ||
              (code == 64 &&
                  line.codeUnitAt(i + 1) == 36 &&
                  line.codeUnitAt(i + 2) == 34));
      if (isVerbatimPrefix || isInterpolatedVerbatim) {
        final start = i;
        i = isInterpolatedVerbatim ? i + 3 : i + 2;
        bool closed = false;
        while (i < length) {
          final c = line.codeUnitAt(i);
          if (c == 34) {
            if (i + 1 < length && line.codeUnitAt(i + 1) == 34) {
              i += 2;
              continue;
            }
            i++;
            closed = true;
            break;
          }
          i++;
        }
        spans.add(TextSpan(text: line.substring(start, i), style: palette.string));
        if (!closed) {
          state.inVerbatimString = true;
          return;
        }
        continue;
      }

      // 插值字符串 $"..."
      if (code == 36 && i + 1 < length && line.codeUnitAt(i + 1) == 34) {
        final start = i;
        i += 2;
        int braceDepth = 0;
        while (i < length) {
          final c = line.codeUnitAt(i);
          if (c == 34 && braceDepth == 0) {
            i++;
            break;
          } else if (c == 123) {
            braceDepth++;
            i++;
          } else if (c == 125) {
            if (braceDepth > 0) braceDepth--;
            i++;
          } else if (c == 92 && i + 1 < length) {
            i += 2;
          } else {
            i++;
          }
        }
        spans.add(TextSpan(text: line.substring(start, i), style: palette.string));
        continue;
      }

      // 普通字符串
      if (code == 34) {
        final start = i;
        i++;
        while (i < length) {
          final c = line.codeUnitAt(i);
          if (c == 92 && i + 1 < length) {
            i += 2;
          } else if (c == 34) {
            i++;
            break;
          } else {
            i++;
          }
        }
        spans.add(TextSpan(text: line.substring(start, i), style: palette.string));
        continue;
      }

      // 字符字面量
      if (code == 39) {
        final start = i;
        i++;
        while (i < length) {
          final c = line.codeUnitAt(i);
          if (c == 92 && i + 1 < length) {
            i += 2;
          } else if (c == 39) {
            i++;
            break;
          } else {
            i++;
          }
        }
        spans.add(TextSpan(text: line.substring(start, i), style: palette.string));
        continue;
      }

      // 预处理指令（仅行首）
      if (code == 35 && !seenToken) {
        final start = i;
        i++;
        while (i < length) {
          final c = line.codeUnitAt(i);
          if (c == 32 || c == 9 || c == 13) break;
          i++;
        }
        final directive = line.substring(start, i);
        final isPreprocessor =
            _preprocessor.any((p) => directive == p || directive.startsWith('$p '));
        spans.add(TextSpan(
          text: directive,
          style: isPreprocessor ? palette.preprocessor : null,
        ));
        seenToken = true;
        continue;
      }

      // 数字
      if (_isDigitCode(code) ||
          (code == 46 &&
              i + 1 < length &&
              _isDigitCode(line.codeUnitAt(i + 1)))) {
        final start = i;
        bool hasDot = code == 46;
        i++;
        while (i < length) {
          final c = line.codeUnitAt(i);
          if (_isDigitCode(c)) {
            i++;
          } else if (c == 46) {
            if (hasDot) break;
            hasDot = true;
            i++;
          } else if (c == 102 ||
              c == 70 ||
              c == 100 ||
              c == 68 ||
              c == 109 ||
              c == 77 ||
              c == 108 ||
              c == 76 ||
              c == 117 ||
              c == 85) {
            i++;
          } else {
            break;
          }
        }
        spans.add(TextSpan(text: line.substring(start, i), style: palette.number));
        seenToken = true;
        continue;
      }

      // 标识符或关键字
      if (_isIdentifierStartCode(code)) {
        final start = i;
        i++;
        while (i < length && _isIdentifierPartCode(line.codeUnitAt(i))) {
          i++;
        }
        final word = line.substring(start, i);
        TextStyle? style;
        if (_keywords.contains(word)) {
          style = palette.keyword;
        } else if (_types.contains(word)) {
          style = palette.type;
        }
        spans.add(TextSpan(text: word, style: style));
        seenToken = true;
        continue;
      }

      // 普通操作符/标点，连续分组以减少 TextSpan 数量
      final start = i;
      i++;
      while (i < length) {
        final c = line.codeUnitAt(i);
        if (_isWhitespaceCode(c) ||
            _isIdentifierStartCode(c) ||
            _isDigitCode(c) ||
            c == 34 ||
            c == 39 ||
            c == 35 ||
            c == 36 ||
            c == 64 ||
            c == 47) {
          break;
        }
        i++;
      }
      spans.add(TextSpan(text: line.substring(start, i)));
      seenToken = true;
    }
  }

  static bool _isWhitespaceCode(int code) => code == 32 || code == 9 || code == 13;
  static bool _isDigitCode(int code) => code >= 48 && code <= 57;
  static bool _isIdentifierStartCode(int code) =>
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      code == 95;
  static bool _isIdentifierPartCode(int code) =>
      _isIdentifierStartCode(code) || _isDigitCode(code);
}

class _HighlightState {
  bool inBlockComment = false;
  bool inVerbatimString = false;
}

class _Palette {
  final TextStyle keyword;
  final TextStyle type;
  final TextStyle string;
  final TextStyle comment;
  final TextStyle number;
  final TextStyle preprocessor;

  const _Palette({
    required this.keyword,
    required this.type,
    required this.string,
    required this.comment,
    required this.number,
    required this.preprocessor,
  });

  static const _Palette dark = _Palette(
    keyword: CSharpHighlighter._keywordStyle,
    type: CSharpHighlighter._typeStyle,
    string: CSharpHighlighter._stringStyle,
    comment: CSharpHighlighter._commentStyle,
    number: CSharpHighlighter._numberStyle,
    preprocessor: CSharpHighlighter._preprocessorStyle,
  );

  static const _Palette light = _Palette(
    keyword: CSharpHighlighter._lightKeywordStyle,
    type: CSharpHighlighter._lightTypeStyle,
    string: CSharpHighlighter._lightStringStyle,
    comment: CSharpHighlighter._lightCommentStyle,
    number: CSharpHighlighter._lightNumberStyle,
    preprocessor: CSharpHighlighter._lightPreprocessorStyle,
  );
}

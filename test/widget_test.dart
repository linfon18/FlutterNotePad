import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_notepad/encoding_detector.dart';
import 'package:flutter_notepad/json_formatter.dart';
import 'package:flutter_notepad/log_highlighter.dart';
import 'package:flutter_notepad/markdown_preview.dart';
import 'package:flutter_notepad/notepad_app.dart';
import 'package:flutter_notepad/notepad_home.dart';
import 'package:flutter_notepad/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EncodingDetector', () {
    test('decodes UTF-8 text', () {
      expect(EncodingDetector.decodeWithAutoDetect([0xE4, 0xB8, 0xAD, 0xE6, 0x96, 0x87]), '中文');
    });

    test('decodes GBK text', () {
      final bytes = EncodingDetector.encodeGBK('中文测试');
      expect(EncodingDetector.decodeWithAutoDetect(bytes), '中文测试');
    });

    test('decodes UTF-8 BOM text', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...'hello'.codeUnits];
      expect(EncodingDetector.decodeWithAutoDetect(bytes), 'hello');
    });

    test('handles empty input', () {
      expect(EncodingDetector.decodeWithAutoDetect([]), '');
    });
  });

  group('JsonFormatter', () {
    test('formats and minifies JSON', () {
      const source = '{"a":1,"b":[2,3]}';
      final formatted = JsonFormatter.format(source);
      expect(formatted.contains('\n'), isTrue);
      expect(JsonFormatter.minify(formatted), source);
    });

    test('validates JSON', () {
      expect(JsonFormatter.validate('{"a": 1}'), isNull);
      expect(JsonFormatter.validate('{bad'), isNotNull);
      expect(JsonFormatter.validate('  '), isNotNull);
    });

    test('generates Dart class', () {
      final code = JsonFormatter.generateDartClass('{"name":"test","age":18}', 'User');
      expect(code, contains('class User'));
      expect(code, contains('String name;'));
      expect(code, contains('int age;'));
    });
  });

  group('LogHighlighter', () {
    test('detects log files without false positives', () {
      expect(LogHighlighter.isLogFile('app.log'), isTrue);
      expect(LogHighlighter.isLogFile('/tmp/run.log'), isTrue);
      expect(LogHighlighter.isLogFile('error_2025.txt'), isTrue);
      expect(LogHighlighter.isLogFile('catalog.txt'), isFalse);
      expect(LogHighlighter.isLogFile(''), isFalse);
    });
  });

  group('EditorStats', () {
    test('counts characters, words and lines', () {
      final stats = EditorStats.fromText('hello world\n第二行');
      expect(stats.characters, 15);
      expect(stats.words, 3);
      expect(stats.lines, 2);
    });

    test('empty text has one line', () {
      final stats = EditorStats.fromText('');
      expect(stats.characters, 0);
      expect(stats.words, 0);
      expect(stats.lines, 1);
    });
  });

  group('Settings', () {
    test('effective dark mode respects manual setting', () {
      final settings = AppSettings(useSystemTheme: false, isDarkMode: true);
      expect(settings.effectiveDarkMode, isTrue);
      settings.isDarkMode = false;
      expect(settings.effectiveDarkMode, isFalse);
    });

    test('serializes editor settings with defaults', () {
      final settings = AppSettings.fromJson({'isDarkMode': false});
      expect(settings.editorFontSize, 15.0);
      expect(settings.syncMarkdownScroll, isTrue);
      expect(settings.useSystemTheme, isFalse);
    });
  });

  testWidgets('MarkdownPreview renders markdown content', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownPreview(
            data: '# Title\n\nHello **world**',
            isDark: true,
            accentColor: Colors.purple,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MarkdownPreview), findsOneWidget);
    expect(find.textContaining('Title', findRichText: true), findsWidgets);
  });

  testWidgets('NotePad app renders editor and updates status on typing', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService().init();

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const NotePadApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('就绪'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hello world');
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('已修改'), findsOneWidget);
    expect(find.textContaining('11 字符'), findsOneWidget);
    expect(find.textContaining('2 词'), findsOneWidget);
  });
}

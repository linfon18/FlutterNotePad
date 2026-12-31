import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_notepad/csharp_highlighter.dart';
import 'package:flutter_notepad/encoding_detector.dart';
import 'package:flutter_notepad/history_dialog.dart';
import 'package:flutter_notepad/history_service.dart';
import 'package:flutter_notepad/json_formatter.dart';
import 'package:flutter_notepad/liquid_glass.dart';
import 'package:flutter_notepad/log_highlighter.dart';
import 'package:flutter_notepad/markdown_preview.dart';
import 'package:flutter_notepad/notepad_app.dart';
import 'package:flutter_notepad/notepad_home.dart';
import 'package:flutter_notepad/search_dialog.dart';
import 'package:flutter_notepad/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService().init();
  });

  group('EncodingDetector', () {
    test('decodes UTF-8 text', () {
      expect(
        EncodingDetector.decodeWithAutoDetect(
            [0xE4, 0xB8, 0xAD, 0xE6, 0x96, 0x87]),
        '中文',
      );
    });

    test('decodes GBK text and reports encoding', () {
      final bytes = EncodingDetector.encode('中文测试', TextEncodingKind.gbk);
      final decoded = EncodingDetector.decodeWithInfo(bytes);
      expect(decoded.text, '中文测试');
      expect(decoded.encoding, TextEncodingKind.gbk);
    });

    test('decodes UTF-8 BOM text', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...'hello'.codeUnits];
      final decoded = EncodingDetector.decodeWithInfo(bytes);
      expect(decoded.text, 'hello');
      expect(decoded.encoding, TextEncodingKind.utf8Bom);
    });

    test('round-trips UTF-16 LE and BE', () {
      final le = EncodingDetector.encode('Hello 中文', TextEncodingKind.utf16le);
      final leDecoded = EncodingDetector.decodeWithInfo(le);
      expect(leDecoded.text, 'Hello 中文');
      expect(leDecoded.encoding, TextEncodingKind.utf16le);

      final be = EncodingDetector.encode('Hello 中文', TextEncodingKind.utf16be);
      final beDecoded = EncodingDetector.decodeWithInfo(be);
      expect(beDecoded.text, 'Hello 中文');
      expect(beDecoded.encoding, TextEncodingKind.utf16be);
    });

    test('detects UTF-16 without BOM', () {
      final bytes = [0x00, 0x48, 0x00, 0x69]; // "Hi" in UTF-16 BE
      final decoded = EncodingDetector.decodeWithInfo(bytes);
      expect(decoded.text, 'Hi');
      expect(decoded.encoding, TextEncodingKind.utf16be);
    });

    test('detects binary files', () {
      expect(EncodingDetector.isBinary([0x00, 0x01, 0x02, 0x03]), isTrue);
      expect(EncodingDetector.isBinary([0x48, 0x65, 0x6C, 0x6C, 0x6F]), isFalse);
      expect(
        EncodingDetector.isBinary(
            EncodingDetector.encode('Hi', TextEncodingKind.utf16le)),
        isFalse,
      );
    });

    test('handles empty input', () {
      expect(EncodingDetector.decodeWithAutoDetect([]), '');
    });

    test('encoding labels', () {
      expect(EncodingDetector.label(TextEncodingKind.utf8), 'UTF-8');
      expect(EncodingDetector.label(TextEncodingKind.gbk), 'GBK');
      expect(EncodingDetector.label(TextEncodingKind.utf16be), 'UTF-16 BE');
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

    test('generates valid Dart class', () {
      final code =
          JsonFormatter.generateDartClass('{"name":"test","age":18}', 'User');
      expect(code, contains('class User'));
      expect(code, contains('String? name;'));
      expect(code, contains('int? age;'));
      expect(code, contains("data['name'] = name;"));
      expect(code, contains("json['name'] as String?"));
    });

    test('sanitizes Dart identifiers and escapes keys', () {
      final code = JsonFormatter.generateDartClass(
        '{"class":"x","user-name":"y","123":1,"it\'s":"v"}',
        '123 bad',
      );
      expect(code, contains('class Class123bad'));
      expect(code, contains('String? classField;'));
      expect(code, contains('String? userName;'));
      expect(code, contains('int? _123;'));
      expect(code, contains(r"json['it\'s']"));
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

    test('highlight preserves all text', () {
      const source = '2025-01-01 12:00:00 INFO start\nERROR failed\nplain';
      final spans = LogHighlighter.highlight(source, true);
      expect(spans.map((s) => s.text ?? '').join(), source);
    });
  });

  group('CSharpHighlighter', () {
    test('supports multiline comments and verbatim strings', () {
      const source = '/* start\nmiddle\nend */ int x = 1;\n'
          'var s = @"line1\nline2";\n// comment\nint y = 2;';
      final spans = CSharpHighlighter.highlight(source, true);
      expect(spans.map((s) => s.text ?? '').join(), source);
    });

    test('detects cs and csx files', () {
      expect(CSharpHighlighter.isCSharpFile('Program.cs'), isTrue);
      expect(CSharpHighlighter.isCSharpFile('Script.csx'), isTrue);
      expect(CSharpHighlighter.isCSharpFile('Program.txt'), isFalse);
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
      expect(settings.liquidGlassEnabled, isFalse);
      expect(settings.liteMode, isFalse);
      expect(settings.autoSaveEnabled, isTrue);
      expect(settings.autoSaveIntervalSeconds, 30);
      expect(settings.recentFiles, isEmpty);
    });

    test('serializes liquid glass and recent files', () {
      final settings = AppSettings.fromJson({
        'liquidGlassEnabled': true,
        'recentFiles': ['/tmp/a.txt', '/tmp/b.txt'],
      });
      expect(settings.liquidGlassEnabled, isTrue);
      expect(settings.recentFiles, ['/tmp/a.txt', '/tmp/b.txt']);
      final json = settings.toJson();
      expect(json['liquidGlassEnabled'], isTrue);
      expect(json['recentFiles'], ['/tmp/a.txt', '/tmp/b.txt']);
    });

    test('serializes lite mode setting', () {
      final parsed = AppSettings.fromJson({'liteMode': true});
      expect(parsed.liteMode, isTrue);
      expect(parsed.toJson()['liteMode'], isTrue);

      final service = SettingsService();
      service.setLiteMode(true);
      expect(service.settings.liteMode, isTrue);
      service.setLiteMode(false);
      expect(service.settings.liteMode, isFalse);
    });

    test('coalesces rapid saves and persists the latest value', () async {
      final service = SettingsService();
      service.setLiteMode(true);
      service.setLiteMode(false);
      service.setLiteMode(true);
      expect(service.settings.liteMode, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('app_settings');
      expect(raw, isNotNull);
      final saved = jsonDecode(raw!) as Map<String, dynamic>;
      expect(saved['liteMode'], isTrue);
      service.setLiteMode(false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });

    test('serializes auto save settings and clamps interval', () {
      final defaults = AppSettings.fromJson({});
      expect(defaults.autoSaveEnabled, isTrue);
      expect(defaults.autoSaveIntervalSeconds, 30);

      final parsed = AppSettings.fromJson({
        'autoSaveEnabled': false,
        'autoSaveIntervalSeconds': 1,
      });
      expect(parsed.autoSaveEnabled, isFalse);
      expect(parsed.autoSaveIntervalSeconds, 5);
      final json = parsed.toJson();
      expect(json['autoSaveEnabled'], isFalse);
      expect(json['autoSaveIntervalSeconds'], 5);

      final service = SettingsService();
      service.setAutoSaveIntervalSeconds(99999);
      expect(service.settings.autoSaveIntervalSeconds, 3600);
      service.setAutoSaveIntervalSeconds(30);
      service.setAutoSaveEnabled(true);
      expect(service.settings.autoSaveEnabled, isTrue);
    });

    test('recent files dedupe, limit and clear', () {
      final service = SettingsService();
      service.clearRecentFiles();
      for (int i = 0; i < 12; i++) {
        service.addRecentFile('/tmp/file$i.txt');
      }
      expect(service.settings.recentFiles.length, 10);
      expect(service.settings.recentFiles.first, '/tmp/file11.txt');
      service.addRecentFile('/tmp/file5.txt');
      expect(service.settings.recentFiles.first, '/tmp/file5.txt');
      expect(
        service.settings.recentFiles.where((p) => p == '/tmp/file5.txt').length,
        1,
      );
      service.removeRecentFile('/tmp/file5.txt');
      expect(service.settings.recentFiles.contains('/tmp/file5.txt'), isFalse);
      service.clearRecentFiles();
      expect(service.settings.recentFiles, isEmpty);
    });
  });

  group('HistoryService', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('notepad_history_test');
      HistoryService().resetForTesting(rootDirectory: tempDir);
    });

    tearDown(() async {
      HistoryService().resetForTesting();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('saves, dedupes, lists, reads and clears snapshots', () async {
      final service = HistoryService();
      expect(await service.addSnapshot('/tmp/a.txt', 'first version'), isTrue);
      expect(await service.addSnapshot('/tmp/a.txt', 'first version'), isFalse);
      expect(await service.addSnapshot('/tmp/a.txt', 'second version'), isTrue);
      final entries = await service.listSnapshots('/tmp/a.txt');
      expect(entries.length, 2);
      expect(entries.first.preview, contains('second version'));
      expect(
        await service.readSnapshot('/tmp/a.txt', entries.first.id),
        'second version',
      );
      await service.deleteSnapshot('/tmp/a.txt', entries.first.id);
      expect((await service.listSnapshots('/tmp/a.txt')).length, 1);
      await service.clearSnapshots('/tmp/a.txt');
      expect(await service.listSnapshots('/tmp/a.txt'), isEmpty);
    });

    test('skips empty and oversized snapshots', () async {
      final service = HistoryService();
      expect(await service.addSnapshot('/tmp/empty.txt', ''), isFalse);
      final huge = 'a' * (HistoryService.maxSnapshotBytes + 1);
      expect(await service.addSnapshot('/tmp/huge.txt', huge), isFalse);
    });

    test('prunes old snapshots to the max limit', () async {
      final service = HistoryService();
      for (int i = 0; i < HistoryService.maxEntriesPerDocument + 3; i++) {
        await service.addSnapshot('/tmp/prune.txt', 'version $i');
      }
      final entries = await service.listSnapshots('/tmp/prune.txt');
      expect(entries.length, HistoryService.maxEntriesPerDocument);
      expect(entries.first.preview, contains('version 42'));
    });
  });

  testWidgets('HistoryDialog lists snapshots and restores a version',
      (tester) async {
    HistoryService().resetForTesting(memory: true);
    addTearDown(() => HistoryService().resetForTesting());
    await HistoryService().addSnapshot('/tmp/demo.txt', 'old content');
    String? restored;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryDialog(
            documentKey: '/tmp/demo.txt',
            documentLabel: 'demo.txt',
            currentTextProvider: () => 'new content',
            onRestore: (content) async {
              restored = content;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('历史修改'), findsOneWidget);
    expect(find.textContaining('old content'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.restore));
    await tester.pumpAndSettle();
    expect(restored, 'old content');
  });

  testWidgets('JsonHighlightWidget renders formatted and invalid JSON',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: JsonHighlightWidget(jsonText: '{"a":1}', isDark: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(JsonHighlightWidget), findsOneWidget);
    expect(find.textContaining('"a"', findRichText: true), findsWidgets);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: JsonHighlightWidget(jsonText: '{invalid', isDark: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('{invalid'), findsOneWidget);
  });

  group('LiquidGlass', () {
    testWidgets('only uses BackdropFilter when enabled', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassPanel(
              enabled: false,
              color: Colors.black,
              borderRadius: BorderRadius.all(Radius.circular(12)),
              child: Text('panel'),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('panel'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassPanel(
              enabled: true,
              color: Colors.black,
              borderRadius: BorderRadius.all(Radius.circular(12)),
              child: Text('panel'),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('panel'), findsOneWidget);
    });

    testWidgets('hover sheen animates and settles', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 180,
                child: GlassPanel(
                  enabled: true,
                  color: Colors.black,
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                  child: Center(child: Text('glass')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final gesture =
          await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.byType(GlassPanel)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('lite mode skips BackdropFilter and gradients only',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassPanel(
              enabled: true,
              liteMode: true,
              color: Colors.black,
              borderRadius: BorderRadius.all(Radius.circular(12)),
              child: Text('panel'),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('panel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('groups backdrop filters when inside BackdropGroup',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BackdropGroup(
              child: Column(
                children: const [
                  GlassPanel(
                    enabled: true,
                    color: Colors.black,
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    child: Text('a'),
                  ),
                  GlassPanel(
                    enabled: true,
                    color: Colors.black,
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    child: Text('b'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropGroup), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('MarkdownPreview', () {
    testWidgets('renders GFM tables, task lists and strikethrough',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MarkdownPreview(
              data: '# Title\n\n- [x] Done\n\n~~old~~\n\n'
                  '| A | B |\n| --- | --- |\n| 1 | 2 |',
              isDark: true,
              accentColor: Colors.purple,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownPreview), findsOneWidget);
      expect(find.textContaining('Title', findRichText: true), findsWidgets);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
    });

    testWidgets('handles missing local image gracefully', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MarkdownPreview(
              data: '![missing](not-exists.png)',
              isDark: false,
              accentColor: Colors.blue,
              baseDirectory: '/tmp/notepad-missing-dir',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownPreview), findsOneWidget);
    });
  });

  testWidgets('SearchDialog supports replace all', (tester) async {
    final controller = TextEditingController(text: 'foo bar foo');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchDialog(textController: controller),
        ),
      ),
    );
    await tester.pump();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), 'foo');
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.enterText(fields.at(1), 'baz');
    await tester.pump();
    await tester.tap(find.text('全部替换'));
    await tester.pump();
    expect(controller.text, 'baz bar baz');
  });

  testWidgets('NotePad app renders editor and updates status on typing',
      (tester) async {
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
    expect(find.textContaining('UTF-8'), findsOneWidget);
  });

  testWidgets('NotePad app renders correctly with liquid glass enabled',
      (tester) async {
    SettingsService().setLiquidGlassEnabled(true);
    addTearDown(() => SettingsService().setLiquidGlassEnabled(false));

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const NotePadApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    final hasBlurFallback = find.byType(BackdropFilter).evaluate().isNotEmpty;
    final hasShaderBackdrop =
        find.byKey(const ValueKey('glassBackdropShader')).evaluate().isNotEmpty;
    expect(
      hasBlurFallback || hasShaderBackdrop,
      isTrue,
      reason: '启用液态玻璃后应使用折射着色器或模糊玻璃回退',
    );
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'glass test');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('已修改'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lite mode disables backdrop filters even when glass is enabled',
      (tester) async {
    final service = SettingsService();
    service.setLiquidGlassEnabled(true);
    service.setLiteMode(true);
    addTearDown(() {
      service.setLiteMode(false);
      service.setLiquidGlassEnabled(false);
    });

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const NotePadApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(BackdropGroup), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('轻量'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}

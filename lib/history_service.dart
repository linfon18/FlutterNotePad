import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 历史版本元数据（内容按需读取，避免列表占用大量内存）
class HistoryEntry {
  final String id;
  final DateTime time;
  final int bytes;
  final String preview;

  const HistoryEntry({
    required this.id,
    required this.time,
    required this.bytes,
    required this.preview,
  });
}

class _MemorySnapshot {
  final String id;
  final DateTime time;
  final int bytes;
  final String content;

  const _MemorySnapshot({
    required this.id,
    required this.time,
    required this.bytes,
    required this.content,
  });
}

String _fnvHashHex(List<int> bytes) {
  int hash = 0x811c9dc5;
  for (final byte in bytes) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// 大文本快照编码与哈希放到后台 isolate，避免自动保存时阻塞动画帧
List<Object> _encodeAndHashSnapshot(String content) {
  final bytes = utf8.encode(content);
  return [_fnvHashHex(bytes), bytes];
}

/// 本地历史版本服务：
/// - 桌面/移动端按文档存储在应用支持目录的 history 子目录，Web 端使用内存快照
/// - 相同内容自动去重，每个文档最多保留 [maxEntriesPerDocument] 个版本
/// - 仅保存文本内容，单个快照超过 [maxSnapshotBytes] 时跳过
class HistoryService {
  static const int maxEntriesPerDocument = 40;
  static const int maxSnapshotBytes = 5 * 1024 * 1024;
  static const int _isolateThreshold = 256 * 1024;
  static const int _previewLength = 120;
  static const int _previewReadBytes = 360;

  static final HistoryService _instance = HistoryService._internal();
  factory HistoryService() => _instance;
  HistoryService._internal();

  static Directory? _debugRootOverride;

  Future<Directory>? _rootFuture;
  final Map<String, List<_MemorySnapshot>> _memory = {};
  bool _memoryOverride = false;

  bool get _isMemory => kIsWeb || _memoryOverride;

  @visibleForTesting
  void resetForTesting({Directory? rootDirectory, bool memory = false}) {
    _debugRootOverride = rootDirectory;
    _memoryOverride = memory;
    _rootFuture = null;
    _memory.clear();
  }

  Future<Directory> _root() async {
    final cached = _rootFuture;
    if (cached != null) return cached;
    final future = _ensureRoot();
    _rootFuture = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_rootFuture, future)) _rootFuture = null;
      rethrow;
    }
  }

  Future<Directory> _ensureRoot() async {
    final base = _debugRootOverride ?? await getApplicationSupportDirectory();
    final dir = Directory(_join(base.path, 'history'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _join(String a, String b) {
    if (a.endsWith('/') || a.endsWith('\\')) return '$a$b';
    return '$a${Platform.pathSeparator}$b';
  }

  String _docDirName(String documentKey) {
    int hash = 0x811c9dc5;
    for (final byte in utf8.encode(documentKey)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  Future<Directory> _documentDir(String documentKey, {bool create = true}) async {
    final root = await _root();
    final dir = Directory(_join(root.path, _docDirName(documentKey)));
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _fileName(File file) {
    return file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : '';
  }

  int _entryMillis(File file) {
    final name = _fileName(file);
    final index = name.indexOf('_');
    if (index <= 0) return 0;
    return int.tryParse(name.substring(0, index)) ?? 0;
  }

  String _entryHash(File file) {
    final name = _fileName(file);
    final start = name.indexOf('_');
    final end = name.lastIndexOf('.');
    if (start < 0 || end <= start) return '';
    return name.substring(start + 1, end);
  }

  Future<List<File>> _listFiles(Directory dir) async {
    if (!await dir.exists()) return const [];
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.txt')) {
        files.add(entity);
      }
    }
    files.sort((a, b) {
      final byTime = _entryMillis(b).compareTo(_entryMillis(a));
      if (byTime != 0) return byTime;
      return _fileName(b).compareTo(_fileName(a));
    });
    return files;
  }

  String _preview(String content) {
    final trimmed = content.replaceAll('\r\n', '\n').trim();
    if (trimmed.isEmpty) return '(空内容)';
    final singleLine = trimmed.replaceAll('\n', ' ⏎ ');
    if (singleLine.length <= _previewLength) return singleLine;
    return '${singleLine.substring(0, _previewLength)}…';
  }

  Future<String> _readPreview(File file) async {
    try {
      final raf = await file.open();
      try {
        final bytes = await raf.read(_previewReadBytes);
        return _preview(utf8.decode(bytes, allowMalformed: true));
      } finally {
        await raf.close();
      }
    } catch (_) {
      return '';
    }
  }

  Future<List<HistoryEntry>> listSnapshots(String documentKey) async {
    if (_isMemory) {
      final list = _memory[documentKey];
      if (list == null || list.isEmpty) return const [];
      return list
          .map((s) => HistoryEntry(
                id: s.id,
                time: s.time,
                bytes: s.bytes,
                preview: _preview(s.content),
              ))
          .toList();
    }
    try {
      final dir = await _documentDir(documentKey, create: false);
      final files = await _listFiles(dir);
      final entries = <HistoryEntry>[];
      for (final file in files) {
        final millis = _entryMillis(file);
        entries.add(HistoryEntry(
          id: _fileName(file),
          time: DateTime.fromMillisecondsSinceEpoch(millis),
          bytes: await file.length(),
          preview: await _readPreview(file),
        ));
      }
      return entries;
    } catch (e) {
      debugPrint('读取历史快照失败: $e');
      return const [];
    }
  }

  Future<bool> addSnapshot(String documentKey, String content) async {
    if (content.isEmpty) return false;
    // UTF-8 字节数不小于字符串长度，可先快速拒绝明显超限的内容
    if (content.length > maxSnapshotBytes) return false;
    final String hash;
    final List<int> bytes;
    if (content.length > _isolateThreshold) {
      final result = await compute(_encodeAndHashSnapshot, content);
      hash = result[0] as String;
      bytes = result[1] as List<int>;
    } else {
      bytes = utf8.encode(content);
      hash = _fnvHashHex(bytes);
    }
    if (bytes.length > maxSnapshotBytes) return false;
    final now = DateTime.now();

    if (_isMemory) {
      final list = _memory.putIfAbsent(documentKey, () => []);
      if (list.isNotEmpty && list.first.content == content) return false;
      list.insert(
        0,
        _MemorySnapshot(
          id: '${now.millisecondsSinceEpoch}_$hash.txt',
          time: now,
          bytes: bytes.length,
          content: content,
        ),
      );
      if (list.length > maxEntriesPerDocument) {
        list.removeRange(maxEntriesPerDocument, list.length);
      }
      return true;
    }

    try {
      final dir = await _documentDir(documentKey);
      final existing = await _listFiles(dir);
      if (existing.isNotEmpty && _entryHash(existing.first) == hash) {
        return false;
      }
      var millis = now.millisecondsSinceEpoch;
      while (await File(_join(dir.path, '${millis}_$hash.txt')).exists()) {
        millis++;
      }
      final file = File(_join(dir.path, '${millis}_$hash.txt'));
      await file.writeAsBytes(bytes, flush: true);
      final updated = await _listFiles(dir);
      if (updated.length > maxEntriesPerDocument) {
        for (int i = maxEntriesPerDocument; i < updated.length; i++) {
          try {
            await updated[i].delete();
          } catch (_) {}
        }
      }
      return true;
    } catch (e) {
      debugPrint('保存历史快照失败: $e');
      return false;
    }
  }

  Future<String?> readSnapshot(String documentKey, String id) async {
    if (_isMemory) {
      final list = _memory[documentKey];
      if (list == null) return null;
      for (final snapshot in list) {
        if (snapshot.id == id) return snapshot.content;
      }
      return null;
    }
    if (id.contains('/') || id.contains('\\') || id.contains('..')) return null;
    try {
      final dir = await _documentDir(documentKey, create: false);
      final file = File(_join(dir.path, id));
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (e) {
      debugPrint('读取历史内容失败: $e');
      return null;
    }
  }

  Future<void> deleteSnapshot(String documentKey, String id) async {
    if (_isMemory) {
      _memory[documentKey]?.removeWhere((s) => s.id == id);
      return;
    }
    if (id.contains('/') || id.contains('\\') || id.contains('..')) return;
    try {
      final dir = await _documentDir(documentKey, create: false);
      final file = File(_join(dir.path, id));
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('删除历史快照失败: $e');
    }
  }

  Future<void> clearSnapshots(String documentKey) async {
    if (_isMemory) {
      _memory.remove(documentKey);
      return;
    }
    try {
      final dir = await _documentDir(documentKey, create: false);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      debugPrint('清空历史快照失败: $e');
    }
  }
}

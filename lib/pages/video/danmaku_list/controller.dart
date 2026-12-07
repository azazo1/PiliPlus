import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:flutter/foundation.dart';

class DanmakuListEntry {
  DanmakuListEntry(this.element, String? ownMidHash)
    : isSelf = ownMidHash != null && element.midHash == ownMidHash,
      extra = VideoDanmaku(
        id: element.id.toInt(),
        mid: element.midHash,
        like: element.likeCount.toInt(),
      );

  final DanmakuElem element;
  final bool isSelf;
  final VideoDanmaku extra;

  bool matchesFilter(RuleFilter rules, Set<int> blockTypes, int minWeight) {
    final type = switch (element.mode) {
      1 || 2 || 3 || 6 => 2,
      final mode => mode,
    };
    // 屏蔽彩色只影响画面颜色, 不应从列表删除这一条弹幕.
    return element.weight >= minWeight &&
        !blockTypes.contains(type) &&
        (isSelf || !rules.remove(element));
  }
}

class DanmakuListController extends ChangeNotifier {
  DanmakuListController({
    required this.segmentCount,
    required this.loadSegment,
    this.ownMidHash,
  });

  static int countSegments(int durationMs) =>
      durationMs <= 0 ? 0 : (durationMs + 360000 - 1) ~/ 360000;

  final int segmentCount;
  final Future<List<DanmakuElem>> Function(int) loadSegment;
  final String? ownMidHash;
  final List<DanmakuListEntry> entries = [];
  final Set<int> _ids = {};
  final Set<int> _loaded = {};
  final Set<int> _failed = {};
  bool loading = false;
  bool _disposed = false;
  String? error;

  int get loadedSegments => _loaded.length;
  int get failedSegments => _failed.length;

  Future<void> load({bool refresh = false}) async {
    if (_disposed || loading) return;
    if (refresh) {
      entries.clear();
      _ids.clear();
      _loaded.clear();
      _failed.clear();
    }
    error = null;
    if (segmentCount <= 0) {
      error = '无法获取视频时长, 请等待视频加载后重新打开列表';
      notifyListeners();
      return;
    }
    loading = true;
    notifyListeners();
    // 顺序请求避免长视频同时发出大量请求; 重试只请求失败的分段.
    for (var segment = 1; segment <= segmentCount; segment++) {
      if (_disposed) return;
      if (_loaded.contains(segment)) continue;
      try {
        final elements = await loadSegment(segment);
        if (_disposed) return;
        for (final element in elements) {
          final id = element.id.toInt();
          // 只去除接口重复返回的同一条弹幕, 不合并相同文字.
          if (id != 0 && !_ids.add(id)) continue;
          entries.add(DanmakuListEntry(element, ownMidHash));
        }
        entries.sort((a, b) {
          final order = a.element.progress.compareTo(b.element.progress);
          return order != 0 ? order : a.extra.id.compareTo(b.extra.id);
        });
        _loaded.add(segment);
        _failed.remove(segment);
      } catch (e) {
        if (_disposed) return;
        _failed.add(segment);
        error = e.toString();
      }
      notifyListeners();
    }
    loading = false;
    if (_failed.isEmpty) error = null;
    notifyListeners();
  }

  void remove(DanmakuListEntry entry) {
    if (_disposed) return;
    entries.remove(entry);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

import 'dart:async';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/video/danmaku_list/controller.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DanmakuElem element(int id, int progress, {String content = '相同文字'}) =>
      DanmakuElem(
        id: Int64(id),
        progress: progress,
        content: content,
        mode: 1,
        weight: 5,
        midHash: 'other',
      );

  test('分段数覆盖最后不足六分钟的部分', () {
    expect(DanmakuListController.countSegments(0), 0);
    expect(DanmakuListController.countSegments(360000), 1);
    expect(DanmakuListController.countSegments(360001), 2);
    expect(DanmakuListController.countSegments(10800000), 30);
  });

  test('加载所有分段并保留重复文字和被屏蔽的原始弹幕', () async {
    final requested = <int>[];
    final controller = DanmakuListController(
      segmentCount: 2,
      loadSegment: (index) async {
        requested.add(index);
        return index == 1
            ? [element(2, 200), element(1, 100, content: '屏蔽')]
            : [element(2, 200), element(3, 300), element(0, 400), element(0, 500)];
      },
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(requested, [1, 2]);
    expect(controller.entries.map((entry) => entry.extra.id), [1, 2, 3, 0, 0]);
    final rules = RuleFilter(['屏蔽'], [], {});
    final filtered = controller.entries.where((entry) => entry.matchesFilter(rules, {}, 0));
    expect(filtered.length, 4);
    expect(controller.entries.length, 5);
  });

  test('失败后只重试缺失的分段, 刷新会重新加载全部分段', () async {
    final requested = <int>[];
    var fail = true;
    final controller = DanmakuListController(
      segmentCount: 3,
      loadSegment: (index) async {
        requested.add(index);
        if (index == 2 && fail) throw StateError('请求失败');
        return [element(index, index * 100)];
      },
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.failedSegments, 1);
    expect(controller.loadedSegments, 2);
    fail = false;
    await controller.load();
    expect(requested, [1, 2, 3, 2]);
    expect(controller.entries.map((entry) => entry.extra.id), [1, 2, 3]);
    expect(controller.error, isNull);
    await controller.load(refresh: true);
    expect(requested, [1, 2, 3, 2, 1, 2, 3]);
    expect(controller.entries.length, 3);
  });

  test('关闭面板后丢弃在途结果且不再请求后续分段', () async {
    final result = Completer<List<DanmakuElem>>();
    var requests = 0;
    final controller = DanmakuListController(
      segmentCount: 3,
      loadSegment: (_) {
        requests++;
        return result.future;
      },
    );
    final loading = controller.load();
    controller.dispose();
    result.complete([element(1, 100)]);
    await loading;
    expect(requests, 1);
    expect(controller.entries, isEmpty);
  });

  test('筛选应用屏蔽规则, 弹幕类型和等级, 不改动原始数据', () {
    final rules = RuleFilter([], [RegExp('相同')], {'blocked'});
    final elem = element(1, 100);
    final entry = DanmakuListEntry(elem, null);
    expect(entry.matchesFilter(rules, {}, 0), isFalse);
    final own = DanmakuListEntry(elem, 'other');
    expect(own.matchesFilter(rules, {}, 0), isTrue);
    expect(own.matchesFilter(rules, {2}, 0), isFalse);
    expect(own.matchesFilter(rules, {}, 6), isFalse);
    expect(own.matchesFilter(rules, {6}, 0), isTrue);
    expect(elem.content, '相同文字');
    expect(elem.count, 0);
    elem.mode = 6;
    expect(own.matchesFilter(rules, {2}, 0), isFalse);
    elem.mode = 5;
    expect(own.matchesFilter(rules, {5}, 0), isFalse);
    elem.mode = 7;
    expect(own.matchesFilter(rules, {7}, 0), isFalse);
  });
}

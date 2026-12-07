import 'package:PiliPlus/pages/common/episode_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('空列表, 单集, 最后一集和未定位的当前集不显示下一集', () {
    expect(hasFollowingEpisode([], 1), isFalse);
    expect(hasFollowingEpisode([1], 1), isFalse);
    expect(hasFollowingEpisode([1, 2, 3], 3), isFalse);
    expect(hasFollowingEpisode([1, 2, 3], 4), isFalse);
  });

  test('只接受当前集之后可播放且不同于当前集的条目', () {
    expect(hasFollowingEpisode([1, 2, 3], 1), isTrue);
    expect(hasFollowingEpisode([1, null, 3], 1), isTrue);
    expect(hasFollowingEpisode([1, null, null], 1), isFalse);
    expect(hasFollowingEpisode([1, 1], 1), isFalse);
  });

  test('按列表现有顺序判断, 支持倒序和追加条目', () {
    final cids = <int?>[3, 2, 1];
    expect(hasFollowingEpisode(cids, 3), isTrue);
    expect(hasFollowingEpisode(cids, 1), isFalse);
    cids.add(4);
    expect(hasFollowingEpisode(cids, 1), isTrue);
  });
}

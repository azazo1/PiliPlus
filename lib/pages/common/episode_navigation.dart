// 只判断列表中实际存在的后续条目, 不把循环重播或推荐视频算作下一集.
bool hasFollowingEpisode(Iterable<int?> cids, int currentCid) {
  var foundCurrent = false;
  for (final cid in cids) {
    if (!foundCurrent) {
      foundCurrent = cid == currentCid;
    } else if (cid != null) {
      return cid != currentCid;
    }
  }
  return false;
}

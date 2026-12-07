import 'dart:io' show File;

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/video/danmaku_list/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

class DanmakuListPanel extends StatefulWidget {
  const DanmakuListPanel({
    super.key,
    required this.cid,
    required this.durationMs,
    required this.source,
    required this.playerController,
    required this.onLike,
    required this.onRecall,
    required this.onReport,
  });

  final int cid;
  final int durationMs;
  final DataSource source;
  final PlPlayerController playerController;
  final Future<bool> Function(VideoDanmaku) onLike;
  final Future<bool> Function(int) onRecall;
  final Future<void> Function(BuildContext, VideoDanmaku) onReport;

  @override
  State<DanmakuListPanel> createState() => _DanmakuListPanelState();
}

class _DanmakuListPanelState extends State<DanmakuListPanel> {
  late final DanmakuListController _controller;
  final Set<DanmakuListEntry> _busy = {};
  bool _applyFilter = false;

  @override
  void initState() {
    super.initState();
    _controller = DanmakuListController(
      segmentCount: widget.source is FileSource
          ? 1
          : DanmakuListController.countSegments(widget.durationMs),
      ownMidHash: Accounts.main.isLogin ? widget.playerController.midHash : null,
      loadSegment: _loadSegment,
    )..addListener(_onChanged);
    if (widget.source is! LocalFileSource) _controller.load();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<List<DanmakuElem>> _loadSegment(int index) async {
    if (widget.source case FileSource(:final dir)) {
      final bytes = await File(path.join(dir, PathUtils.danmakuName)).readAsBytes();
      return compute(_decodeFile, bytes);
    }
    final result = await DmGrpc.dmSegMobile(
      cid: widget.cid,
      segmentIndex: index,
    );
    if (result case Success(:final response)) return response.elems;
    throw result;
  }

  static List<DanmakuElem> _decodeFile(List<int> bytes) =>
      DmSegMobileReply.fromBuffer(bytes).elems;

  Future<void> _runAction(
    DanmakuListEntry entry,
    Future<void> Function() action,
  ) async {
    if (!_busy.add(entry)) return;
    setState(() {});
    try {
      await action();
    } catch (e, s) {
      Utils.reportError(e, s);
    } finally {
      _busy.remove(entry);
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLocal = widget.source is LocalFileSource;
    final entries = _applyFilter
        ? _controller.entries.where((entry) => entry.matchesFilter(
            widget.playerController.filters,
            DanmakuOptions.blockTypes,
            DanmakuOptions.danmakuWeight,
          )).toList()
        : _controller.entries;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        clipBehavior: Clip.hardEdge,
        child: Column(
        children: [
          SizedBox(
            height: 45,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  const Expanded(child: Text('弹幕列表')),
                  IconButton(
                    tooltip: '重新加载全部弹幕',
                    onPressed: _controller.loading || isLocal
                        ? null
                        : () => _controller.load(refresh: true),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            title: const Text('应用弹幕过滤'),
            subtitle: const Text('屏蔽规则, 类型和等级; 不合并相同文字'),
            value: _applyFilter,
            onChanged: (value) => setState(() => _applyFilter = value ?? false),
          ),
          if (!isLocal)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Text(
                '当前分 P: 已加载 ${_controller.loadedSegments}/${_controller.segmentCount} 段, '
                '显示 ${entries.length}/${_controller.entries.length} 条',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (_controller.loading) const LinearProgressIndicator(),
          if (_controller.error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _controller.failedSegments > 0
                          ? '${_controller.failedSegments} 段加载失败: $error'
                          : error,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _controller.loading
                        ? null
                        : () => _controller.load(),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text(isLocal
                        ? '本地视频没有关联的弹幕文件'
                        : _controller.loading
                        ? '正在加载弹幕...'
                        : _controller.error != null
                        ? '弹幕尚未加载成功'
                        : _applyFilter && _controller.entries.isNotEmpty
                        ? '没有符合过滤条件的弹幕'
                        : '暂无弹幕'),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: entries.length,
                    itemBuilder: (context, index) => _buildEntry(entries[index]),
                  ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildEntry(DanmakuListEntry entry) {
    final extra = entry.extra;
    final busy = _busy.contains(entry);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      onLongPress: () => Utils.copyText(entry.element.content),
      title: Text(entry.element.content, style: const TextStyle(fontSize: 14)),
      subtitle: Text(DurationUtils.formatDuration(entry.element.progress ~/ 1000)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconButton(
            tooltip: extra.isLike ? '取消点赞' : '点赞',
            onPressed: busy ? null : () => _runAction(entry, () async {
              await widget.onLike(extra);
            }),
            icon: Icon(extra.isLike
                ? CustomIcons.player_dm_tip_like_solid
                : CustomIcons.player_dm_tip_like),
          ),
          if (extra.like > 0)
            Text(
              '${extra.like}',
              style: const TextStyle(
                fontSize: 10.5,
                letterSpacing: 0,
                // fontWeight: FontWeight.bold,
              ),
            ),
          iconButton(
            tooltip: entry.isSelf ? '撤回' : '举报',
            onPressed: busy ? null : () => _runAction(entry, () async {
              if (entry.isSelf) {
                if (await widget.onRecall(extra.id) && mounted) {
                  _controller.remove(entry);
                }
              } else {
                await widget.onReport(context, extra);
              }
            }),
            icon: Icon(entry.isSelf
                ? CustomIcons.player_dm_tip_recall
                : CustomIcons.player_dm_tip_back),
          ),
        ],
      ),
    );
  }
}

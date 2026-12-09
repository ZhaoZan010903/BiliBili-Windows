import 'package:material_ui/material_ui.dart';
import '../../core/api/video_api.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import 'bili_video_player.dart';

class LivePlayerPage extends StatefulWidget {
  final LiveRoomItem room;

  const LivePlayerPage({super.key, required this.room});

  @override
  State<LivePlayerPage> createState() => _LivePlayerPageState();
}

class _LivePlayerPageState extends State<LivePlayerPage> {
  final GlobalKey<BiliVideoPlayerState> _playerKey = GlobalKey();
  String? _streamUrl;
  String _title = '';
  String _areaName = '';
  int _online = 0;
  bool _loading = true;
  String? _error;
  bool _isWebFullscreen = false;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _title = widget.room.title;
    _areaName = widget.room.areaName;
    _online = widget.room.online;
    _loadStream();
  }

  Future<void> _loadStream() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await VideoApi.fetchLivePlayInfo(widget.room.roomId);
      if (!mounted) return;
      if (info.streamUrl.isEmpty) {
        setState(() {
          _loading = false;
          _error = '当前直播间未开播或未返回可用流地址';
        });
        return;
      }
      setState(() {
        _streamUrl = info.streamUrl;
        if (info.title.isNotEmpty) _title = info.title;
        if (info.areaName.isNotEmpty) _areaName = info.areaName;
        if (info.online > 0) _online = info.online;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '直播流解析失败：$e';
      });
    }
  }

  Widget _buildLivePlayer() {
    return BiliVideoPlayer(
      key: _playerKey,
      mediaKey: 'live-${widget.room.roomId}',
      title: _title,
      videoUrl: _streamUrl,
      isLive: true,
      loadingStream: _loading,
      streamError: _error,
      shareUrl: 'https://live.bilibili.com/${widget.room.roomId}',
      onRetry: _loadStream,
      isWebFullscreen: _isWebFullscreen,
      onToggleWebFullscreen: (wf) => setState(() => _isWebFullscreen = wf),
      isFullscreen: _isFullscreen,
      onToggleFullscreen: (fs) => setState(() => _isFullscreen = fs),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isFullscreen || _isWebFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _buildLivePlayer(),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '刷新直播流',
            icon: const Icon(Icons.refresh),
            onPressed: _loadStream,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildLivePlayer(),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            color: Theme.of(context).colorScheme.surface,
            child: Row(
              children: [
                BiliAvatar(
                  url: widget.room.face,
                  radius: 22,
                  onTap: () => AppNavigator.openSpace(
                    context,
                    widget.room.uid,
                    uname: widget.room.uname,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.room.uname} · $_areaName · 房间号 ${widget.room.roomId}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: BiliTheme.biliPink.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        size: 16,
                        color: BiliTheme.biliPink,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '人气 ${FormatUtils.formatCount(_online)}',
                        style: const TextStyle(
                          color: BiliTheme.biliPink,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

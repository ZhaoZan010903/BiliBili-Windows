import 'package:material_ui/material_ui.dart';
import '../../core/api/video_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../models/video_models.dart';
import 'bili_video_player.dart';

class BangumiDetailPage extends StatefulWidget {
  final int seasonId;
  final String? initialTitle;
  final String? initialCover;

  const BangumiDetailPage({
    super.key,
    required this.seasonId,
    this.initialTitle,
    this.initialCover,
  });

  @override
  State<BangumiDetailPage> createState() => _BangumiDetailPageState();
}

class _BangumiDetailPageState extends State<BangumiDetailPage> {
  final GlobalKey<BiliVideoPlayerState> _playerKey = GlobalKey();
  BangumiDetail? _detail;
  BangumiEpisode? _activeEp;
  bool _loading = true;
  String? _error;

  PlayUrlResult? _playInfo;
  DashMediaStream? _activeVideoStream;
  DashMediaStream? _activeAudioStream;
  String? _videoUrl;
  String? _audioUrl;
  int _currentQn = 80;
  String _selectedCodec = 'AUTO';
  int? _selectedAudioId;
  bool _loadingStream = true;
  String? _streamError;
  List<DanmakuItem> _danmakus = const [];
  VideoShotData? _videoShot;
  PlayerV2Info _playerV2 = const PlayerV2Info();
  bool _isWebFullscreen = false;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _currentQn = AppState.instance.defaultQuality;
    _selectedCodec = AppState.instance.preferredCodec;
    _loadSeason();
  }

  Future<void> _loadSeason() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await VideoApi.fetchBangumiDetail(widget.seasonId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
      if (detail.episodes.isNotEmpty) {
        _playEpisode(detail.episodes.first);
      } else {
        setState(() {
          _loadingStream = false;
          _streamError = '该剧集暂无正片列表';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _playEpisode(BangumiEpisode ep) async {
    setState(() {
      _activeEp = ep;
      _loadingStream = true;
      _streamError = null;
      _danmakus = const [];
      _videoShot = null;
      _playerV2 = const PlayerV2Info();
    });

    try {
      final info = await VideoApi.fetchPgcPlayUrl(
        epId: ep.epId,
        cid: ep.cid,
        qn: _currentQn,
      );
      if (!mounted) return;
      _applyStreams(info, _currentQn);

      VideoApi.fetchDanmakuXml(ep.cid).then((dms) {
        if (mounted && _activeEp?.epId == ep.epId) {
          setState(() => _danmakus = dms);
        }
      });
      if (ep.bvid.isNotEmpty) {
        VideoApi.fetchVideoShot(bvid: ep.bvid, cid: ep.cid).then((shot) {
          if (mounted && _activeEp?.epId == ep.epId) {
            setState(() => _videoShot = shot);
          }
        });
        VideoApi.fetchPlayerV2(bvid: ep.bvid, cid: ep.cid).then((v2) {
          if (mounted && _activeEp?.epId == ep.epId) {
            setState(() => _playerV2 = v2);
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStream = false;
        _streamError = '播放地址获取失败（如为大会员专享请先扫码登录对应账号）：$e';
      });
    }
  }

  void _applyStreams(PlayUrlResult info, int qn) {
    final dashVideo = info.pickVideoStream(qn, preferredCodec: _selectedCodec);
    final dashAudio = info.pickAudioStream(preferredAudioId: _selectedAudioId);
    final vUrl = dashVideo?.baseUrl.isNotEmpty == true
        ? dashVideo!.baseUrl
        : info.fallbackDurl;

    if (vUrl == null || vUrl.isEmpty) {
      setState(() {
        _loadingStream = false;
        _streamError = '当前剧集需要相应账号权限或暂不可播放';
      });
      return;
    }

    setState(() {
      _playInfo = info;
      _activeVideoStream = dashVideo;
      _activeAudioStream = dashAudio;
      _currentQn = dashVideo?.id ?? info.currentQuality;
      _videoUrl = vUrl;
      _audioUrl = dashVideo != null ? dashAudio?.baseUrl : null;
      _loadingStream = false;
      _streamError = null;
    });
  }

  int get _activeEpIndex {
    final eps = _detail?.episodes ?? const [];
    if (_activeEp == null) return -1;
    return eps.indexWhere((e) => e.epId == _activeEp!.epId);
  }

  Widget _buildPlayer(String epTitle) {
    final eps = _detail?.episodes ?? const [];
    final idx = _activeEpIndex;
    return BiliVideoPlayer(
      key: _playerKey,
      mediaKey: 'ep-${_activeEp?.epId ?? 0}-${_activeEp?.cid ?? 0}',
      title: epTitle,
      videoUrl: _videoUrl,
      videoBackupUrls: _activeVideoStream?.backupUrls ?? const [],
      audioUrl: _audioUrl,
      audioBackupUrls: _activeAudioStream?.backupUrls ?? const [],
      loadingStream: _loadingStream,
      streamError: _streamError,
      qualities: _playInfo?.qualities ?? const [],
      currentQuality: _currentQn,
      onQualityChanged: (qn) {
        setState(() => _currentQn = qn);
        if (_activeEp != null) _playEpisode(_activeEp!);
      },
      availableCodecs:
          _playInfo?.availableCodecsForQuality(_currentQn) ?? const [],
      currentCodec: _selectedCodec,
      activeCodecDetail: _activeVideoStream?.codecs,
      activeVideoBitrate: _activeVideoStream?.bandwidth,
      activeVideoFps: _activeVideoStream?.frameRate,
      onCodecChanged: (codec) {
        setState(() => _selectedCodec = codec);
        if (_playInfo != null) _applyStreams(_playInfo!, _currentQn);
      },
      audioOptions: _playInfo?.sortedAudios ?? const [],
      currentAudioId: _activeAudioStream?.id,
      onAudioChanged: (audioId) {
        setState(() => _selectedAudioId = audioId);
        if (_playInfo != null) _applyStreams(_playInfo!, _currentQn);
      },
      onRetry: () {
        if (_activeEp != null) _playEpisode(_activeEp!);
      },
      danmakus: _danmakus,
      videoShot: _videoShot,
      chapters: _playerV2.chapters,
      subtitleTracks: _playerV2.subtitles,
      shareUrl: _activeEp != null
          ? 'https://www.bilibili.com/bangumi/play/ep${_activeEp!.epId}'
          : null,
      hasPrevEpisode: idx > 0,
      hasNextEpisode: idx >= 0 && idx + 1 < eps.length,
      onPrevEpisode: idx > 0 ? () => _playEpisode(eps[idx - 1]) : null,
      onNextEpisode:
          idx >= 0 && idx + 1 < eps.length ? () => _playEpisode(eps[idx + 1]) : null,
      onVideoCompleted: () {
        if (AppState.instance.autoNextPart && idx >= 0 && idx + 1 < eps.length) {
          _playEpisode(eps[idx + 1]);
        }
      },
      isWebFullscreen: _isWebFullscreen,
      onToggleWebFullscreen: (wf) => setState(() => _isWebFullscreen = wf),
      isFullscreen: _isFullscreen,
      onToggleFullscreen: (fs) => setState(() => _isFullscreen = fs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final epTitle = _activeEp == null
        ? (detail?.title ?? widget.initialTitle ?? '番剧详情')
        : '${detail?.title ?? ''} - 第${_activeEp!.title}话 ${_activeEp!.longTitle}';

    if (_isFullscreen || _isWebFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _buildPlayer(epTitle),
      );
    }

    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          detail?.title ?? widget.initialTitle ?? '番剧详情',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || detail == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('加载失败：$_error'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loadSeason,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: _buildPlayer(epTitle),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BiliImage(
                                url: detail.cover,
                                width: 108,
                                height: 146,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            detail.title,
                                            style: const TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        if (detail.score.isNotEmpty)
                                          Text(
                                            '${detail.score} 分',
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFFF9800),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    if (detail.newEpDesc.isNotEmpty)
                                      Text(
                                        detail.newEpDesc,
                                        style: const TextStyle(
                                          color: BiliTheme.biliPink,
                                          fontSize: 13,
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: detail.styles
                                          .map(
                                            (s) => Chip(
                                              label: Text(
                                                s,
                                                style: const TextStyle(fontSize: 11.5),
                                              ),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                          )
                                          .toList(),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      detail.evaluate,
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.5,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Episode selector rail
                    Container(
                      width: 340,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          left: BorderSide(
                            color: theme.dividerColor.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              '正片选集 (${detail.episodes.length})',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: ListView.builder(
                              itemCount: detail.episodes.length,
                              itemBuilder: (context, index) {
                                final ep = detail.episodes[index];
                                final selected = ep.epId == _activeEp?.epId;
                                return ListTile(
                                  selected: selected,
                                  selectedColor: BiliTheme.biliPink,
                                  selectedTileColor:
                                      BiliTheme.biliPink.withValues(alpha: 0.08),
                                  title: Text(
                                    '第 ${ep.title} 话 ${ep.longTitle}'.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13.5),
                                  ),
                                  trailing: ep.badge.isNotEmpty
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: BiliTheme.biliPink,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            ep.badge,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10.5,
                                            ),
                                          ),
                                        )
                                      : null,
                                  onTap: () => _playEpisode(ep),
                                );
                              },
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

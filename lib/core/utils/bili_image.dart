import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import '../constants/bili_constants.dart';
import 'format_utils.dart';

enum BiliThumbType { original, cover, avatar, poster }

/// High-performance, lock-free Windows image loader for Bilibili CDN:
/// - L1 in-memory LRU cache (instant paint, zero flicker on scroll/tab switch)
/// - L2 per-file MD5 disk cache in %TEMP%/bili_img_cache_v2 (no shared JSON/SQLite lock)
/// - L3 Dio with Bilibili Referer, in-flight deduplication, CDN resize suffix, and 3-stage fallback.
class BiliImageLoader {
  BiliImageLoader._();
  static final BiliImageLoader instance = BiliImageLoader._();

  static const int _maxMemEntries = 180;
  static const int _maxConcurrentNet = 8;
  final LinkedHashMap<String, Uint8List> _memCache = LinkedHashMap();
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final Queue<Completer<void>> _netWaiters = Queue();
  int _activeNet = 0;
  Directory? _cacheDir;
  bool _cacheDirResolved = false;

  Future<void> _acquireNetSlot() async {
    if (_activeNet < _maxConcurrentNet) {
      _activeNet++;
      return;
    }
    final c = Completer<void>();
    _netWaiters.add(c);
    await c.future;
  }

  void _releaseNetSlot() {
    if (_netWaiters.isNotEmpty) {
      _netWaiters.removeFirst().complete();
    } else if (_activeNet > 0) {
      _activeNet--;
    }
  }

  late final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 12),
      responseType: ResponseType.bytes,
      followRedirects: true,
    ),
  );

  static String optimizeUrl(String rawUrl, BiliThumbType type) {
    final normalized = FormatUtils.normalizeUrl(rawUrl);
    if (normalized.isEmpty) return '';
    if (type == BiliThumbType.original) return normalized;
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.host.endsWith('hdslb.com')) return normalized;
    if (uri.path.contains('@') || uri.query.isNotEmpty) return normalized;
    final lowerPath = uri.path.toLowerCase();
    if (!lowerPath.endsWith('.jpg') &&
        !lowerPath.endsWith('.jpeg') &&
        !lowerPath.endsWith('.png') &&
        !lowerPath.endsWith('.webp')) {
      return normalized;
    }
    return switch (type) {
      BiliThumbType.cover => '$normalized@672w_378h_1c.jpg',
      BiliThumbType.avatar => '$normalized@128w_128h_1c.jpg',
      BiliThumbType.poster => '$normalized@360w_480h_1c.jpg',
      BiliThumbType.original => normalized,
    };
  }

  Uint8List? getFromMemory(String key) {
    final existing = _memCache.remove(key);
    if (existing != null) {
      _memCache[key] = existing;
    }
    return existing;
  }

  void _putMemory(String key, Uint8List bytes) {
    _memCache.remove(key);
    _memCache[key] = bytes;
    while (_memCache.length > _maxMemEntries) {
      _memCache.remove(_memCache.keys.first);
    }
  }

  Future<Directory?> _getCacheDir() async {
    if (_cacheDirResolved) return _cacheDir;
    _cacheDirResolved = true;
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}${Platform.pathSeparator}bili_img_cache_v2');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
    } catch (_) {
      _cacheDir = null;
    }
    return _cacheDir;
  }

  String _diskKey(String url) => md5.convert(utf8.encode(url)).toString();

  static bool _looksLikeImage(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
      return true;
    }
    // GIF: 47 49 46 38
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38) {
      return true;
    }
    // WEBP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    return false;
  }

  Future<Uint8List?> load(String rawUrl, {BiliThumbType type = BiliThumbType.original}) {
    final normalized = FormatUtils.normalizeUrl(rawUrl);
    if (normalized.isEmpty) return Future.value(null);
    final preferred = optimizeUrl(normalized, type);
    final mem = getFromMemory(preferred);
    if (mem != null) return Future.value(mem);

    return _inFlight.putIfAbsent(preferred, () async {
      try {
        // 1. Check lock-free per-file disk cache
        final dir = await _getCacheDir();
        final hash = _diskKey(preferred);
        File? cacheFile;
        if (dir != null) {
          cacheFile = File('${dir.path}${Platform.pathSeparator}$hash.img');
          if (await cacheFile.exists()) {
            try {
              final diskBytes = await cacheFile.readAsBytes();
              if (_looksLikeImage(diskBytes)) {
                _putMemory(preferred, diskBytes);
                return diskBytes;
              }
            } catch (_) {}
          }
        }

        // 2. Download with concurrency cap + 3-stage resilient fallback
        await _acquireNetSlot();
        try {
          final attempts = <({String url, Map<String, String> headers})>[
            (url: preferred, headers: BiliConstants.mediaHeaders),
            if (preferred != normalized)
              (url: normalized, headers: BiliConstants.mediaHeaders),
            (url: normalized, headers: const {'User-Agent': BiliConstants.userAgent}),
          ];

          for (final attempt in attempts) {
            try {
              final res = await _dio.get<List<int>>(
                attempt.url,
                options: Options(
                  responseType: ResponseType.bytes,
                  headers: attempt.headers,
                ),
              );
              final raw = res.data;
              if (raw != null && raw.isNotEmpty) {
                final bytes = Uint8List.fromList(raw);
                if (_looksLikeImage(bytes)) {
                  _putMemory(preferred, bytes);
                  if (cacheFile != null) {
                    _writeDiskSafe(cacheFile, bytes);
                  }
                  return bytes;
                }
              }
            } catch (_) {}
          }
          return null;
        } finally {
          _releaseNetSlot();
        }
      } finally {
        _inFlight.remove(preferred);
      }
    });
  }

  Future<void> _writeDiskSafe(File target, Uint8List bytes) async {
    try {
      final tmp = File(
        '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await tmp.writeAsBytes(bytes, flush: false);
      if (await target.exists()) {
        await tmp.delete();
      } else {
        await tmp.rename(target.path);
      }
    } catch (_) {}
  }
}

class BiliImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? errorWidget;
  final BiliThumbType thumbType;

  const BiliImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.errorWidget,
    this.thumbType = BiliThumbType.cover,
  });

  @override
  State<BiliImage> createState() => _BiliImageState();
}

class _BiliImageState extends State<BiliImage> {
  Uint8List? _bytes;
  bool _failed = false;
  bool _fromMemorySync = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(covariant BiliImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.thumbType != widget.thumbType) {
      _loadImage();
    }
  }

  void _loadImage() {
    final normalized = FormatUtils.normalizeUrl(widget.url);
    if (normalized.isEmpty) {
      _bytes = null;
      _failed = true;
      _fromMemorySync = false;
      return;
    }

    final preferred = BiliImageLoader.optimizeUrl(normalized, widget.thumbType);
    final mem = BiliImageLoader.instance.getFromMemory(preferred);
    if (mem != null) {
      _bytes = mem;
      _failed = false;
      _fromMemorySync = true;
      return;
    }

    _bytes = null;
    _failed = false;
    _fromMemorySync = false;
    final reqId = ++_requestId;

    BiliImageLoader.instance.load(normalized, type: widget.thumbType).then((data) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _bytes = data;
        _failed = data == null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor =
        isDark ? const Color(0xFF282B30) : const Color(0xFFF1F2F3);

    Widget content;
    if (_bytes != null) {
      final decodeW = switch (widget.thumbType) {
        BiliThumbType.cover => 672,
        BiliThumbType.avatar => 128,
        BiliThumbType.poster => 360,
        BiliThumbType.original => null,
      };
      final img = Image.memory(
        _bytes!,
        width: widget.width,
        height: widget.height,
        cacheWidth: decodeW,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
      content = _fromMemorySync
          ? img
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: img,
            );
    } else if (_failed) {
      content = widget.errorWidget ??
          Container(
            width: widget.width,
            height: widget.height,
            color: placeholderColor,
            alignment: Alignment.center,
            child: Icon(
              Icons.image_outlined,
              size: 22,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
          );
    } else {
      content = Container(
        width: widget.width,
        height: widget.height,
        color: placeholderColor,
      );
    }

    if (widget.borderRadius != null) {
      return ClipRRect(borderRadius: widget.borderRadius!, child: content);
    }
    return content;
  }
}

class BiliAvatar extends StatelessWidget {
  final String url;
  final double radius;
  final VoidCallback? onTap;

  const BiliAvatar({
    super.key,
    required this.url,
    this.radius = 18,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final widget = ClipOval(
      child: BiliImage(
        url: url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        thumbType: BiliThumbType.avatar,
        errorWidget: Container(
          width: radius * 2,
          height: radius * 2,
          color: isDark ? const Color(0xFF2C2F35) : const Color(0xFFEAECEF),
          alignment: Alignment.center,
          child: Icon(
            Icons.person_rounded,
            size: radius * 1.15,
            color: isDark ? Colors.white38 : Colors.black26,
          ),
        ),
      ),
    );
    if (onTap != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, child: widget),
      );
    }
    return widget;
  }
}

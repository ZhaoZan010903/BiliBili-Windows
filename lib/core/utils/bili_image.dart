import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import '../constants/bili_constants.dart';
import '../theme/bili_motion.dart';
import 'format_utils.dart';

enum BiliThumbType {
  original,
  cover,
  smallThumb,
  micro,
  avatar,
  poster,
  banner,
  photo,
}

/// Memory-disciplined, lock-free Windows image loader for Bilibili CDN:
/// - L1 byte-budgeted LRU RAM cache (<= 8 MiB compressed bytes, zero unbounded bloat)
/// - L2 per-file MD5 disk cache in %TEMP%/bili_img_cache_v2 with background LRU pruning (<= 160 MiB)
/// - L3 Dio with Bilibili Referer, in-flight dedup, CDN resize suffix, and 3-stage fallback
/// - Single-source-of-truth value-equality [BiliNetworkImageProvider] so Flutter's
///   [ImageCache] deduplicates decoded GPU textures cleanly with exact display-sized `cacheWidth`
///   and ZERO `saveLayer` opacity allocations.
class BiliImageLoader {
  BiliImageLoader._();
  static final BiliImageLoader instance = BiliImageLoader._();

  static const int _maxMemBytes = 8 * 1024 * 1024; // 8 MiB compressed L1 budget
  static const int _maxMemEntries = 140;
  static const int _maxDiskBytes = 160 * 1024 * 1024; // 160 MiB disk cap
  static const int _maxConcurrentNet = 8;

  final LinkedHashMap<String, Uint8List> _memCache = LinkedHashMap();
  int _memBytes = 0;
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final Queue<Completer<void>> _netWaiters = Queue();
  int _activeNet = 0;
  Directory? _cacheDir;
  bool _cacheDirResolved = false;
  bool _prunedThisRun = false;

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
    final isPng = lowerPath.endsWith('.png');
    final isWebp = lowerPath.endsWith('.webp');
    if (!lowerPath.endsWith('.jpg') &&
        !lowerPath.endsWith('.jpeg') &&
        !isPng &&
        !isWebp) {
      return normalized;
    }
    // Preserve full alpha transparency and aspect ratio for PNG/WebP assets
    // (avatar pendants, comment emotes, hot-search icon badges) using `.webp`
    // instead of converting to opaque cropped `.jpg`.
    if (isPng || isWebp) {
      return switch (type) {
        BiliThumbType.cover => '$normalized@672w_378h_1c.webp',
        BiliThumbType.smallThumb => '$normalized@320w_180h_1c.webp',
        BiliThumbType.micro => '$normalized@160w.webp',
        BiliThumbType.avatar => '$normalized@128w_128h_1c.webp',
        BiliThumbType.poster => '$normalized@360w_480h_1c.webp',
        BiliThumbType.banner => '$normalized@1200w_240h_1c.webp',
        BiliThumbType.photo => '$normalized@480w.webp',
        BiliThumbType.original => normalized,
      };
    }
    return switch (type) {
      BiliThumbType.cover => '$normalized@672w_378h_1c.jpg',
      BiliThumbType.smallThumb => '$normalized@320w_180h_1c.jpg',
      BiliThumbType.micro => '$normalized@160w_100h_1c.jpg',
      BiliThumbType.avatar => '$normalized@128w_128h_1c.jpg',
      BiliThumbType.poster => '$normalized@360w_480h_1c.jpg',
      BiliThumbType.banner => '$normalized@1200w_240h_1c.jpg',
      BiliThumbType.photo => '$normalized@480w.jpg',
      BiliThumbType.original => normalized,
    };
  }

  static int? maxDecodeWidthFor(BiliThumbType type) => switch (type) {
        BiliThumbType.cover => 672,
        BiliThumbType.smallThumb => 320,
        BiliThumbType.micro => 160,
        BiliThumbType.avatar => 128,
        BiliThumbType.poster => 360,
        BiliThumbType.banner => 1200,
        BiliThumbType.photo => 540,
        BiliThumbType.original => null,
      };

  Uint8List? getFromMemory(String key) {
    final existing = _memCache.remove(key);
    if (existing != null) {
      _memCache[key] = existing;
    }
    return existing;
  }

  void _putMemory(String key, Uint8List bytes) {
    // Skip caching huge original sprites (> 1.5 MiB) in L1 RAM; keep on disk only
    if (bytes.length > 1536 * 1024) return;
    final old = _memCache.remove(key);
    if (old != null) _memBytes -= old.length;
    _memCache[key] = bytes;
    _memBytes += bytes.length;
    while (_memCache.length > _maxMemEntries || _memBytes > _maxMemBytes) {
      if (_memCache.isEmpty) break;
      final oldestKey = _memCache.keys.first;
      final removed = _memCache.remove(oldestKey);
      if (removed != null) _memBytes -= removed.length;
    }
  }

  void clearMemoryCache() {
    _memCache.clear();
    _memBytes = 0;
  }

  Future<Directory?>? _cacheDirFuture;

  Future<Directory?> _getCacheDir() {
    if (_cacheDirResolved) return Future<Directory?>.value(_cacheDir);
    return _cacheDirFuture ??= _resolveCacheDir();
  }

  Future<Directory?> _resolveCacheDir() async {
    try {
      final tmp = await getTemporaryDirectory();
      final dir =
          Directory('${tmp.path}${Platform.pathSeparator}bili_img_cache_v2');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
    } catch (_) {
      _cacheDir = null;
    } finally {
      _cacheDirResolved = true;
      _cacheDirFuture = null;
    }
    return _cacheDir;
  }

  /// Background housekeeping: deletes orphaned `.tmp` files and evicts oldest
  /// cached images beyond [_maxDiskBytes] or 7-day TTL.
  Future<void> pruneDiskCacheIfNeeded() async {
    if (_prunedThisRun) return;
    _prunedThisRun = true;
    try {
      final dir = await _getCacheDir();
      if (dir == null || !await dir.exists()) return;
      final cutoff = DateTime.now().subtract(const Duration(days: 7));
      final entries = <({File file, int size, DateTime modified})>[];
      int totalBytes = 0;

      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        try {
          if (entity.path.endsWith('.tmp')) {
            await entity.delete();
            continue;
          }
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete();
            continue;
          }
          totalBytes += stat.size;
          entries.add((file: entity, size: stat.size, modified: stat.modified));
        } catch (_) {}
      }

      if (totalBytes > _maxDiskBytes) {
        entries.sort((a, b) => a.modified.compareTo(b.modified));
        for (final e in entries) {
          if (totalBytes <= (_maxDiskBytes * 0.8).round()) break;
          try {
            await e.file.delete();
            totalBytes -= e.size;
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  String _diskKey(String url) => md5.convert(utf8.encode(url)).toString();

  static bool _looksLikeImage(Uint8List bytes) {
    if (bytes.length < 12) return false;
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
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

  Future<Uint8List?> load(
    String rawUrl, {
    BiliThumbType type = BiliThumbType.original,
  }) {
    final normalized = FormatUtils.normalizeUrl(rawUrl);
    if (normalized.isEmpty) return Future.value(null);
    final preferred = optimizeUrl(normalized, type);
    final mem = getFromMemory(preferred);
    if (mem != null) return Future.value(mem);

    return _inFlight.putIfAbsent(preferred, () async {
      try {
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

        await _acquireNetSlot();
        try {
          final attempts = <({String url, Map<String, String> headers})>[
            (url: preferred, headers: BiliConstants.mediaHeaders),
            if (preferred != normalized)
              (url: normalized, headers: BiliConstants.mediaHeaders),
            (
              url: normalized,
              headers: const {'User-Agent': BiliConstants.userAgent},
            ),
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
                    unawaited(_writeDiskSafe(cacheFile, bytes));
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

/// Value-equality [ImageProvider] keyed by `(optimizedUrl, targetWidth, targetHeight)`.
/// Eliminates duplicate decoded `ui.Image` entries in Flutter's [ImageCache] and
/// avoids pinning raw `Uint8List` buffers inside every mounted widget state!
class BiliNetworkImageProvider extends ImageProvider<BiliNetworkImageProvider> {
  final String rawUrl;
  final BiliThumbType thumbType;
  final int? targetWidth;
  final int? targetHeight;
  late final String _cacheKey = BiliImageLoader.optimizeUrl(rawUrl, thumbType);

  BiliNetworkImageProvider(
    this.rawUrl, {
    required this.thumbType,
    this.targetWidth,
    this.targetHeight,
  });

  @override
  Future<BiliNetworkImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<BiliNetworkImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    BiliNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1.0,
      debugLabel: key._cacheKey,
    );
  }

  Future<ui.Codec> _loadAsync(
    BiliNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    final bytes =
        await BiliImageLoader.instance.load(key.rawUrl, type: key.thumbType);
    if (bytes == null || bytes.isEmpty) {
      // Evict failed entry from Flutter's ImageCache so retries/scroll-back recover cleanly.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      throw StateError('Failed to load Bilibili image: ${key._cacheKey}');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(
      buffer,
      getTargetSize: (int intrinsicWidth, int intrinsicHeight) {
        int? w = key.targetWidth;
        int? h = key.targetHeight;
        if (w != null && w >= intrinsicWidth) w = null;
        if (h != null && h >= intrinsicHeight) h = null;
        if (w != null && h != null) {
          // Preserve aspect ratio by constraining only the tighter axis
          final wr = w / intrinsicWidth;
          final hr = h / intrinsicHeight;
          if (wr < hr) {
            return ui.TargetImageSize(width: w);
          } else {
            return ui.TargetImageSize(height: h);
          }
        }
        return ui.TargetImageSize(width: w, height: h);
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BiliNetworkImageProvider &&
          _cacheKey == other._cacheKey &&
          targetWidth == other.targetWidth &&
          targetHeight == other.targetHeight;

  @override
  int get hashCode => Object.hash(_cacheKey, targetWidth, targetHeight);
}

class BiliImage extends StatelessWidget {
  final String url;
  /// Target logical width for fluid layouts. Quantize the decode cache keys
  /// so resizing the window doesn't decode a fresh bitmap per pixel.
  final double? decodeWidthHint;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? errorWidget;
  final BiliThumbType thumbType;

  const BiliImage({
    super.key,
    required this.url,
    this.decodeWidthHint,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.errorWidget,
    this.thumbType = BiliThumbType.cover,
  });

  int? _computeDecodeSize(double? logicalSize, double dpr, int? cap) {
    if (logicalSize != null && logicalSize.isFinite && logicalSize > 0) {
      final px = (logicalSize * dpr).round().clamp(48, cap ?? 2048);
      return px;
    }
    return cap;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor =
        isDark ? const Color(0xFF282B30) : const Color(0xFFF1F2F3);
    final normalized = FormatUtils.normalizeUrl(url);

    Widget buildError() {
      return errorWidget ??
          Container(
            width: width,
            height: height,
            color: placeholderColor,
            alignment: Alignment.center,
            child: CustomPaint(
              size: const Size(28, 24),
              painter: _BiliPlaceholderTvPainter(
                color: isDark ? Colors.white12 : Colors.black12,
              ),
            ),
          );
    }

    Widget content;
    if (normalized.isEmpty) {
      content = buildError();
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
      final cap = BiliImageLoader.maxDecodeWidthFor(thumbType);
      final hint = decodeWidthHint;
      final targetW = hint != null && hint.isFinite && hint > 0
          ? ((hint * dpr / 64).ceil() * 64).clamp(64, cap ?? 2048)
          : _computeDecodeSize(width, dpr, cap);
      final targetH = (height != null && height!.isFinite && height! > 0)
          ? (height! * dpr).round().clamp(48, cap ?? 2048)
          : null;
      final reduce = BiliMotion.reduceMotion(context);

      content = Image(
        image: BiliNetworkImageProvider(
          normalized,
          thumbType: thumbType,
          targetWidth: targetW,
          targetHeight: targetH,
        ),
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => buildError(),
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || reduce) {
            return frame != null
                ? child
                : Container(
                    width: width,
                    height: height,
                    color: placeholderColor,
                  );
          }
          if (frame == null) {
            return Container(
              width: width,
              height: height,
              color: placeholderColor,
            );
          }
          // Smooth GPU-friendly fade-in without permanent saveLayer once settled
          return _SmoothImageFade(child: child);
        },
      );
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: content);
    }
    return content;
  }
}

class _SmoothImageFade extends StatefulWidget {
  final Widget child;
  const _SmoothImageFade({required this.child});

  @override
  State<_SmoothImageFade> createState() => _SmoothImageFadeState();
}

class _SmoothImageFadeState extends State<_SmoothImageFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final CurvedAnimation _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: BiliMotion.easeOut);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _opacity.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: widget.child,
    );
  }
}

class BiliAvatar extends StatelessWidget {
  final String url;
  final double radius;
  final VoidCallback? onTap;
  final String? pendantUrl;
  final int? officialType; // 0 = personal (yellow), 1 = org (blue)

  const BiliAvatar({
    super.key,
    required this.url,
    this.radius = 18,
    this.onTap,
    this.pendantUrl,
    this.officialType,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final diameter = radius * 2;

    Widget avatar = ClipOval(
      child: BiliImage(
        url: url,
        width: diameter,
        height: diameter,
        fit: BoxFit.cover,
        thumbType: BiliThumbType.avatar,
        errorWidget: Container(
          width: diameter,
          height: diameter,
          color: isDark ? const Color(0xFF2C2F35) : const Color(0xFFEAECEF),
          alignment: Alignment.center,
          child: CustomPaint(
            size: Size(radius * 1.15, radius * 1.0),
            painter: _BiliPlaceholderTvPainter(
              color: isDark ? Colors.white24 : Colors.black26,
            ),
          ),
        ),
      ),
    );

    final hasPendant = pendantUrl != null && pendantUrl!.isNotEmpty;
    final hasOfficial = officialType == 0 || officialType == 1;

    if (hasPendant || hasOfficial) {
      final pendantSize = diameter * 1.36;
      // Keep the layout footprint strictly equal to `diameter x diameter` so
      // avatars with or without pendants align identically on the top baseline.
      avatar = SizedBox.square(
        dimension: diameter,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            avatar,
            if (hasPendant)
              IgnorePointer(
                child: OverflowBox(
                  minWidth: pendantSize,
                  maxWidth: pendantSize,
                  minHeight: pendantSize,
                  maxHeight: pendantSize,
                  child: BiliImage(
                    url: pendantUrl!,
                    width: pendantSize,
                    height: pendantSize,
                    fit: BoxFit.contain,
                    thumbType: BiliThumbType.original,
                    errorWidget: const SizedBox.shrink(),
                  ),
                ),
              ),
            if (hasOfficial)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: (radius * 0.68).clamp(11.0, 16.0),
                  height: (radius * 0.68).clamp(11.0, 16.0),
                  decoration: BoxDecoration(
                    color: officialType == 1
                        ? const Color(0xFF00AEEC)
                        : const Color(0xFFFFB027),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? const Color(0xFF1E2022) : Colors.white,
                      width: 1.4,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    size: Size.square((radius * 0.45).clamp(7.5, 11.0)),
                    painter: const _BiliVerifyBoltPainter(Colors.white),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (onTap != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: avatar,
        ),
      );
    }
    return avatar;
  }
}

/// Subtle Bilibili small-TV silhouette used for image/avatar fallback placeholders.
class _BiliPlaceholderTvPainter extends CustomPainter {
  final Color color;
  const _BiliPlaceholderTvPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (h * 0.095).clamp(1.2, 2.4)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(Offset(w * 0.28, h * 0.10), Offset(w * 0.42, h * 0.28), p);
    canvas.drawLine(Offset(w * 0.72, h * 0.10), Offset(w * 0.58, h * 0.28), p);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.12, h * 0.28, w * 0.76, h * 0.60),
        Radius.circular(h * 0.18),
      ),
      p,
    );
    canvas.drawLine(Offset(w * 0.35, h * 0.52), Offset(w * 0.35, h * 0.60), p);
    canvas.drawLine(Offset(w * 0.65, h * 0.52), Offset(w * 0.65, h * 0.60), p);
    final smile = Path()
      ..moveTo(w * 0.42, h * 0.70)
      ..quadraticBezierTo(w * 0.50, h * 0.78, w * 0.58, h * 0.70);
    canvas.drawPath(smile, p);
  }

  @override
  bool shouldRepaint(covariant _BiliPlaceholderTvPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Authentic skewed Bilibili official verification lightning glyph.
class _BiliVerifyBoltPainter extends CustomPainter {
  final Color color;
  const _BiliVerifyBoltPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.58, h * 0.05)
      ..lineTo(w * 0.18, h * 0.54)
      ..lineTo(w * 0.47, h * 0.54)
      ..lineTo(w * 0.38, h * 0.95)
      ..lineTo(w * 0.84, h * 0.43)
      ..lineTo(w * 0.53, h * 0.43)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BiliVerifyBoltPainter oldDelegate) =>
      oldDelegate.color != color;
}

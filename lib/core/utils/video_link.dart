import '../../models/video_models.dart';

/// Only apply an external time to the part it came from. A CID is trusted
/// only when the video detail endpoint lists it for the selected video.
class VideoCue {
  final int? part;
  final int? cid;
  final Duration? position;

  const VideoCue({this.part, this.cid, this.position});

  static Duration? parseTime(String? value) {
    if (value == null || value.isEmpty) return null;
    if (RegExp(r'^\d{1,6}(?:\.\d{1,3})?$').hasMatch(value)) {
      return Duration(milliseconds: (double.parse(value) * 1000).round());
    }
    final match = RegExp(r'^(?:(\d{1,2}):)?(\d{1,2}):([0-5]\d)$')
        .firstMatch(value);
    if (match == null) return null;
    final minutes = int.parse(match[2]!);
    if (match[1] != null && minutes > 59) return null;
    return Duration(
      hours: int.parse(match[1] ?? '0'),
      minutes: minutes,
      seconds: int.parse(match[3]!),
    );
  }

  ({int cid, int duration, Duration? start, bool missingPart}) resolve({
    required List<VideoPage> pages,
    required int defaultCid,
    required int duration,
  }) {
    final requested = cid != null || part != null;
    final selected = pages
        .where(
          (p) =>
              p.cid > 0 &&
              (cid != null
                  ? p.cid == cid
                  : part != null
                  ? p.page == part
                  : p.cid == defaultCid),
        )
        .firstOrNull;
    final missing =
        requested &&
        selected == null &&
        !(pages.isEmpty && (cid != null ? cid == defaultCid : part == 1));
    final page =
        selected ?? pages.where((p) => p.cid == defaultCid).firstOrNull;
    final seconds = (page?.duration ?? 0) > 0 ? page!.duration : duration;
    Duration? start = missing ? null : position;
    if (start != null && seconds > 0 && start.inSeconds >= seconds) {
      start = Duration(seconds: seconds - 1);
    }
    return (
      cid: page?.cid ?? defaultCid,
      duration: seconds,
      start: start,
      missingPart: missing,
    );
  }

  static String share(String id, {int? part, Duration? position}) {
    final query = <String, String>{
      if (part != null && part > 1) 'p': '$part',
      if (position != null) 't': '${position.inSeconds}',
    };
    return Uri.https(
      'www.bilibili.com',
      '/video/$id',
      query.isEmpty ? null : query,
    ).toString();
  }

  static String atTime(String url, Duration time) {
    final uri = Uri.parse(url);
    return uri
        .replace(
          queryParameters: {...uri.queryParameters, 't': '${time.inSeconds}'},
        )
        .toString();
  }
}

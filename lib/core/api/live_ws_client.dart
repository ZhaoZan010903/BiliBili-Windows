import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../models/video_models.dart';
import '../constants/bili_constants.dart';
import '../utils/format_utils.dart';

/// Authentic pure-Dart Bilibili Live WebSocket Client (`broadcastlv`).
/// Handles:
/// - 16-byte big-endian binary header framing (op 2 heartbeat, op 3 popularity,
///   op 5 commands, op 7 auth, op 8 auth ack)
/// - Recursive zlib (`protoVer = 2`) sub-packet unpacking
/// - Real-time `DANMU_MSG`, `SEND_GIFT`, `SUPER_CHAT_MESSAGE`, `GUARD_BUY`,
///   and `ONLINE_RANK_COUNT` / `WATCHED_CHANGE` events
/// - Automatic exponential-backoff reconnect & clean disposal
class LiveWsClient {
  final int roomId;
  final int uid;
  final String token;
  final List<String> wsUrls;
  final String buvid3;

  final StreamController<LiveDanmakuEvent> _eventsCtrl =
      StreamController<LiveDanmakuEvent>.broadcast();
  final StreamController<bool> _connectedCtrl =
      StreamController<bool>.broadcast();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  bool _disposed = false;
  int _reconnectAttempt = 0;
  int _hostIndex = 0;
  int _seq = 1;
  int _connectSeq = 0;
  DateTime _lastServerActivity = DateTime.now();

  LiveWsClient({
    required this.roomId,
    this.uid = 0,
    this.token = '',
    this.wsUrls = const ['wss://broadcastlv.chat.bilibili.com:443/sub'],
    this.buvid3 = '',
  });

  Stream<LiveDanmakuEvent> get events => _eventsCtrl.stream;
  Stream<bool> get connected => _connectedCtrl.stream;

  Future<void> connect() async {
    if (_disposed || roomId <= 0) return;
    final seq = ++_connectSeq;
    _cleanupSocket();
    final urls = wsUrls.isNotEmpty
        ? wsUrls
        : const ['wss://broadcastlv.chat.bilibili.com:443/sub'];
    final target = urls[_hostIndex % urls.length];

    try {
      final ws = await WebSocket.connect(
        target,
        headers: {
          'Origin': 'https://live.bilibili.com',
          'User-Agent': BiliConstants.userAgent,
        },
      ).timeout(const Duration(seconds: 10));

      if (_disposed || seq != _connectSeq) {
        unawaited(ws.close().catchError((_) {}));
        return;
      }

      _socket = ws;
      _reconnectAttempt = 0;
      _lastServerActivity = DateTime.now();
      if (!_connectedCtrl.isClosed) {
        _connectedCtrl.add(true);
      }

      _socketSub = ws.listen(
        _onData,
        onError: (_) {
          if (!_disposed && seq == _connectSeq) _scheduleReconnect();
        },
        onDone: () {
          if (!_disposed && seq == _connectSeq) _scheduleReconnect();
        },
        cancelOnError: true,
      );

      // Send auth handshake packet (op = 7, protover = 2 for native zlib)
      final authPayload = <String, dynamic>{
        'uid': uid,
        'roomid': roomId,
        'protover': 2,
        'platform': 'web',
        'type': 2,
        if (token.isNotEmpty) 'key': token,
        if (buvid3.isNotEmpty) 'buvid': buvid3,
      };
      _sendPacket(op: 7, body: utf8.encode(jsonEncode(authPayload)));

      // 30-second keepalive heartbeat (op = 2) with 70s liveness watchdog
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (_disposed || seq != _connectSeq) return;
        if (DateTime.now().difference(_lastServerActivity) >
            const Duration(seconds: 70)) {
          _scheduleReconnect();
          return;
        }
        if (_socket?.readyState == WebSocket.open) {
          _sendPacket(op: 2, body: utf8.encode('[object Object]'));
        } else {
          _scheduleReconnect();
        }
      });
    } catch (_) {
      if (!_disposed && seq == _connectSeq) {
        _scheduleReconnect();
      }
    }
  }

  void _sendPacket({required int op, required List<int> body}) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) return;
    final totalLen = 16 + body.length;
    final buf = Uint8List(totalLen);
    final bd = ByteData.view(buf.buffer);
    bd.setUint32(0, totalLen, Endian.big);
    bd.setUint16(4, 16, Endian.big);
    bd.setUint16(6, 1, Endian.big);
    bd.setUint32(8, op, Endian.big);
    bd.setUint32(12, _seq++, Endian.big);
    buf.setRange(16, totalLen, body);
    try {
      ws.add(buf);
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onData(dynamic raw) {
    if (_disposed) return;
    if (raw is List<int>) {
      _parsePacketBuffer(
        raw is Uint8List ? raw : Uint8List.fromList(raw),
      );
    }
  }

  void _parsePacketBuffer(Uint8List bytes, {int depth = 0}) {
    if (depth > 4) return;
    int offset = 0;
    while (offset + 16 <= bytes.length) {
      final bd = ByteData.view(
        bytes.buffer,
        bytes.offsetInBytes + offset,
        16,
      );
      final packetLen = bd.getUint32(0, Endian.big);
      final headerLen = bd.getUint16(4, Endian.big);
      final protoVer = bd.getUint16(6, Endian.big);
      final op = bd.getUint32(8, Endian.big);

      if (packetLen < headerLen ||
          headerLen < 16 ||
          offset + packetLen > bytes.length) {
        break;
      }

      final body = Uint8List.sublistView(
        bytes,
        offset + headerLen,
        offset + packetLen,
      );
      offset += packetLen;

      if (op == 8) {
        // Auth handshake ACK
        _lastServerActivity = DateTime.now();
        continue;
      }

      if (op == 3) {
        // Popularity heartbeat reply ACK
        _lastServerActivity = DateTime.now();
        continue;
      }

      if (op == 5) {
        _lastServerActivity = DateTime.now();
        if (protoVer == 2) {
          try {
            final inflated = zlib.decode(body);
            _parsePacketBuffer(
              inflated is Uint8List ? inflated : Uint8List.fromList(inflated),
              depth: depth + 1,
            );
          } catch (_) {}
        } else if (protoVer == 0 || protoVer == 1) {
          _handleJsonCommand(body);
        }
      }
    }
  }

  void _handleJsonCommand(Uint8List body) {
    if (_disposed || _eventsCtrl.isClosed) return;
    try {
      final text = utf8.decode(body, allowMalformed: true);
      final json = jsonDecode(text);
      if (json is! Map) return;
      final cmd = (json['cmd']?.toString() ?? '').split(':').first;
      final now = DateTime.now();

      switch (cmd) {
        case 'DANMU_MSG':
          final info = json['info'];
          if (info is! List || info.length < 3) return;
          final meta = info[0] is List ? info[0] as List : const [];
          final msg = info[1]?.toString().trim() ?? '';
          if (msg.isEmpty) return;
          final user = info[2] is List ? info[2] as List : const [];
          final uid = user.isNotEmpty ? (user[0] as num?)?.toInt() ?? 0 : 0;
          final uname = user.length > 1 ? user[1]?.toString() ?? '' : '';
          final colorVal = meta.length > 3 ? (meta[3] as num?)?.toInt() ?? 0xFFFFFF : 0xFFFFFF;
          String emoteUrl = '';
          if (meta.length > 13 && meta[13] is Map) {
            emoteUrl = FormatUtils.normalizeUrl((meta[13] as Map)['url']?.toString());
          }
          String medalName = '';
          int medalLevel = 0;
          if (info.length > 3 && info[3] is List && (info[3] as List).length >= 2) {
            final m = info[3] as List;
            medalLevel = (m[0] as num?)?.toInt() ?? 0;
            medalName = m[1]?.toString() ?? '';
          }
          final guardLv = info.length > 7 ? (info[7] as num?)?.toInt() ?? 0 : 0;
          _eventsCtrl.add(
            LiveDanmakuEvent(
              type: LiveDanmakuEventType.danmaku,
              uid: uid,
              uname: uname,
              text: msg,
              color: 0xFF000000 | (colorVal & 0xFFFFFF),
              fansMedalName: medalName,
              fansMedalLevel: medalLevel,
              emoteUrl: emoteUrl,
              guardLevel: guardLv,
              timestamp: now,
            ),
          );

        case 'SEND_GIFT':
          final data = json['data'];
          if (data is! Map) return;
          final uname = data['uname']?.toString() ?? '';
          final giftName = data['giftName']?.toString() ?? '';
          final numCount = (data['num'] as num?)?.toInt() ?? 1;
          final action = data['action']?.toString() ?? '投喂';
          if (uname.isEmpty || giftName.isEmpty) return;
          _eventsCtrl.add(
            LiveDanmakuEvent(
              type: LiveDanmakuEventType.gift,
              uid: (data['uid'] as num?)?.toInt() ?? 0,
              uname: uname,
              giftName: giftName,
              giftNum: numCount,
              text: '$action $giftName ×$numCount',
              timestamp: now,
            ),
          );

        case 'SUPER_CHAT_MESSAGE':
          final data = json['data'];
          if (data is! Map) return;
          final userInfo = data['user_info'] is Map
              ? data['user_info'] as Map
              : const {};
          final uname = userInfo['uname']?.toString() ?? '';
          final msg = data['message']?.toString().trim() ?? '';
          final price = (data['price'] as num?)?.toInt() ?? 30;
          final bgHex = (data['background_price_color']?.toString() ?? '#2A60B2')
              .replaceFirst('#', '');
          final bgCol = int.tryParse(bgHex, radix: 16) ?? 0x2A60B2;
          _eventsCtrl.add(
            LiveDanmakuEvent(
              type: LiveDanmakuEventType.superChat,
              uid: (data['uid'] as num?)?.toInt() ?? 0,
              uname: uname,
              text: msg,
              priceCny: price,
              color: 0xFF000000 | (bgCol & 0xFFFFFF),
              timestamp: now,
            ),
          );

        case 'GUARD_BUY':
          final data = json['data'];
          if (data is! Map) return;
          final uname = data['username']?.toString() ?? '';
          final giftName = data['gift_name']?.toString() ?? '舰长';
          final guardLv = (data['guard_level'] as num?)?.toInt() ?? 3;
          _eventsCtrl.add(
            LiveDanmakuEvent(
              type: LiveDanmakuEventType.guard,
              uid: (data['uid'] as num?)?.toInt() ?? 0,
              uname: uname,
              giftName: giftName,
              guardLevel: guardLv,
              text: '开通了 $giftName',
              timestamp: now,
            ),
          );

        case 'ONLINE_RANK_COUNT':
        case 'WATCHED_CHANGE':
          final data = json['data'];
          if (data is! Map) return;
          final count = (data['count'] as num?)?.toInt() ??
              (data['num'] as num?)?.toInt() ??
              0;
          if (count > 0) {
            _eventsCtrl.add(
              LiveDanmakuEvent(
                type: LiveDanmakuEventType.onlineCount,
                onlineCount: count,
                timestamp: now,
              ),
            );
          }
      }
    } catch (_) {}
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _cleanupSocket();
    if (!_connectedCtrl.isClosed) _connectedCtrl.add(false);
    _reconnectTimer?.cancel();
    _hostIndex++;
    final delaySec = (2 << _reconnectAttempt.clamp(0, 4)).clamp(2, 30);
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (!_disposed) connect();
    });
  }

  void _cleanupSocket() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final sub = _socketSub;
    _socketSub = null;
    if (sub != null) {
      unawaited(sub.cancel().catchError((_) {}));
    }
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        unawaited(ws.close().catchError((_) {}));
      } catch (_) {}
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _connectSeq++;
    _reconnectTimer?.cancel();
    _cleanupSocket();
    _eventsCtrl.close();
    _connectedCtrl.close();
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:path_provider/path_provider.dart';
import '../constants/bili_constants.dart';
import 'wbi_signer.dart';

class BiliApiException implements Exception {
  final int code;
  final String message;

  const BiliApiException(this.code, this.message);

  @override
  String toString() => 'BiliApiException($code): $message';
}

class BiliHttpClient {
  BiliHttpClient._();
  static final BiliHttpClient instance = BiliHttpClient._();

  Dio? _dio;
  CookieJar? _cookieJar;
  final WbiSigner wbiSigner = WbiSigner();
  bool _localInitialized = false;
  bool _baseCookiesReady = false;
  int _sessionGen = 0;
  int _wbiGen = 0;
  Future<void>? _localInitFuture;
  Future<void>? _baseCookiesFuture;
  Future<void>? _wbiFuture;

  Dio _createDio(CookieJar jar) {
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 12),
        headers: {
          'User-Agent': BiliConstants.userAgent,
          'Referer': BiliConstants.referer,
          'Accept': 'application/json, text/plain, */*',
          'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
        },
      ),
    );
    client.interceptors.add(CookieManager(jar));
    return client;
  }

  /// Safe non-late accessors: lazily return a valid in-memory instance even if
  /// touched before [initLocal] completes, preventing LateInitializationError.
  CookieJar get cookieJar => _cookieJar ??= CookieJar();

  Dio get dio => _dio ??= _createDio(cookieJar);

  bool get isLocalInitialized => _localInitialized;

  /// Fast local-only initialization (PersistCookieJar + Dio, zero network I/O).
  /// Safe to await before [runApp] and deduplicated across concurrent callers.
  Future<void> initLocal({bool useMemoryCookieJar = false}) {
    if (_localInitialized) return Future<void>.value();
    return _localInitFuture ??=
        _runInitLocal(useMemoryCookieJar: useMemoryCookieJar);
  }

  Future<void> _runInitLocal({required bool useMemoryCookieJar}) async {
    try {
      CookieJar jar;
      if (useMemoryCookieJar) {
        jar = CookieJar();
      } else {
        try {
          final supportDir = await getApplicationSupportDirectory();
          final cookieDir =
              Directory('${supportDir.path}${Platform.pathSeparator}cookies');
          if (!await cookieDir.exists()) {
            await cookieDir.create(recursive: true);
          }
          jar = PersistCookieJar(
            ignoreExpires: false,
            storage: FileStorage(cookieDir.path),
          );
        } catch (_) {
          // Graceful fallback in headless test environments without path_provider
          jar = CookieJar();
        }
      }

      _cookieJar = jar;
      _dio = _createDio(jar);
      _localInitialized = true;
    } finally {
      _localInitFuture = null;
    }
  }

  /// Backward-compatible full initialization (local storage + base cookies).
  Future<void> init({bool useMemoryCookieJar = false}) async {
    await initLocal(useMemoryCookieJar: useMemoryCookieJar);
    await ensureBaseCookies();
  }

  /// Ensures anonymous session cookies (buvid3 / buvid4 / b_nut) exist so public Web APIs succeed.
  /// Concurrent callers share a single in-flight bootstrap request.
  Future<void> ensureBaseCookies() async {
    await initLocal();
    if (_baseCookiesReady) return;
    await (_baseCookiesFuture ??= _runEnsureBaseCookies());
  }

  Future<void> _runEnsureBaseCookies() async {
    final gen = _sessionGen;
    try {
      final uri = Uri.parse('https://www.bilibili.com');
      final existing = await cookieJar.loadForRequest(uri);
      if (gen != _sessionGen) return;
      final hasBuvid3 = existing.any((c) => c.name == 'buvid3');
      final hasBnut = existing.any((c) => c.name == 'b_nut');
      if (hasBuvid3 && hasBnut) {
        _baseCookiesReady = true;
        return;
      }

      if (!hasBuvid3 || !hasBnut) {
        try {
          await dio.get(
            'https://www.bilibili.com/',
            options: Options(
              sendTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 6),
              responseType: ResponseType.plain,
              headers: {'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8'},
            ),
          );
        } catch (_) {}
      }
      if (gen != _sessionGen) return;
      final afterHome = await cookieJar.loadForRequest(uri);
      if (gen != _sessionGen) return;
      if (!afterHome.any((c) => c.name == 'buvid3')) {
        final res = await dio.get(
          '${BiliConstants.apiBase}/x/frontend/finger/spi',
          options: Options(
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 6),
          ),
        );
        if (gen != _sessionGen) return;
        final data = res.data;
        if (data is Map && data['code'] == 0 && data['data'] is Map) {
          final b3 = data['data']['b_3']?.toString();
          final b4 = data['data']['b_4']?.toString();
          final newCookies = <Cookie>[];
          if (b3 != null && b3.isNotEmpty) {
            newCookies.add(Cookie('buvid3', b3)
              ..domain = '.bilibili.com'
              ..path = '/');
          }
          if (b4 != null && b4.isNotEmpty) {
            newCookies.add(Cookie('buvid4', b4)
              ..domain = '.bilibili.com'
              ..path = '/');
          }
          if (newCookies.isNotEmpty && gen == _sessionGen) {
            await cookieJar.saveFromResponse(uri, newCookies);
          }
        }
      }
      if (gen != _sessionGen) return;
      final finalCookies = await cookieJar.loadForRequest(uri);
      if (gen == _sessionGen && finalCookies.any((c) => c.name == 'buvid3')) {
        _baseCookiesReady = true;
      }
    } catch (_) {
      // Non-fatal; subsequent requests still proceed.
    } finally {
      if (gen == _sessionGen) {
        _baseCookiesFuture = null;
      }
    }
  }

  Future<void> ensureWbiKeys({bool force = false}) async {
    await initLocal();
    if (!force && wbiSigner.hasValidKeys) return;
    if (!force && _wbiFuture != null) {
      await _wbiFuture;
      return;
    }
    final gen = ++_wbiGen;
    final future = _runEnsureWbiKeys(gen);
    _wbiFuture = future;
    await future;
  }

  Future<void> _runEnsureWbiKeys(int gen) async {
    try {
      final res = await dio.get('${BiliConstants.apiBase}/x/web-interface/nav');
      if (gen != _wbiGen) return;
      final data = res.data;
      if (data is Map && data['data'] is Map) {
        final wbiImg = data['data']['wbi_img'];
        if (wbiImg is Map) {
          final imgUrl = wbiImg['img_url']?.toString() ?? '';
          final subUrl = wbiImg['sub_url']?.toString() ?? '';
          if (imgUrl.isNotEmpty && subUrl.isNotEmpty) {
            wbiSigner.updateKeysFromUrls(imgUrl, subUrl);
          }
        }
      }
    } catch (_) {
    } finally {
      if (gen == _wbiGen) {
        _wbiFuture = null;
      }
    }
  }

  Future<String?> getCookieValue(String name) async {
    await initLocal();
    final cookies =
        await cookieJar.loadForRequest(Uri.parse('https://api.bilibili.com'));
    for (final c in cookies) {
      if (c.name == name) return c.value;
    }
    return null;
  }

  Future<String?> getCsrf() => getCookieValue('bili_jct');

  Future<bool> hasLoginCookie() async {
    final sess = await getCookieValue('SESSDATA');
    return sess != null && sess.isNotEmpty;
  }

  Future<String> getCookieHeader() async {
    await initLocal();
    final cookies =
        await cookieJar.loadForRequest(Uri.parse('https://api.bilibili.com'));
    return cookies.map((c) => '${c.name}=${c.value}').join('; ');
  }

  Future<void> clearSession() async {
    await initLocal();
    _sessionGen++;
    _wbiGen++;
    _baseCookiesReady = false;
    _baseCookiesFuture = null;
    _wbiFuture = null;
    await cookieJar.deleteAll();
    await ensureBaseCookies();
    await ensureWbiKeys(force: true);
  }

  Future<Map<String, dynamic>> getJson(
    String url, {
    Map<String, dynamic>? params,
    bool signWbi = false,
    Map<String, dynamic>? headers,
  }) async {
    await initLocal();
    await ensureBaseCookies();
    Map<String, dynamic>? queryParams = params;
    if (signWbi) {
      await ensureWbiKeys();
      queryParams = wbiSigner.signParams(params ?? const {});
    }
    final res = await dio.get(
      url,
      queryParameters: queryParams,
      options: headers != null ? Options(headers: headers) : null,
    );
    try {
      return _unwrapJson(res.data);
    } on BiliApiException catch (e) {
      // Auto-recover once when daily WBI keys rotate (-352 / -403)
      if (signWbi && (e.code == -352 || e.code == -403)) {
        await ensureWbiKeys(force: true);
        final retryParams = wbiSigner.signParams(params ?? const {});
        final retryRes = await dio.get(
          url,
          queryParameters: retryParams,
          options: headers != null ? Options(headers: headers) : null,
        );
        return _unwrapJson(retryRes.data);
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> postForm(
    String url, {
    required Map<String, dynamic> data,
    bool includeCsrf = true,
    Map<String, dynamic>? headers,
  }) async {
    await initLocal();
    await ensureBaseCookies();
    final payload = Map<String, dynamic>.from(data);
    if (includeCsrf && !payload.containsKey('csrf')) {
      final csrf = await getCsrf();
      if (csrf == null || csrf.isEmpty) {
        throw const BiliApiException(-101, '请先登录哔哩哔哩账号');
      }
      payload['csrf'] = csrf;
    }
    final postHeaders = <String, dynamic>{
      'Origin': BiliConstants.origin,
      ...?headers,
    };
    final res = await dio.post(
      url,
      data: payload,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: postHeaders,
      ),
    );
    return _unwrapJson(res.data);
  }

  Map<String, dynamic> _unwrapJson(dynamic raw) {
    dynamic decoded = raw;
    if (decoded is String) {
      final trimmed = decoded.trim();
      if (trimmed.startsWith('{')) {
        try {
          decoded = jsonDecode(trimmed);
        } catch (_) {}
      }
    }
    if (decoded is! Map) {
      throw const BiliApiException(-1, '服务端返回数据格式异常');
    }
    final map = Map<String, dynamic>.from(decoded);
    final code = (map['code'] as num?)?.toInt() ?? 0;
    if (code != 0) {
      final msg = map['message']?.toString() ?? map['msg']?.toString() ?? '请求失败';
      throw BiliApiException(code, msg);
    }
    return map;
  }
}

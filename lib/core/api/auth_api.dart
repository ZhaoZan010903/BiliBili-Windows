import '../constants/bili_constants.dart';
import '../utils/rsa_encryptor.dart';
import '../../models/user_models.dart';
import 'bili_http_client.dart';

class BiliCaptchaSession {
  final String token;
  final String gt;
  final String challenge;

  const BiliCaptchaSession({
    required this.token,
    required this.gt,
    required this.challenge,
  });
}

class PasswordLoginResult {
  final bool success;
  final String message;
  final String? verifyUrl;

  const PasswordLoginResult({
    required this.success,
    required this.message,
    this.verifyUrl,
  });
}

class AuthApi {
  AuthApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;

  static const Map<String, String> _passportHeaders = {
    'Referer': 'https://passport.bilibili.com/login',
    'Origin': 'https://passport.bilibili.com',
  };

  /// Generates an official Bilibili Web QR code login session.
  static Future<QrLoginData> generateQrCode() async {
    final json = await _client.getJson(
      '${BiliConstants.passportBase}/x/passport-login/web/qrcode/generate',
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    return QrLoginData(
      url: data['url']?.toString() ?? '',
      qrcodeKey: data['qrcode_key']?.toString() ?? '',
    );
  }

  /// Polls the QR login status. Upon success (code == 0), Dio CookieManager
  /// automatically persists official session cookies (SESSDATA, bili_jct, DedeUserID).
  static Future<QrPollResult> pollQrCode(String qrcodeKey) async {
    final json = await _client.getJson(
      '${BiliConstants.passportBase}/x/passport-login/web/qrcode/poll',
      params: {'qrcode_key': qrcodeKey},
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    final code = (data['code'] as num?)?.toInt() ?? -1;
    final message = data['message']?.toString() ?? '';

    switch (code) {
      case 0:
        await _client.ensureWbiKeys(force: true);
        return const QrPollResult(status: QrPollStatus.success, message: '登录成功');
      case 86101:
        return const QrPollResult(status: QrPollStatus.waiting, message: '请使用哔哩哔哩手机端扫码');
      case 86090:
        return const QrPollResult(status: QrPollStatus.scanned, message: '已扫码，请在手机端确认登录');
      case 86038:
        return const QrPollResult(status: QrPollStatus.expired, message: '二维码已失效，请点击刷新');
      default:
        return QrPollResult(
          status: QrPollStatus.error,
          message: message.isNotEmpty ? message : '扫码状态异常($code)',
        );
    }
  }

  /// Requests official Bilibili Geetest captcha session for human verification.
  static Future<BiliCaptchaSession> fetchLoginCaptcha() async {
    final json = await _client.getJson(
      '${BiliConstants.passportBase}/x/passport-login/captcha',
      params: {'source': 'main_web'},
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    final geetest = data['geetest'] is Map
        ? Map<String, dynamic>.from(data['geetest'])
        : const <String, dynamic>{};
    return BiliCaptchaSession(
      token: data['token']?.toString() ?? '',
      gt: geetest['gt']?.toString() ?? '',
      challenge: geetest['challenge']?.toString() ?? '',
    );
  }

  /// Fetches official RSA public key & salt hash for password encryption.
  static Future<({String hash, String key})> fetchRsaPublicKey() async {
    final json = await _client.getJson(
      '${BiliConstants.passportBase}/x/passport-login/web/key',
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    return (
      hash: data['hash']?.toString() ?? '',
      key: data['key']?.toString() ?? '',
    );
  }

  /// Official Bilibili Web Account + Password Login after user completes human Geetest verification.
  static Future<PasswordLoginResult> loginWithPassword({
    required String username,
    required String password,
    required String token,
    required String challenge,
    required String validate,
    required String seccode,
  }) async {
    final rsa = await fetchRsaPublicKey();
    final encryptedPwd = RsaEncryptor.encryptPkcs1Base64(
      rsa.key,
      '${rsa.hash}$password',
    );

    final json = await _client.postForm(
      '${BiliConstants.passportBase}/x/passport-login/web/login',
      includeCsrf: false,
      headers: _passportHeaders,
      data: {
        'username': username.trim(),
        'password': encryptedPwd,
        'keep': 0,
        'token': token,
        'challenge': challenge,
        'validate': validate,
        'seccode': seccode,
        'source': 'main-fe-header',
        'go_url': 'https://www.bilibili.com',
      },
    );

    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : const <String, dynamic>{};
    final status = (data['status'] as num?)?.toInt() ?? -1;
    final msg = data['message']?.toString() ?? '';

    if (status == 0) {
      await _client.ensureWbiKeys(force: true);
      return const PasswordLoginResult(success: true, message: '登录成功');
    }
    if (status == 2) {
      return PasswordLoginResult(
        success: false,
        message: '新设备登录需安全验证，请在浏览器完成二次验证或改用扫码登录',
        verifyUrl: data['url']?.toString(),
      );
    }
    return PasswordLoginResult(
      success: false,
      message: msg.isNotEmpty ? msg : '账号或密码错误（状态码 $status）',
    );
  }

  /// Sends official SMS login code after user completes human Geetest verification.
  static Future<String> sendSmsCode({
    required int cid,
    required String tel,
    required String token,
    required String challenge,
    required String validate,
    required String seccode,
  }) async {
    final json = await _client.postForm(
      '${BiliConstants.passportBase}/x/passport-login/web/sms/send',
      includeCsrf: false,
      headers: _passportHeaders,
      data: {
        'cid': cid,
        'tel': tel.trim(),
        'source': 'main-fe-header',
        'token': token,
        'challenge': challenge,
        'validate': validate,
        'seccode': seccode,
      },
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    return data['captcha_key']?.toString() ?? '';
  }

  /// Completes official SMS code login.
  static Future<PasswordLoginResult> loginWithSms({
    required int cid,
    required String tel,
    required String code,
    required String captchaKey,
  }) async {
    final json = await _client.postForm(
      '${BiliConstants.passportBase}/x/passport-login/web/login/sms',
      includeCsrf: false,
      headers: _passportHeaders,
      data: {
        'cid': cid,
        'tel': tel.trim(),
        'code': code.trim(),
        'source': 'main-fe-header',
        'captcha_key': captchaKey,
        'go_url': 'https://www.bilibili.com',
        'keep': true,
      },
    );
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : const <String, dynamic>{};
    final status = (data['status'] as num?)?.toInt() ?? -1;
    if (status == 0) {
      await _client.ensureWbiKeys(force: true);
      return const PasswordLoginResult(success: true, message: '短信登录成功');
    }
    return PasswordLoginResult(
      success: false,
      message: data['message']?.toString() ?? '短信登录失败（状态码 $status）',
    );
  }

  /// Fetches the current authenticated user's profile and refreshes WBI keys.
  /// Returns `null` ONLY when the server explicitly reports `isLogin == false`;
  /// network/timeout errors propagate so callers do not falsely log the user out.
  static Future<BiliUser?> fetchCurrentUser() async {
    await _client.initLocal();
    final res = await _client.dio.get(
      '${BiliConstants.apiBase}/x/web-interface/nav',
    );
    final raw = res.data;
    if (raw is! Map) {
      throw const BiliApiException(-1, '用户信息返回格式异常');
    }
    final data = raw['data'];
    if (data is! Map) {
      final code = (raw['code'] as num?)?.toInt() ?? 0;
      if (code == -101) return null;
      throw const BiliApiException(-1, '用户信息数据缺失');
    }
    final map = Map<String, dynamic>.from(data);

    final wbiImg = map['wbi_img'];
    if (wbiImg is Map) {
      final img = wbiImg['img_url']?.toString() ?? '';
      final sub = wbiImg['sub_url']?.toString() ?? '';
      if (img.isNotEmpty && sub.isNotEmpty) {
        _client.wbiSigner.updateKeysFromUrls(img, sub);
      }
    }

    final isLogin = map['isLogin'] == true;
    if (!isLogin) return null;

    var user = BiliUser.fromNavJson(map);
    try {
      final statRes = await _client.getJson(
        '${BiliConstants.apiBase}/x/web-interface/nav/stat',
      );
      final statData = statRes['data'];
      if (statData is Map) {
        user = user.copyWith(
          following: (statData['following'] as num?)?.toInt() ?? 0,
          follower: (statData['follower'] as num?)?.toInt() ?? 0,
          dynamicCount: (statData['dynamic_count'] as num?)?.toInt() ?? 0,
        );
      }
    } catch (_) {}
    return user;
  }

  static Future<void> logout() async {
    try {
      final csrf = await _client.getCsrf();
      if (csrf != null && csrf.isNotEmpty) {
        await _client.postForm(
          '${BiliConstants.passportBase}/login/exit/v2',
          data: {'biliCSRF': csrf},
          includeCsrf: false,
          headers: _passportHeaders,
        );
      }
    } catch (_) {}
    await _client.clearSession();
  }
}

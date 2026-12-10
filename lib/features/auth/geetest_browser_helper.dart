import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/auth_api.dart';

class GeetestHumanResult {
  final String validate;
  final String seccode;

  const GeetestHumanResult({required this.validate, required this.seccode});
}

/// Cancellation handle allowing callers (e.g. closing the login dialog) to
/// tear down the temporary loopback verification server immediately.
class GeetestCancelToken {
  bool _cancelled = false;
  final List<VoidCallback> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<VoidCallback>.of(_listeners);
    _listeners.clear();
    for (final fn in snapshot) {
      try {
        fn();
      } catch (_) {}
    }
  }

  void addListener(VoidCallback listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }
}

/// Opens Bilibili's official Geetest human verification widget in the user's own
/// default browser on a local ephemeral loopback port so the user completes the
/// verification directly (zero automation / zero bypass).
class GeetestBrowserHelper {
  GeetestBrowserHelper._();

  static Future<GeetestHumanResult?> requestHumanVerification(
    BiliCaptchaSession session, {
    Duration timeout = const Duration(minutes: 3),
    GeetestCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) return null;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final completer = Completer<GeetestHumanResult?>();
    final port = server.port;

    void onCancelled() {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }

    cancelToken?.addListener(onCancelled);
    StreamSubscription<HttpRequest>? sub;

    try {
      if (cancelToken?.isCancelled == true) return null;

      final html = _buildVerificationHtml(
        gt: session.gt,
        challenge: session.challenge,
      );

      sub = server.listen((HttpRequest req) async {
        try {
          if (req.uri.path == '/callback' && req.method == 'POST') {
            final body = await utf8.decoder.bind(req).join();
            final map = jsonDecode(body) as Map<String, dynamic>;
            final validate = map['validate']?.toString() ?? '';
            final seccode = map['seccode']?.toString() ?? '';
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write('{"ok":true}');
            await req.response.close();
            if (!completer.isCompleted &&
                validate.isNotEmpty &&
                seccode.isNotEmpty) {
              completer.complete(
                GeetestHumanResult(validate: validate, seccode: seccode),
              );
            }
            return;
          }

          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.html
            ..write(html);
          await req.response.close();
        } catch (_) {
          try {
            req.response.statusCode = HttpStatus.internalServerError;
            await req.response.close();
          } catch (_) {}
        }
      });

      final url = Uri.parse('http://127.0.0.1:$port/');
      final launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched || cancelToken?.isCancelled == true) {
        return null;
      }

      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      cancelToken?.removeListener(onCancelled);
      try {
        await sub?.cancel();
      } catch (_) {}
      try {
        await server.close(force: true);
      } catch (_) {}
    }
  }

  static String _buildVerificationHtml({
    required String gt,
    required String challenge,
  }) {
    final safeGt = jsonEncode(gt);
    final safeChallenge = jsonEncode(challenge);
    return '''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8" />
<title>BILIBILI 安全验证</title>
<script src="https://static.geetest.com/static/js/gt.0.4.9.js"></script>
<style>
  body {
    margin: 0; height: 100vh; display: flex; align-items: center; justify-content: center;
    background: #F6F7F8; font-family: "Microsoft YaHei UI", sans-serif; color: #18191C;
  }
  .card {
    background: #fff; padding: 30px 36px; border-radius: 12px; width: 340px;
    box-shadow: 0 8px 30px rgba(0,0,0,0.08); text-align: center;
  }
  h2 { margin: 0 0 8px; color: #FF6699; font-size: 20px; letter-spacing: 1px; }
  p { margin: 0 0 22px; color: #61666D; font-size: 13px; }
  #captcha { display: flex; justify-content: center; min-height: 44px; }
  #status { margin-top: 16px; font-size: 13px; color: #00AEEC; }
</style>
</head>
<body>
  <div class="card">
    <h2>BILIBILI 登录安全验证</h2>
    <p>请完成下方官方极验验证，完成后将自动返回桌面端继续登录</p>
    <div id="captcha"></div>
    <div id="status">正在加载官方验证组件...</div>
  </div>
  <script>
    initGeetest({
      gt: $safeGt,
      challenge: $safeChallenge,
      offline: false,
      new_captcha: true,
      product: "float",
      width: "300px"
    }, function(captchaObj) {
      captchaObj.appendTo("#captcha");
      captchaObj.onReady(function() {
        document.getElementById("status").textContent = "请点击上方按钮完成人机验证";
      });
      captchaObj.onSuccess(function() {
        var res = captchaObj.getValidate();
        document.getElementById("status").textContent = "验证通过，正在返回 BILIBILI 客户端...";
        fetch("/callback", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            validate: res.geetest_validate,
            seccode: res.geetest_seccode
          })
        }).then(function() {
          document.getElementById("status").style.color = "#2AC864";
          document.getElementById("status").textContent = "验证已完成！请切回桌面客户端查看登录状态，可关闭本页。";
        });
      });
      captchaObj.onError(function(e) {
        document.getElementById("status").style.color = "#E23D3D";
        document.getElementById("status").textContent = "验证组件加载异常，请刷新重试。";
      });
    });
  </script>
</body>
</html>''';
  }
}

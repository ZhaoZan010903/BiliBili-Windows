import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/auth_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../models/user_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import 'geetest_browser_helper.dart';

/// Official-style BILIBILI Login Dialog supporting:
/// 1. 扫码登录 (QR Code)
/// 2. 密码登录 (Account/Phone/Email + Password via official RSA + user-completed Geetest)
/// 3. 短信登录 (Phone + SMS verification code)
class QrLoginDialog extends StatefulWidget {
  const QrLoginDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const QrLoginDialog(),
    );
  }

  @override
  State<QrLoginDialog> createState() => _QrLoginDialogState();
}

class _QrLoginDialogState extends State<QrLoginDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // QR tab state
  QrLoginData? _qrData;
  QrPollStatus _qrStatus = QrPollStatus.waiting;
  String _qrStatusText = '正在获取官方登录二维码...';
  bool _qrLoading = true;
  Timer? _pollTimer;

  // Password tab state
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePwd = true;
  bool _pwdSubmitting = false;
  String? _pwdError;
  String? _verifyUrl;

  // SMS tab state
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _smsCodeCtrl = TextEditingController();
  int _countryCid = 86;
  String _smsCaptchaKey = '';
  int _smsCountdown = 0;
  Timer? _smsTimer;
  bool _smsBusy = false;
  String? _smsError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadQr();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _smsTimer?.cancel();
    _tabController.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _smsCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadQr() async {
    _pollTimer?.cancel();
    setState(() {
      _qrLoading = true;
      _qrStatus = QrPollStatus.waiting;
      _qrStatusText = '正在获取官方登录二维码...';
    });

    try {
      final data = await AuthApi.generateQrCode();
      if (!mounted) return;
      setState(() {
        _qrData = data;
        _qrLoading = false;
        _qrStatusText = '打开 BILIBILI 手机 App 扫一扫登录';
      });
      _startPolling(data.qrcodeKey);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _qrLoading = false;
        _qrStatus = QrPollStatus.error;
        _qrStatusText = '二维码获取失败：$e';
      });
    }
  }

  void _startPolling(String qrcodeKey) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!mounted) return;
      try {
        final result = await AuthApi.pollQrCode(qrcodeKey);
        if (!mounted) return;
        setState(() {
          _qrStatus = result.status;
          _qrStatusText = result.message;
        });

        if (result.status == QrPollStatus.success) {
          _pollTimer?.cancel();
          await AppState.instance.refreshUser();
          if (mounted) Navigator.of(context).pop(true);
        } else if (result.status == QrPollStatus.expired) {
          _pollTimer?.cancel();
        }
      } catch (_) {}
    });
  }

  Future<void> _submitPasswordLogin() async {
    final user = _usernameCtrl.text.trim();
    final pwd = _passwordCtrl.text;
    if (user.isEmpty || pwd.isEmpty) {
      setState(() => _pwdError = '请输入账号（手机号或邮箱）和密码');
      return;
    }

    setState(() {
      _pwdSubmitting = true;
      _pwdError = '正在拉起浏览器安全验证，请在浏览器完成人机验证...';
      _verifyUrl = null;
    });

    try {
      final captcha = await AuthApi.fetchLoginCaptcha();
      final verified =
          await GeetestBrowserHelper.requestHumanVerification(captcha);
      if (!mounted) return;
      if (verified == null) {
        setState(() {
          _pwdSubmitting = false;
          _pwdError = '安全验证已取消或超时，请重试';
        });
        return;
      }

      setState(() => _pwdError = '验证通过，正在加密提交官方登录...');
      final res = await AuthApi.loginWithPassword(
        username: user,
        password: pwd,
        token: captcha.token,
        challenge: captcha.challenge,
        validate: verified.validate,
        seccode: verified.seccode,
      );
      if (!mounted) return;

      if (res.success) {
        await AppState.instance.refreshUser();
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() {
          _pwdSubmitting = false;
          _pwdError = res.message;
          _verifyUrl = res.verifyUrl;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pwdSubmitting = false;
        _pwdError = '登录失败：$e';
      });
    }
  }

  Future<void> _sendSms() async {
    final tel = _phoneCtrl.text.trim();
    if (tel.isEmpty) {
      setState(() => _smsError = '请输入手机号码');
      return;
    }
    setState(() {
      _smsBusy = true;
      _smsError = '请在弹出的浏览器中完成官方安全验证以发送短信...';
    });

    try {
      final captcha = await AuthApi.fetchLoginCaptcha();
      final verified =
          await GeetestBrowserHelper.requestHumanVerification(captcha);
      if (!mounted) return;
      if (verified == null) {
        setState(() {
          _smsBusy = false;
          _smsError = '安全验证未完成，请重试';
        });
        return;
      }

      final key = await AuthApi.sendSmsCode(
        cid: _countryCid,
        tel: tel,
        token: captcha.token,
        challenge: captcha.challenge,
        validate: verified.validate,
        seccode: verified.seccode,
      );
      if (!mounted) return;
      setState(() {
        _smsCaptchaKey = key;
        _smsBusy = false;
        _smsError = '短信验证码已发送，请查收';
        _smsCountdown = 60;
      });
      _smsTimer?.cancel();
      _smsTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _smsCountdown <= 1) {
          t.cancel();
          if (mounted) setState(() => _smsCountdown = 0);
        } else {
          setState(() => _smsCountdown--);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _smsBusy = false;
        _smsError = '发送验证码失败：$e';
      });
    }
  }

  Future<void> _submitSmsLogin() async {
    final tel = _phoneCtrl.text.trim();
    final code = _smsCodeCtrl.text.trim();
    if (tel.isEmpty || code.isEmpty || _smsCaptchaKey.isEmpty) {
      setState(() => _smsError = '请先获取验证码并填写完整');
      return;
    }
    setState(() {
      _smsBusy = true;
      _smsError = null;
    });
    try {
      final res = await AuthApi.loginWithSms(
        cid: _countryCid,
        tel: tel,
        code: code,
        captchaKey: _smsCaptchaKey,
      );
      if (!mounted) return;
      if (res.success) {
        await AppState.instance.refreshUser();
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() {
          _smsBusy = false;
          _smsError = res.message;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _smsBusy = false;
        _smsError = '短信登录失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SizedBox(
        width: 440,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  BiliBrandLogo(color: theme.colorScheme.primary, iconSize: 22),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: '扫码登录'),
                  Tab(text: '密码登录'),
                  Tab(text: '短信登录'),
                ],
              ),
              const Divider(height: 1),
              SizedBox(
                height: 318,
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildQrTab(theme),
                    _buildPasswordTab(theme),
                    _buildSmsTab(theme),
                  ],
                ),
              ),
              Text(
                '直连 passport.bilibili.com 官方认证，凭据仅加密存储在本地',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQrTab(ThemeData theme) {
    final isExpired = _qrStatus == QrPollStatus.expired;
    final isScanned = _qrStatus == QrPollStatus.scanned;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 196,
          height: 196,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isScanned ? BiliTheme.biliBlue : BiliTheme.lightDivider,
              width: isScanned ? 2 : 1,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (_qrLoading)
                const BiliTvLoadingIndicator(size: 38)
              else if (_qrData != null && _qrData!.url.isNotEmpty)
                QrImageView(
                  data: _qrData!.url,
                  version: QrVersions.auto,
                  size: 172,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF18191C),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF18191C),
                  ),
                )
              else
                const Icon(Icons.error_outline, size: 38, color: Colors.red),
              if (isExpired || isScanned)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isScanned
                              ? Icons.check_circle_outline
                              : Icons.refresh_rounded,
                          size: 36,
                          color: isScanned
                              ? BiliTheme.biliBlue
                              : BiliTheme.biliPink,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isScanned ? '请在手机上点击确认' : '二维码已过期',
                          style: const TextStyle(
                            color: Color(0xFF18191C),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (isExpired) ...[
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: _loadQr,
                            child: const Text('刷新二维码'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _qrStatusText,
          style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurface),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: _loadQr,
          icon: const Icon(Icons.refresh, size: 15),
          label: const Text('换一个二维码'),
        ),
      ],
    );
  }

  Widget _buildPasswordTab(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _usernameCtrl,
            decoration: const InputDecoration(
              labelText: '账号',
              hintText: '请输入手机号或邮箱',
              prefixIcon: Icon(Icons.person_outline, size: 18),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscurePwd,
            onSubmitted: (_) => _submitPasswordLogin(),
            decoration: InputDecoration(
              labelText: '密码',
              hintText: '请输入密码',
              prefixIcon: const Icon(Icons.lock_outline, size: 18),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePwd
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
              ),
            ),
          ),
          const SizedBox(height: 18),
          BiliPressScale(
            enabled: !_pwdSubmitting,
            onTap: _pwdSubmitting ? null : _submitPasswordLogin,
            child: FilledButton(
              onPressed: _pwdSubmitting ? null : _submitPasswordLogin,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(_pwdSubmitting ? '等待安全验证中...' : '安全验证并登录'),
            ),
          ),
          if (_pwdError != null) ...[
            const SizedBox(height: 12),
            Text(
              _pwdError!,
              style: TextStyle(
                fontSize: 12.5,
                color: _pwdSubmitting
                    ? BiliTheme.biliBlue
                    : theme.colorScheme.error,
              ),
            ),
          ],
          if (_verifyUrl != null && _verifyUrl!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(_verifyUrl!),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('在浏览器打开二次安全验证'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSmsTab(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 82,
                child: DropdownButtonFormField<int>(
                  initialValue: _countryCid,
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(horizontal: 10),
                  ),
                  items: const [
                    DropdownMenuItem(value: 86, child: Text('+86')),
                    DropdownMenuItem(value: 852, child: Text('+852')),
                    DropdownMenuItem(value: 886, child: Text('+886')),
                    DropdownMenuItem(value: 1, child: Text('+1')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _countryCid = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: '请输入手机号',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _smsCodeCtrl,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _submitSmsLogin(),
                  decoration: const InputDecoration(
                    hintText: '请输入短信验证码',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: (_smsBusy || _smsCountdown > 0) ? null : _sendSms,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(112, 42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  _smsCountdown > 0 ? '${_smsCountdown}s 后重发' : '获取验证码',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          BiliPressScale(
            enabled: !_smsBusy,
            onTap: _smsBusy ? null : _submitSmsLogin,
            child: FilledButton(
              onPressed: _smsBusy ? null : _submitSmsLogin,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(_smsBusy ? '处理中...' : '短信验证登录'),
            ),
          ),
          if (_smsError != null) ...[
            const SizedBox(height: 12),
            Text(
              _smsError!,
              style: TextStyle(
                fontSize: 12.5,
                color: _smsError!.contains('已发送')
                    ? const Color(0xFF2AC864)
                    : theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/auth_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/format_utils.dart';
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
    FocusManager.instance.primaryFocus?.unfocus();
    return showBiliDialog<bool>(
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
  final ScrollController _bodyScrollController = ScrollController();
  int _activeTabIndex = 0;
  bool _dialogClosed = false;
  GeetestCancelToken? _geetestToken;

  // QR tab state
  QrLoginData? _qrData;
  QrPollStatus _qrStatus = QrPollStatus.waiting;
  String _qrStatusText = '正在获取官方登录二维码...';
  bool _qrLoading = true;
  bool _pollingInFlight = false;
  Timer? _pollTimer;

  // Password tab state
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePwd = true;
  bool _pwdSubmitting = false;
  String? _pwdMessage;
  bool _pwdMessageIsInfo = false;
  String? _verifyUrl;

  // SMS tab state
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _smsCodeCtrl = TextEditingController();
  int _countryCid = 86;
  String _smsCaptchaKey = '';
  int _smsCountdown = 0;
  Timer? _smsTimer;
  bool _smsBusy = false;
  String? _smsMessage;
  bool _smsMessageIsInfo = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_onTabChanged);
    _loadQr();
  }

  void _onTabChanged() {
    final nextIdx = _tabController.index;
    if (nextIdx == _activeTabIndex) return;
    setState(() => _activeTabIndex = nextIdx);
    if (nextIdx != 0) {
      // Pause QR polling while user is on Password / SMS tabs
      _pollTimer?.cancel();
    } else if (_qrData != null &&
        !_qrLoading &&
        _qrStatus != QrPollStatus.expired &&
        _qrStatus != QrPollStatus.success) {
      _startPolling(_qrData!.qrcodeKey);
    }
  }

  @override
  void dispose() {
    _dialogClosed = true;
    _pollTimer?.cancel();
    _smsTimer?.cancel();
    _geetestToken?.cancel();
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _bodyScrollController.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _smsCodeCtrl.dispose();
    super.dispose();
  }

  void _closeDialog(bool result) {
    if (_dialogClosed || !mounted) return;
    _dialogClosed = true;
    _pollTimer?.cancel();
    _geetestToken?.cancel();
    Navigator.of(context).pop(result);
  }

  GeetestCancelToken _nextGeetestToken() {
    _geetestToken?.cancel();
    final token = GeetestCancelToken();
    _geetestToken = token;
    return token;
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
      if (!mounted || _dialogClosed) return;
      setState(() {
        _qrData = data;
        _qrLoading = false;
        _qrStatusText = '打开 BILIBILI 手机 App 扫一扫登录';
      });
      if (_activeTabIndex == 0) {
        _startPolling(data.qrcodeKey);
      }
    } catch (e) {
      if (!mounted || _dialogClosed) return;
      setState(() {
        _qrLoading = false;
        _qrStatus = QrPollStatus.error;
        _qrStatusText = '二维码获取失败：${FormatUtils.friendlyError(e)}';
      });
    }
  }

  void _startPolling(String qrcodeKey) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!mounted || _dialogClosed || _activeTabIndex != 0 || _pollingInFlight) {
        return;
      }
      _pollingInFlight = true;
      try {
        final result = await AuthApi.pollQrCode(qrcodeKey);
        if (!mounted || _dialogClosed) return;
        setState(() {
          _qrStatus = result.status;
          _qrStatusText = result.message;
        });

        if (result.status == QrPollStatus.success) {
          _pollTimer?.cancel();
          await AppState.instance.refreshUser();
          _closeDialog(true);
        } else if (result.status == QrPollStatus.expired) {
          _pollTimer?.cancel();
        }
      } catch (_) {
      } finally {
        _pollingInFlight = false;
      }
    });
  }

  Future<void> _submitPasswordLogin() async {
    if (_pwdSubmitting) return;
    final user = _usernameCtrl.text.trim();
    final pwd = _passwordCtrl.text;
    if (user.isEmpty || pwd.isEmpty) {
      setState(() {
        _pwdMessage = '请输入账号（手机号或邮箱）和密码';
        _pwdMessageIsInfo = false;
      });
      return;
    }

    final token = _nextGeetestToken();
    setState(() {
      _pwdSubmitting = true;
      _pwdMessage = '正在拉起浏览器安全验证，请在浏览器完成人机验证...';
      _pwdMessageIsInfo = true;
      _verifyUrl = null;
    });

    try {
      final captcha = await AuthApi.fetchLoginCaptcha();
      if (!mounted || _dialogClosed || token.isCancelled) return;
      final verified = await GeetestBrowserHelper.requestHumanVerification(
        captcha,
        cancelToken: token,
      );
      if (!mounted || _dialogClosed) return;
      if (verified == null) {
        setState(() {
          _pwdSubmitting = false;
          _pwdMessage = '安全验证已取消或超时，请重试';
          _pwdMessageIsInfo = false;
        });
        return;
      }

      setState(() {
        _pwdMessage = '验证通过，正在加密提交官方登录...';
        _pwdMessageIsInfo = true;
      });
      final res = await AuthApi.loginWithPassword(
        username: user,
        password: pwd,
        token: captcha.token,
        challenge: captcha.challenge,
        validate: verified.validate,
        seccode: verified.seccode,
      );
      if (!mounted || _dialogClosed) return;

      if (res.success) {
        await AppState.instance.refreshUser();
        _closeDialog(true);
      } else {
        setState(() {
          _pwdSubmitting = false;
          _pwdMessage = FormatUtils.safeText(res.message, '登录失败，请重试');
          _pwdMessageIsInfo = false;
          _verifyUrl = res.verifyUrl;
        });
      }
    } catch (e) {
      if (!mounted || _dialogClosed) return;
      setState(() {
        _pwdSubmitting = false;
        _pwdMessage = '登录失败：${FormatUtils.friendlyError(e)}';
        _pwdMessageIsInfo = false;
      });
    }
  }

  Future<void> _sendSms() async {
    if (_smsBusy || _smsCountdown > 0) return;
    final tel = _phoneCtrl.text.trim();
    if (tel.isEmpty) {
      setState(() {
        _smsMessage = '请输入手机号码';
        _smsMessageIsInfo = false;
      });
      return;
    }

    final token = _nextGeetestToken();
    setState(() {
      _smsBusy = true;
      _smsMessage = '请在弹出的浏览器中完成官方安全验证以发送短信...';
      _smsMessageIsInfo = true;
    });

    try {
      final captcha = await AuthApi.fetchLoginCaptcha();
      if (!mounted || _dialogClosed || token.isCancelled) return;
      final verified = await GeetestBrowserHelper.requestHumanVerification(
        captcha,
        cancelToken: token,
      );
      if (!mounted || _dialogClosed) return;
      if (verified == null) {
        setState(() {
          _smsBusy = false;
          _smsMessage = '安全验证未完成，请重试';
          _smsMessageIsInfo = false;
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
      if (!mounted || _dialogClosed) return;
      setState(() {
        _smsCaptchaKey = key;
        _smsBusy = false;
        _smsMessage = '验证码已发送，请查收短信';
        _smsMessageIsInfo = true;
        _smsCountdown = 60;
      });
      _smsTimer?.cancel();
      _smsTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _dialogClosed || _smsCountdown <= 1) {
          t.cancel();
          if (mounted && !_dialogClosed) setState(() => _smsCountdown = 0);
        } else {
          setState(() => _smsCountdown--);
        }
      });
    } catch (e) {
      if (!mounted || _dialogClosed) return;
      setState(() {
        _smsBusy = false;
        _smsMessage = '发送验证码失败：${FormatUtils.friendlyError(e)}';
        _smsMessageIsInfo = false;
      });
    }
  }

  Future<void> _submitSmsLogin() async {
    if (_smsBusy) return;
    final tel = _phoneCtrl.text.trim();
    final code = _smsCodeCtrl.text.trim();
    if (tel.isEmpty || code.isEmpty || _smsCaptchaKey.isEmpty) {
      setState(() {
        _smsMessage = '请先获取验证码并填写完整';
        _smsMessageIsInfo = false;
      });
      return;
    }
    setState(() {
      _smsBusy = true;
      _smsMessage = '正在提交短信验证登录...';
      _smsMessageIsInfo = true;
    });
    try {
      final res = await AuthApi.loginWithSms(
        cid: _countryCid,
        tel: tel,
        code: code,
        captchaKey: _smsCaptchaKey,
      );
      if (!mounted || _dialogClosed) return;
      if (res.success) {
        await AppState.instance.refreshUser();
        _closeDialog(true);
      } else {
        setState(() {
          _smsBusy = false;
          _smsMessage = FormatUtils.safeText(res.message, '短信登录失败');
          _smsMessageIsInfo = false;
        });
      }
    } catch (e) {
      if (!mounted || _dialogClosed) return;
      setState(() {
        _smsBusy = false;
        _smsMessage = '短信登录失败：${FormatUtils.friendlyError(e)}';
        _smsMessageIsInfo = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.85;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: maxDialogHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  BiliBrandLogo(color: theme.colorScheme.primary, iconSize: 22),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => _closeDialog(false),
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
              Flexible(
                child: Scrollbar(
                  controller: _bodyScrollController,
                  child: SingleChildScrollView(
                    controller: _bodyScrollController,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: AnimatedSize(
                      duration: BiliMotion.resolveDuration(
                        context,
                        BiliMotion.panel,
                      ),
                      curve: BiliMotion.easeOut,
                      alignment: Alignment.topCenter,
                      child: switch (_activeTabIndex) {
                        0 => _buildQrTab(theme),
                        1 => _buildPasswordTab(theme),
                        _ => _buildSmsTab(theme),
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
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
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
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
          textAlign: TextAlign.center,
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
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                tooltip: _obscurePwd ? '显示密码' : '隐藏密码',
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
          if (_pwdMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _pwdMessage!,
              style: TextStyle(
                fontSize: 12.5,
                color: _pwdMessageIsInfo
                    ? theme.colorScheme.primary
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
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          BiliPressScale(
            enabled: !_smsBusy,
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
          if (_smsMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _smsMessage!,
              style: TextStyle(
                fontSize: 12.5,
                color: _smsMessageIsInfo
                    ? BiliTheme.biliBlue
                    : theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

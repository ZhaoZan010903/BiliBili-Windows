import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/auth_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/format_utils.dart';
import '../../models/user_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import 'geetest_browser_helper.dart';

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
  final ScrollController _bodyScrollController = BiliScrollController();
  int _activeTabIndex = 0;
  int _prevTabIndex = 0;
  bool _dialogClosed = false;
  GeetestCancelToken? _geetestToken;

  // QR tab state
  QrLoginData? _qrData;
  QrPollStatus _qrStatus = QrPollStatus.waiting;
  static const _scanPrompt = '用哔哩哔哩手机客户端扫码';
  String _qrStatusText = '正在获取二维码…';
  bool _qrLoading = true;
  bool _pollingInFlight = false;
  int _qrGen = 0;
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
    _tabController = TabController(
      length: 3,
      vsync: this,
      animationDuration: const Duration(milliseconds: 200),
    )..addListener(_onTabChanged);
    _loadQr();
  }

  void _onTabChanged() {
    final nextIdx = _tabController.index;
    if (nextIdx == _activeTabIndex) return;
    setState(() {
      _prevTabIndex = _activeTabIndex;
      _activeTabIndex = nextIdx;
    });
    if (nextIdx != 0) {
      // Pause QR polling while user is on Password / SMS tabs
      _pollTimer?.cancel();
    } else if (_qrData != null &&
        !_qrLoading &&
        _qrStatus != QrPollStatus.expired &&
        _qrStatus != QrPollStatus.success) {
      _startPolling(_qrData!.qrcodeKey, _qrGen);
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
    final gen = ++_qrGen;
    _pollTimer?.cancel();
    _pollingInFlight = false;
    setState(() {
      _qrLoading = true;
      _qrData = null;
      _qrStatus = QrPollStatus.waiting;
      _qrStatusText = '正在获取二维码…';
    });

    try {
      final data = await AuthApi.generateQrCode();
      if (data.url.isEmpty || data.qrcodeKey.isEmpty) {
        throw const FormatException('二维码不完整');
      }
      if (!mounted || _dialogClosed || gen != _qrGen) return;
      setState(() {
        _qrData = data;
        _qrLoading = false;
        _qrStatusText = _scanPrompt;
      });
      if (_activeTabIndex == 0) {
        _startPolling(data.qrcodeKey, gen);
      }
    } catch (e) {
      if (!mounted || _dialogClosed || gen != _qrGen) return;
      setState(() {
        _qrLoading = false;
        _qrStatus = QrPollStatus.error;
        _qrStatusText = '二维码获取失败：${FormatUtils.friendlyError(e)}';
      });
    }
  }

  void _startPolling(String qrcodeKey, int gen) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!mounted ||
          _dialogClosed ||
          _activeTabIndex != 0 ||
          _pollingInFlight ||
          gen != _qrGen ||
          _qrData?.qrcodeKey != qrcodeKey) {
        return;
      }
      _pollingInFlight = true;
      try {
        final result = await AuthApi.pollQrCode(qrcodeKey);
        if (!mounted ||
            _dialogClosed ||
            gen != _qrGen ||
            _qrData?.qrcodeKey != qrcodeKey) {
          return;
        }
        setState(() {
          _qrStatus = result.status;
          if (result.status != QrPollStatus.waiting) {
            _qrStatusText = result.message;
          } else {
            _qrStatusText = _scanPrompt;
          }
        });

        if (result.status == QrPollStatus.success) {
          _pollTimer?.cancel();
          await AppState.instance.refreshUser();
          if (!mounted || _dialogClosed) return;
          _closeDialog(true);
        } else if (result.status == QrPollStatus.expired) {
          _pollTimer?.cancel();
        }
      } catch (_) {
      } finally {
        if (gen == _qrGen) {
          _pollingInFlight = false;
        }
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
      _pwdMessage = '请在浏览器中完成安全验证';
      _pwdMessageIsInfo = true;
      _verifyUrl = null;
    });

    var succeeded = false;
    try {
      final captcha = await AuthApi.fetchLoginCaptcha();
      if (!mounted || _dialogClosed || token.isCancelled) return;
      final verified = await GeetestBrowserHelper.requestHumanVerification(
        captcha,
        cancelToken: token,
      );
      if (!mounted || _dialogClosed || token.isCancelled) return;
      if (verified == null) {
        setState(() {
          _pwdMessage = '安全验证已取消或超时，请重试';
          _pwdMessageIsInfo = false;
        });
        return;
      }

      setState(() {
        _pwdMessage = '正在登录…';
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
        succeeded = true;
        await AppState.instance.refreshUser();
        if (!mounted || _dialogClosed) return;
        _closeDialog(true);
      } else {
        setState(() {
          _pwdMessage = FormatUtils.safeText(res.message, '登录失败，请重试');
          _pwdMessageIsInfo = false;
          _verifyUrl = res.verifyUrl;
        });
      }
    } catch (e) {
      if (!mounted || _dialogClosed) return;
      setState(() {
        _pwdMessage = '登录失败：${FormatUtils.friendlyError(e)}';
        _pwdMessageIsInfo = false;
      });
    } finally {
      if (!succeeded && mounted && !_dialogClosed && _pwdSubmitting) {
        setState(() => _pwdSubmitting = false);
      }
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
      _smsMessage = '请在浏览器中完成验证以获取短信验证码';
      _smsMessageIsInfo = true;
    });

    try {
      final captcha = await AuthApi.fetchLoginCaptcha();
      if (!mounted || _dialogClosed || token.isCancelled) return;
      final verified = await GeetestBrowserHelper.requestHumanVerification(
        captcha,
        cancelToken: token,
      );
      if (!mounted || _dialogClosed || token.isCancelled) return;
      if (verified == null) {
        setState(() {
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
        _smsMessage = '发送验证码失败：${FormatUtils.friendlyError(e)}';
        _smsMessageIsInfo = false;
      });
    } finally {
      if (mounted && !_dialogClosed && _smsBusy) {
        setState(() => _smsBusy = false);
      }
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
      _smsMessage = '正在登录…';
      _smsMessageIsInfo = true;
    });
    var succeeded = false;
    try {
      final res = await AuthApi.loginWithSms(
        cid: _countryCid,
        tel: tel,
        code: code,
        captchaKey: _smsCaptchaKey,
      );
      if (!mounted || _dialogClosed) return;
      if (res.success) {
        succeeded = true;
        await AppState.instance.refreshUser();
        if (!mounted || _dialogClosed) return;
        _closeDialog(true);
      } else {
        setState(() {
          _smsMessage = FormatUtils.safeText(res.message, '短信登录失败');
          _smsMessageIsInfo = false;
        });
      }
    } catch (e) {
      if (!mounted || _dialogClosed) return;
      setState(() {
        _smsMessage = '短信登录失败：${FormatUtils.friendlyError(e)}';
        _smsMessageIsInfo = false;
      });
    } finally {
      if (!succeeded && mounted && !_dialogClosed && _smsBusy) {
        setState(() => _smsBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.85;

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BiliTheme.rLg),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: maxDialogHeight),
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
                      curve: BiliMotion.easeOutExpo,
                      alignment: Alignment.topCenter,
                      child: AnimatedSwitcher(
                        duration: BiliMotion.resolveDuration(
                          context,
                          const Duration(milliseconds: 180),
                        ),
                        reverseDuration: BiliMotion.resolveDuration(
                          context,
                          const Duration(milliseconds: 130),
                        ),
                        switchInCurve: BiliMotion.easeOutExpo,
                        switchOutCurve: BiliMotion.easeOutExit,
                        layoutBuilder: (currentChild, previousChildren) =>
                            Stack(
                              alignment: Alignment.topCenter,
                              children: [...previousChildren, ?currentChild],
                            ),
                        transitionBuilder: (child, animation) {
                          final reduce = BiliMotion.reduceMotion(context);
                          if (reduce) {
                            return FadeTransition(
                              opacity: animation,
                              child: child,
                            );
                          }
                          final isIncoming =
                              child.key == ValueKey<int>(_activeTabIndex);
                          final dir = _activeTabIndex >= _prevTabIndex
                              ? 1.0
                              : -1.0;
                          final dxOffset = isIncoming
                              ? dir * 14.0
                              : -dir * 14.0;
                          return AnimatedBuilder(
                            animation: animation,
                            builder: (context, c) {
                              final t = animation.value;
                              return Opacity(
                                opacity: t.clamp(0.0, 1.0),
                                child: Transform.translate(
                                  offset: Offset((1.0 - t) * dxOffset, 0),
                                  child: c,
                                ),
                              );
                            },
                            child: child,
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey<int>(_activeTabIndex),
                          child: switch (_activeTabIndex) {
                            0 => _buildQrTab(theme),
                            1 => _buildPasswordTab(theme),
                            _ => _buildSmsTab(theme),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '登录状态保存在本机',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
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
    final overlayKey = isExpired ? 'expired' : (isScanned ? 'scanned' : 'none');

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
            borderRadius: BorderRadius.circular(BiliTheme.rLg),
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
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: BiliMotion.resolveDuration(
                    context,
                    const Duration(milliseconds: 160),
                  ),
                  reverseDuration: BiliMotion.resolveDuration(
                    context,
                    const Duration(milliseconds: 120),
                  ),
                  switchInCurve: BiliMotion.easeOutExpo,
                  switchOutCurve: BiliMotion.easeOutExit,
                  transitionBuilder: (child, animation) {
                    final reduce = BiliMotion.reduceMotion(context);
                    if (reduce) {
                      return FadeTransition(opacity: animation, child: child);
                    }
                    return FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.95,
                          end: 1.0,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: (isExpired || isScanned)
                      ? Container(
                          key: ValueKey<String>(overlayKey),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(BiliTheme.rMd),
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
                                isScanned ? '请在手机上确认登录' : '二维码已过期',
                                style: BiliTheme.textStyle(
                                  color: const Color(0xFF18191C),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              if (isExpired) ...[
                                const SizedBox(height: 8),
                                FilledButton(
                                  onPressed: _loadQr,
                                  style: FilledButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        BiliTheme.rSm,
                                      ),
                                    ),
                                  ),
                                  child: const Text('刷新二维码'),
                                ),
                              ],
                            ],
                          ),
                        )
                      : const SizedBox.shrink(key: ValueKey<String>('none')),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 84,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!isExpired && !isScanned)
                Flexible(
                  child: Text(
                    _qrStatusText,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              if (!isExpired && !_qrLoading)
                TextButton.icon(
                  onPressed: _loadQr,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(_qrData == null ? '重试' : '换一个二维码'),
                ),
            ],
          ),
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
                  borderRadius: BorderRadius.circular(BiliTheme.rSm),
                ),
              ),
              child: Text(_pwdSubmitting ? '等待验证…' : '登录'),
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
                onPressed: () {
                  final normalized = FormatUtils.normalizeUrl(_verifyUrl);
                  final uri = Uri.tryParse(normalized);
                  if (uri != null &&
                      (uri.scheme == 'https' || uri.scheme == 'http')) {
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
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
    final isDark = theme.brightness == Brightness.dark;
    final fillColor = isDark ? BiliTheme.darkFill : BiliTheme.lightFill;
    const countryOptions = <(String, String)>[
      ('86', '+86  中国大陆'),
      ('852', '+852  中国香港'),
      ('886', '+886  中国台湾'),
      ('853', '+853  中国澳门'),
      ('81', '+81  日本'),
      ('82', '+82  韩国'),
      ('1', '+1  美国/加拿大'),
    ];
    final currentCode = _countryCid.toString();

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              BiliOriginMenuButton<String>(
                minWidth: 156,
                tooltip: '选择国家/地区区号',
                items: [
                  for (final opt in countryOptions)
                    BiliOriginMenuItem<String>(
                      value: opt.$1,
                      label: opt.$2,
                      selected: opt.$1 == currentCode,
                    ),
                ],
                onSelected: (code) {
                  final parsed = int.tryParse(code);
                  if (parsed != null && parsed != _countryCid) {
                    setState(() => _countryCid = parsed);
                  }
                },
                child: Container(
                  width: 84,
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(BiliTheme.rMd),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '+$_countryCid',
                        style: BiliTheme.textStyle(
                          fontSize: 13.5,
                          color: theme.colorScheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  style: BiliTheme.textStyle(
                    fontSize: 13.5,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    hintText: '请输入手机号',
                    constraints: BoxConstraints(minHeight: 40),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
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
                  style: BiliTheme.textStyle(
                    fontSize: 13.5,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    hintText: '请输入短信验证码',
                    constraints: BoxConstraints(minHeight: 40),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: (_smsBusy || _smsCountdown > 0) ? null : _sendSms,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(112, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(BiliTheme.rSm),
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
                  borderRadius: BorderRadius.circular(BiliTheme.rSm),
                ),
              ),
              child: Text(_smsBusy ? '登录中…' : '登录'),
            ),
          ),
          if (_smsMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _smsMessage!,
              style: TextStyle(
                fontSize: 12.5,
                color: _smsMessageIsInfo
                    ? BiliTheme.linkColorFor(theme.brightness)
                    : theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

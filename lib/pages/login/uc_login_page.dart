import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../api/quark_auth.dart';
import '../../state/uc_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/miuix_common.dart';
import 'webview_login_page.dart';

/// UC 网盘登录页：扫码登录（UC App 扫码）/ 网页登录（手机号+密码/验证码）/
/// Cookie 手动粘贴，三种方式任选，登录成功后自动保存会话。
class UcLoginPage extends StatefulWidget {
  const UcLoginPage({super.key});

  @override
  State<UcLoginPage> createState() => _UcLoginPageState();
}

class _UcLoginPageState extends State<UcLoginPage> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final colors = MiuixTheme.of(context).colors;
    return MiuixScaffold(
      topBar: MiuixTopAppBar(
        title: '登录 UC 网盘',
        navigationIcon: MiuixIconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: MiuixIcon(
              icon: Icons.arrow_back_ios_new_rounded,
              tint: colors.onSurfaceContainer,
              size: 20),
        ),
      ),
      content: (padding) => Padding(
        padding: padding,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: MiuixTabRow(
                tabs: const ['网页登录', '扫码登录', 'Cookie 登录'],
                selectedTabIndex: _tabIndex,
                onTabSelected: (i) => setState(() => _tabIndex = i),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: const [
                  _UcWebLoginView(),
                  _UcQrLoginView(),
                  _UcCookieLoginView(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 网页登录：内嵌 UC 网盘官网，手机号+密码/验证码/扫码任一方式登录
class _UcWebLoginView extends StatelessWidget {
  const _UcWebLoginView();

  @override
  Widget build(BuildContext context) {
    final colors = MiuixTheme.of(context).colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiuixText('网页登录',
                fontSize: 16, color: colors.onSurfaceContainer),
            const SizedBox(height: 8),
            MiuixText(
              '在 App 内打开 UC 网盘官网，用手机号+密码 / 短信验证码 / '
              '扫码登录，登录成功后自动返回。',
              textAlign: TextAlign.center,
              color: colors.onSurfaceSecondary,
              fontSize: 12,
            ),
            const SizedBox(height: 20),
            MiuixButton(
              onPressed: () async {
                final cookie = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => WebviewLoginPage(
                      title: 'UC 网盘登录',
                      url: 'https://drive.uc.cn/',
                      successUrlPrefix: 'https://drive.uc.cn/',
                      isCookieValid: (c) => c.contains('__puus'),
                      cookieDomains: ['drive.uc.cn', 'uc.cn'],
                    ),
                  ),
                );
                if (cookie == null || cookie.trim().isEmpty) return;
                final err = await UcState.I.login(cookie.trim());
                if (!context.mounted) return;
                if (err != null) {
                  MiuixToast.show('登录失败：$err');
                  return;
                }
                MiuixToast.show('登录成功');
                Navigator.of(context).pop(true);
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: MiuixText('打开网页登录'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 扫码登录：UC App 扫码（复用参数化后的 QuarkQrLogin）
class _UcQrLoginView extends StatefulWidget {
  const _UcQrLoginView();

  @override
  State<_UcQrLoginView> createState() => _UcQrLoginViewState();
}

class _UcQrLoginViewState extends State<_UcQrLoginView> {
  final _auth = QuarkQrLogin(
    base: 'https://uop.uc.cn/cas/ajax',
    clientId: '532',
    authDomain: 'https://su.uc.cn/4_eMHBJ',
    panHost: 'https://drive.uc.cn',
    referer: 'https://drive.uc.cn/',
  );
  String? _qrUrl;
  String? _status;
  bool _loading = true;
  Timer? _pollTimer;
  bool _loginDone = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    _pollTimer?.cancel();
    setState(() {
      _loading = true;
      _qrUrl = null;
      _status = '正在获取二维码…';
    });
    try {
      final url = await _auth.fetchQrUrl();
      if (!mounted) return;
      setState(() {
        _qrUrl = url;
        _loading = false;
        _status = '请使用 UC 网盘 App 扫码登录';
      });
      _startPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status = '获取二维码失败: $e';
      });
    }
  }

  void _startPolling() {
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_loginDone) return;
      String? cookie;
      try {
        cookie = await _auth.checkOnce();
      } catch (_) {
        return;
      }
      if (cookie == null || !mounted) return;
      _pollTimer?.cancel();
      _loginDone = true;
      setState(() => _status = '登录成功，正在验证…');
      final err = await UcState.I.login(cookie);
      if (!mounted) return;
      if (err == null) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _status = '验证失败: $err';
          _loginDone = false;
        });
        _startPolling();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = MiuixTheme.of(context).colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_loading)
              const MiuixCircularProgressIndicator()
            else if (_qrUrl != null)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: QrImageView(data: _qrUrl!, size: 200),
              ),
            const SizedBox(height: 16),
            MiuixText(_status ?? '',
                textAlign: TextAlign.center,
                color: colors.onSurfaceSecondary,
                fontSize: 13),
            if (_qrUrl != null) ...[
              const SizedBox(height: 16),
              MiuixTextButton('刷新二维码', onPressed: _refresh),
            ],
          ],
        ),
      ),
    );
  }
}

/// Cookie 手动粘贴（备选）
class _UcCookieLoginView extends StatefulWidget {
  const _UcCookieLoginView();

  @override
  State<_UcCookieLoginView> createState() => _UcCookieLoginViewState();
}

class _UcCookieLoginViewState extends State<_UcCookieLoginView> {
  final _controller = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cookie = _controller.text.trim();
    if (cookie.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final err = await UcState.I.login(cookie);
      if (!mounted) return;
      if (err != null) {
        MiuixToast.show('登录失败：$err');
        return;
      }
      MiuixToast.show('登录成功');
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = MiuixTheme.of(context).colors;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          MiuixText(
            '手动粘贴：浏览器登录 pan.uc.cn 后复制 Cookie 粘贴到下方',
            textAlign: TextAlign.center,
            color: colors.onSurfaceSecondary,
            fontSize: 12,
          ),
          const SizedBox(height: 16),
          MiuixTextField(
            controller: _controller,
            label: 'Cookie（含 __puus）',
            useLabelAsPlaceholder: true,
          ),
          const SizedBox(height: 16),
          MiuixButton(
            onPressed: _busy ? null : _submit,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: MiuixText(_busy ? '登录中…' : '登录',
                  color: Colors.white, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

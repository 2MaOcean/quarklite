import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_theme.dart';
import '../../utils/app_logger.dart';
import '../../widgets/miuix_common.dart';

/// 通用内嵌网页登录页：加载网盘官方网页，用户在网页里用
/// 手机号+密码 / 短信验证码 / 扫码完成登录，App 自动从 CookieManager
/// 读取登录后的 Cookie 返回。
///
/// 非 Cookie 作为唯一登录方式：用户无需手动找 Cookie，登录全程在 App 内完成。
class WebviewLoginPage extends StatefulWidget {
  /// 登录页地址
  final String url;

  /// 页面标题
  final String title;

  /// 登录成功的判定：URL 命中该前缀，或 Cookie 满足 [isCookieValid]
  final String successUrlPrefix;

  /// Cookie 合法性校验（如必须含 BDUSS / __puus 等关键字段）
  final bool Function(String cookie) isCookieValid;

  /// 需要的 Cookie 域名（用于从 CookieManager 读取对应域）
  final List<String> cookieDomains;

  const WebviewLoginPage({
    super.key,
    required this.url,
    required this.title,
    required this.successUrlPrefix,
    required this.isCookieValid,
    required this.cookieDomains,
  });

  @override
  State<WebviewLoginPage> createState() => _WebviewLoginPageState();
}

class _WebviewLoginPageState extends State<WebviewLoginPage> {
  WebViewController? _controller;
  bool _loading = true;
  bool _done = false;
  Timer? _pollTimer;
  int _checks = 0;

  @override
  void initState() {
    super.initState();
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.bg)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _loading = true);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
    _controller = c;
    // 轮询 Cookie 变化：部分登录流程是同页跳转/弹窗，URL 不变但 Cookie 已落盘
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _checkCookie());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<String> _collectCookie() async {
    final manager = WebViewCookieManager();
    final pool = <String, String>{};
    // 用 WebViewCookieManager 按域读取全部 Cookie（含 BDUSS / __puus 等 HttpOnly）
    for (final domain in widget.cookieDomains) {
      try {
        final cookies = await manager.getCookies(domain: Uri.parse(domain));
        for (final c in cookies) {
          pool[c.name] = '${c.name}=${c.value}';
        }
      } catch (_) {}
    }
    return pool.values.join('; ');
  }

  Future<void> _checkCookie() async {
    if (_done || _checks > 150) return;
    _checks++;
    try {
      final cookie = await _collectCookie();
      if (cookie.isNotEmpty && widget.isCookieValid(cookie)) {
        await _finish(cookie);
      }
    } catch (_) {}
  }

  Future<void> _finish(String cookie) async {
    if (_done) return;
    _done = true;
    _pollTimer?.cancel();
    if (!mounted) return;
    MiuixToast.show('登录成功，正在保存…');
    Navigator.of(context).pop<String>(cookie);
  }

  /// 手动触发一次读取（登录可能刚完成，用户点“我已登录”）
  Future<void> _manualCheck() async {
    setState(() => _loading = true);
    try {
      final cookie = await _collectCookie();
      if (cookie.isNotEmpty && widget.isCookieValid(cookie)) {
        await _finish(cookie);
        return;
      }
      if (mounted) {
        MiuixToast.show('未检测到登录 Cookie，请先在网页里完成登录');
      }
    } catch (e) {
      AppLogger.I.e('login', '读取 Cookie 失败: $e');
      if (mounted) MiuixToast.show('读取 Cookie 失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = MiuixTheme.of(context).colors;
    return MiuixScaffold(
      topBar: MiuixTopAppBar(
        title: widget.title,
        navigationIcon: MiuixIconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: MiuixIcon(
              icon: Icons.arrow_back_ios_new_rounded,
              tint: colors.onSurfaceContainer,
              size: 20),
        ),
        actions: [
          MiuixIconButton(
            onPressed: () => _controller?.reload(),
            child: MiuixIcon(icon: Icons.refresh_rounded, tint: colors.primary),
          ),
          MiuixTextButton(
            '我已登录',
            onPressed: _manualCheck,
            colors: MiuixButtonColors(
              color: colors.primary,
              disabledColor: colors.primary,
              contentColor: Colors.white,
              disabledContentColor: Colors.white,
            ),
          ),
        ],
      ),
      content: (padding) => Padding(
        padding: padding,
        child: Stack(
          children: [
            if (_controller != null) WebViewWidget(controller: _controller!),
            if (_loading)
              MiuixLinearProgressIndicator(
                progress: null,
                height: 2,
                colors: MiuixProgressIndicatorColors(
                  foregroundColor: colors.primary,
                  disabledForegroundColor: colors.primary,
                  backgroundColor: Colors.transparent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

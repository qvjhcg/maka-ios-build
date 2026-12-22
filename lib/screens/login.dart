import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import 'register.dart';

/// 登录页（登录令牌本地保存，下次启动自动登录）。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.app});
  final AppState app;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _account = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    _restoreToken();
  }

  Future<void> _restoreToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('maka_auth');
      if (raw != null && raw.isNotEmpty) {
        final j = jsonDecode(raw);
        final token = j['token'] as String?;
        final user = j['user'];
        if (token != null && user is Map) {
          widget.app.api.token = token;
          widget.app.user = Map<String, dynamic>.from(user);
          widget.app.notifyListeners();
          // 后台刷新用户信息（失败不影响登录态）
          widget.app.loadMe();
          if (mounted) setState(() => _restoring = false);
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _restoring = false);
  }

  Future<void> _submit() async {
    if (_account.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.app.login(_account.text.trim(), _password.text);
      // 保存登录令牌
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'maka_auth',
          jsonEncode({
            'token': widget.app.api.token,
            'user': widget.app.user,
          }),
        );
      } catch (_) {}
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _restoring
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('玛卡之声社区',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          const Text('Community by MakaZS',
                              style: TextStyle(color: Colors.grey)),
                          const SizedBox(height: 24),
                          TextField(
                            controller: _account,
                            decoration: const InputDecoration(
                              labelText: '账号（识别码 / 自定义ID / 昵称）',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _password,
                            obscureText: true,
                            onSubmitted: (_) => _submit(),
                            decoration: const InputDecoration(
                              labelText: '密码',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            Text(_error!, style: const TextStyle(color: Colors.red)),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: Text(_busy ? '登录中…' : '登 录'),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => RegisterPage(app: widget.app)));
                            },
                            child: const Text('还没有账号？立即注册'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

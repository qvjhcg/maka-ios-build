import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app_state.dart';

/// 小程序列表（只读）+ 点开进入 /mini/run/{slug}（自动注入登录态）。
class MiniAppsPage extends StatefulWidget {
  const MiniAppsPage({super.key, required this.app});
  final AppState app;

  @override
  State<MiniAppsPage> createState() => _MiniAppsPageState();
}

class _MiniAppsPageState extends State<MiniAppsPage> {
  List<dynamic> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = await widget.app.api.get('/api/mini-apps');
      setState(() {
        items = (d is Map && d['items'] is List) ? List<dynamic>.from(d['items'] as List) : [];
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('小程序')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('加载失败：$error'),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ]),
                )
              : items.isEmpty
                  ? RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(children: const [
                        SizedBox(height: 120),
                        Center(child: Text('还没有小程序上架')),
                      ]),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(8),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final m = items[i] as Map<String, dynamic>;
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.widgets_outlined),
                              title: Text(m['name']?.toString() ?? '',
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('作者：${m['owner_name'] ?? '匿名'}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => MiniAppViewPage(
                                    app: widget.app,
                                    slug: m['slug']?.toString() ?? '',
                                    title: m['name']?.toString() ?? '',
                                  ),
                                ));
                              },
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

/// 小程序运行页面（WebView，注入客户端登录态，无需网页端提示登录）。
class MiniAppViewPage extends StatefulWidget {
  const MiniAppViewPage(
      {super.key, required this.app, required this.slug, required this.title});
  final AppState app;
  final String slug;
  final String title;

  @override
  State<MiniAppViewPage> createState() => _MiniAppViewPageState();
}

class _MiniAppViewPageState extends State<MiniAppViewPage> {
  late final WebViewController _controller;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    final user = widget.app.user ?? const <String, dynamic>{};
    final userJson = jsonEncode({
      'id': user['id'],
      'custom_id': user['custom_id'] ?? '',
      'display_name': user['display_name'] ?? '',
      'avatar': user['avatar'] ?? '',
      'bio': user['bio'] ?? '',
    });
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) async {
          // 注入登录态到容器页面，SDK 的 Maka.me() 可直接拿到
          try {
            await _controller.runJavaScript(
              'try{localStorage.setItem("maka_mini_user", ${jsonEncode(userJson)});}catch(e){}'
              'window.__MAKA_MINI_USER=' + userJson + ';',
            );
          } catch (_) {}
          if (mounted) setState(() => loading = false);
        },
      ))
      ..loadRequest(Uri.parse('${widget.app.api.baseUrl}/mini/run/${widget.slug}'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (loading) const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../app_state.dart';

/// 通知列表。
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.app});
  final AppState app;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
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
      final d = await widget.app.api.get('/api/notifications');
      setState(() => items = (d is Map && d['items'] is List)
          ? List<dynamic>.from(d['items'] as List)
          : const []);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('通知')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Text('加载失败：$error'))
              : items.isEmpty
                  ? const Center(child: Text('暂无通知'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(8),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final n = items[i] as Map<String, dynamic>;
                        final p = n['payload'];
                        final title = p is Map ? (p['title']?.toString() ?? '通知') : '通知';
                        final content = p is Map ? (p['content']?.toString() ?? '') : '';
                        return ListTile(
                          title: Text(title,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(content),
                        );
                      },
                    ),
    );
  }
}

import 'package:flutter/material.dart';

import '../app_state.dart';

/// 公告列表（点击展开全文）。
class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage({super.key, required this.app});
  final AppState app;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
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
      final d = await widget.app.api.get('/api/announcements');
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
      appBar: AppBar(title: const Text('公告')),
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
                        Center(child: Text('暂无公告')),
                      ]),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.all(8),
                        children: [
                          for (final a in items)
                            Card(
                              child: ExpansionTile(
                                title: Text(a['title']?.toString() ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: (a['pinned'] == true || a['pinned'] == 1)
                                    ? const Text('置顶',
                                        style: TextStyle(fontSize: 11, color: Colors.orange))
                                    : null,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(a['content']?.toString() ?? ''),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
    );
  }
}

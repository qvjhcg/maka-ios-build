import 'package:flutter/material.dart';

import '../app_state.dart';

/// 活动（可展开全文 + 报名；报名状态从 /api/activities/:id 取）。
class ActivitiesPage extends StatefulWidget {
  const ActivitiesPage({super.key, required this.app});
  final AppState app;

  @override
  State<ActivitiesPage> createState() => _ActivitiesPageState();
}

class _ActivitiesPageState extends State<ActivitiesPage> {
  List<dynamic> items = [];
  final Set<int> _signedIds = {};
  final Set<int> _busy = {};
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
      final d = await widget.app.api.get('/api/activities');
      final list = (d is Map && d['items'] is List)
          ? List<dynamic>.from(d['items'] as List)
          : <dynamic>[];
      // 逐条取详情，拿到 signed / signup_count
      for (final a in list) {
        try {
          final detail = await widget.app.api.get('/api/activities/${a['id']}');
          final act = (detail is Map && detail['activity'] is Map)
              ? detail['activity'] as Map
              : null;
          if (act != null) {
            a['signed'] = act['signed'] == true;
            a['signup_count'] = act['signup_count'] ?? 0;
            if (act['signed'] == true) _signedIds.add(a['id'] as int);
          }
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          items = list;
          loading = false;
        });
      }
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _signup(dynamic a) async {
    final id = a['id'] as int;
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await widget.app.api.post('/api/activities/$id/signup');
      if (mounted) {
        setState(() {
          a['signed'] = true;
          _signedIds.add(id);
          a['signup_count'] = (a['signup_count'] ?? 0) + 1;
        });
      }
      final detail = await widget.app.api.get('/api/activities/$id');
      final act = detail is Map && detail['activity'] is Map
          ? detail['activity'] as Map
          : null;
      if (act != null && mounted) {
        setState(() {
          a['signed'] = act['signed'] == true;
          a['signup_count'] = act['signup_count'] ?? a['signup_count'];
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('活动')),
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
                        Center(child: Text('暂无活动')),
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
                                subtitle: Text(
                                    '${a['phase'] == 'upcoming' ? '即将开始' : a['phase'] == 'ended' ? '已结束' : '进行中'}'
                                    ' · ${a['signup_count'] ?? 0} 人已报名',
                                    style: const TextStyle(fontSize: 12)),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(a['content']?.toString() ?? ''),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                    child: Row(children: [
                                      Text('${a['signup_count'] ?? 0} 人已报名',
                                          style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                      const Spacer(),
                                      FilledButton.tonal(
                                        onPressed: (a['signed'] == true || _busy.contains(a['id']))
                                            ? null
                                            : () => _signup(a),
                                        child: Text(_busy.contains(a['id'])
                                            ? '...'
                                            : (a['signed'] == true ? '已报名' : '报名')),
                                      ),
                                    ]),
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

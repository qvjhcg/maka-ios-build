import 'package:flutter/material.dart';

import '../app_state.dart';

/// 好友：收到的申请（接受/拒绝）+ 已发出 + 列表 + 添加好友（搜索用户后发送申请）。
class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key, required this.app});
  final AppState app;

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  List<dynamic> friends = [];
  List<dynamic> incoming = [];
  List<dynamic> outgoing = [];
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
      final f = await widget.app.api.get('/api/friends');
      final i = await widget.app.api.get('/api/friends/requests/incoming');
      final o = await widget.app.api.get('/api/friends/requests/outgoing');
      setState(() {
        friends = (f is Map && f['items'] is List) ? List<dynamic>.from(f['items'] as List) : [];
        incoming = (i is Map && i['items'] is List) ? List<dynamic>.from(i['items'] as List) : [];
        outgoing = (o is Map && o['items'] is List) ? List<dynamic>.from(o['items'] as List) : [];
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _handle(dynamic id, bool accept) async {
    if (id == null) return;
    try {
      await widget.app.api.post('/api/friends/${accept ? 'accept' : 'reject'}/$id');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  /// 加好友：搜索用户 → 发申请（POST /api/friends/request/:uid）。
  Future<void> _addFriend() async {
    final ctrl = TextEditingController();
    List<dynamic> users = [];
    bool searching = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('添加好友'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    decoration: const InputDecoration(
                        hintText: '搜索昵称 / 识别码', border: OutlineInputBorder()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () async {
                    if (ctrl.text.trim().isEmpty) return;
                    setLocal(() => searching = true);
                    try {
                      final d = await widget.app.api
                          .get('/api/search/users?q=${Uri.encodeComponent(ctrl.text.trim())}');
                      setLocal(() {
                        users = (d is Map && d['items'] is List) ? d['items'] as List : const [];
                        searching = false;
                      });
                    } catch (e) {
                      setLocal(() => searching = false);
                      _snack(e.toString());
                    }
                  },
                ),
              ]),
              if (searching) const LinearProgressIndicator(),
              SizedBox(
                width: 320,
                height: 260,
                child: ListView(
                  children: [
                    for (final u in users)
                      ListTile(
                        dense: true,
                        title: Text((u['display_name'] ?? '').toString()),
                        subtitle: Text('#${u['id'] ?? ''}'),
                        trailing: TextButton(
                          onPressed: () async {
                            try {
                              await widget.app.api.post('/api/friends/request/${u['id']}');
                              Navigator.pop(ctx);
                              _snack('已发送好友申请');
                              _load();
                            } catch (e) {
                              _snack(e.toString());
                            }
                          },
                          child: const Text('加好友'),
                        ),
                      ),
                    if (!searching && users.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('输入关键词搜索用户'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
          ],
        ),
      ),
    );
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('好友'),
        actions: [
          IconButton(
            tooltip: '添加好友',
            icon: const Icon(Icons.person_add_alt),
            onPressed: _addFriend,
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('加载失败：$error'),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      const Text('收到的申请', style: TextStyle(fontWeight: FontWeight.bold)),
                      for (final r in incoming)
                        ListTile(
                          dense: true,
                          title: Text(((r['from'] is Map
                                  ? r['from']['display_name']
                                  : r['display_name']) ??
                              '')
                              .toString()),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              icon: const Icon(Icons.check, color: Colors.green),
                              onPressed: () => _handle(r['id'], true),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.red),
                              onPressed: () => _handle(r['id'], false),
                            ),
                          ]),
                        ),
                      if (incoming.isEmpty)
                        const Padding(padding: EdgeInsets.all(8), child: Text('暂无')),
                      const SizedBox(height: 8),
                      const Text('已发出', style: TextStyle(fontWeight: FontWeight.bold)),
                      for (final r in outgoing)
                        ListTile(
                          dense: true,
                          title: Text(((r['to'] is Map
                                  ? r['to']['display_name']
                                  : r['display_name']) ??
                              '')
                              .toString()),
                          subtitle: Text((r['status'] ?? '').toString()),
                        ),
                      if (outgoing.isEmpty)
                        const Padding(padding: EdgeInsets.all(8), child: Text('暂无')),
                      const SizedBox(height: 8),
                      const Text('好友', style: TextStyle(fontWeight: FontWeight.bold)),
                      for (final u in friends)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.person),
                          title: Text(((u['display_name'] ?? u['user']?['display_name']) ?? '')
                              .toString()),
                        ),
                      if (friends.isEmpty)
                        const Padding(padding: EdgeInsets.all(8), child: Text('还没有好友')),
                    ],
                  ),
                ),
    );
  }
}

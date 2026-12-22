import 'package:flutter/material.dart';

import '../app_state.dart';
import 'group_detail.dart';

/// 小社区列表（含"私密（仅成员可见）"标识；可创建时选私密）。
class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key, required this.app});
  final AppState app;

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  List<dynamic> all = [];
  List<dynamic> mine = [];
  bool loading = true;
  String? error;
  bool showMine = false;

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
      final d = await widget.app.api.get('/api/groups');
      setState(() {
        all = (d is Map && d['items'] is List) ? d['items'] as List : const [];
        loading = false;
      });
      try {
        final m = await widget.app.api.get('/api/groups/mine?limit=50');
        if (mounted) {
          setState(() {
            mine = (m is Map && m['items'] is List) ? m['items'] as List : const [];
          });
        }
      } catch (_) {}
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final desc = TextEditingController();
    bool private = false; // 私密：动态仅成员可见
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('创建小社区'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(
                      labelText: '小社区名称', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(
                  controller: desc,
                  decoration: const InputDecoration(
                      labelText: '小社区简介（选填）', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('私密（动态仅成员可见）'),
                value: private,
                onChanged: (v) => setLocal(() => private = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: const Text('创建')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final res = await widget.app.api.post('/api/groups', {
        'name': name.text.trim(),
        'description': desc.text.trim(),
      });
      // 创建接口不接受 posts_public —— 私密需创建后 PUT settings 设置
      final gid = (res is Map && res['group'] is Map)
          ? (res['group']['id'] ?? res['id'])
          : (res is Map ? res['id'] : null);
      if (private && gid != null) {
        try {
          await widget.app.api.put('/api/groups/$gid/settings', {'posts_public': false});
        } catch (_) {}
      }
      _snack('小社区创建成功');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  void _open(dynamic g) {
    Navigator.of(context)
        .push(MaterialPageRoute(
            builder: (_) => GroupDetailPage(
                  app: widget.app,
                  groupId: g['id'] as int,
                )))
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final list = showMine ? mine : all;
    return Scaffold(
      appBar: AppBar(
        title: const Text('小社区'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: _create,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('创建'),
          ),
          const SizedBox(width: 8),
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
                    padding: const EdgeInsets.all(10),
                    children: [
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('全部小社区'),
                            selected: !showMine,
                            onSelected: (_) => setState(() => showMine = false),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: const Text('我的小社区'),
                            selected: showMine,
                            onSelected: (_) => setState(() => showMine = true),
                          ),
                        ],
                      ),
                      if (list.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('没有找到小社区')),
                        ),
                      for (final g in list)
                        Card(
                          margin: const EdgeInsets.only(top: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              child: Text((g['name']?.toString() ?? '?').substring(0, 1)),
                            ),
                            title: Row(children: [
                              Flexible(
                                child: Text(g['name']?.toString() ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              if (g['posts_public'] == false || g['posts_public'] == 0)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: _Tag(text: '私密',
                                      color: Colors.purple),
                                ),
                              if (g['join_approval'] == true || g['join_approval'] == 1)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: _Tag(text: '需审核',
                                      color: Colors.orange),
                                ),
                            ]),
                            subtitle: Text(
                                '${g['description'] ?? '暂无简介'} · ${g['member_count'] ?? 0} 位成员'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _open(g),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: color)),
    );
  }
}

import 'package:flutter/material.dart';

import '../app_state.dart';

/// 小社区内部页（成员、申请审批、加入/退出、群主设置、群聊、发动态）。
class GroupDetailPage extends StatefulWidget {
  const GroupDetailPage({super.key, required this.app, required this.groupId});
  final AppState app;
  final int groupId;

  @override
  State<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends State<GroupDetailPage> {
  Map<String, dynamic>? group;
  List<dynamic> members = [];
  List<dynamic> requests = [];
  List<dynamic> posts = [];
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
      final d = await widget.app.api.get('/api/groups/${widget.groupId}');
      final g = d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
      group = g['group'] is Map ? Map<String, dynamic>.from(g['group'] as Map) : null;
      members = (g['members'] is List) ? List<dynamic>.from(g['members'] as List) : [];
      final role = group?['my_role']?.toString() ?? '';
      if (role == 'owner' || role == 'admin') {
        try {
          final r = await widget.app.api.get('/api/groups/${widget.groupId}/requests');
          requests = (r is Map && r['items'] is List) ? List<dynamic>.from(r['items'] as List) : [];
        } catch (_) {}
      }
      try {
        final p = await widget.app
            .api
            .get('/api/feed?group_id=${widget.groupId}&limit=10');
        posts = (p is Map && p['items'] is List) ? List<dynamic>.from(p['items'] as List) : [];
      } catch (_) {}
      if (mounted) setState(() => loading = false);
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _join() async {
    try {
      await widget.app.api.post('/api/groups/${widget.groupId}/join');
      _snack('已申请加入');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _approve(int uid, bool accept) async {
    try {
      await widget.app.api
          .post('/api/groups/${widget.groupId}/requests/$uid', {'approve': accept});
      _snack(accept ? '已通过' : '已拒绝');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _leave() async {
    try {
      await widget.app.api.post('/api/groups/${widget.groupId}/leave');
      _snack('已退出');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _snack(e.toString());
    }
  }

  /// 群主设置：加入审核 / 动态仅成员可见。
  Future<void> _settings() async {
    final g = group;
    if (g == null) return;
    bool joinApproval = g['join_approval'] == true || g['join_approval'] == 1;
    bool postsPublic = !(g['posts_public'] == false || g['posts_public'] == 0);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${g['name'] ?? ''} · 设置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('加入需要审核'),
                value: joinApproval,
                onChanged: (v) => setLocal(() => joinApproval = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('群动态公开（关闭则仅成员可见）'),
                value: postsPublic,
                onChanged: (v) => setLocal(() => postsPublic = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.app.api.put('/api/groups/${widget.groupId}/settings', {
        'join_approval': joinApproval,
        'posts_public': postsPublic,
      });
      _snack('设置已保存');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _postToGroup() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('在小社区发动态'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: const InputDecoration(
              hintText: '分享点什么到小社区吧', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('发布')),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app.api.post('/api/posts', {
        'content': ctrl.text.trim(),
        'images': [],
        'visibility': 'public',
        'group_id': widget.groupId,
      });
      _snack('已发布');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = group;
    final role = g?['my_role']?.toString() ?? '';
    final isOwner = role == 'owner';
    return Scaffold(
      appBar: AppBar(
        title: Text(g?['name']?.toString() ?? '小社区'),
        actions: [
          if (isOwner)
            IconButton(tooltip: '设置', icon: const Icon(Icons.settings_outlined), onPressed: _settings),
        ],
      ),
      floatingActionButton: (g?['is_member'] == true)
          ? FloatingActionButton.extended(
              onPressed: _postToGroup,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('发动态'),
            )
          : null,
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
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Text(g?['name']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontSize: 18, fontWeight: FontWeight.bold)),
                                ),
                                if (g?['posts_public'] == false || g?['posts_public'] == 0)
                                  _Tag(text: '私密', color: Colors.purple),
                                if (g?['join_approval'] == true || g?['join_approval'] == 1)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: _Tag(text: '需审核', color: Colors.orange),
                                  ),
                              ]),
                              const SizedBox(height: 6),
                              Text(g?['description']?.toString() ?? '暂无简介'),
                              const SizedBox(height: 8),
                              Text('${g?['member_count'] ?? members.length} 位成员',
                                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              const SizedBox(height: 8),
                              Row(children: [
                                if (g?['is_member'] != true)
                                  FilledButton(onPressed: _join, child: const Text('加入')),
                                if (g?['is_member'] == true)
                                  OutlinedButton(onPressed: _leave, child: const Text('退出')),
                              ]),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('动态', style: TextStyle(fontWeight: FontWeight.bold)),
                      if (posts.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('小社区还没有动态'),
                        ),
                      for (final p in posts)
                        Card(
                          margin: const EdgeInsets.only(top: 8),
                          child: ListTile(
                            title: Text((p['content'] ?? '').toString(),
                                maxLines: 3, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '${p['author']?['display_name'] ?? ''} · ${p['like_count'] ?? 0} 赞 ${p['comment_count'] ?? 0} 评论'),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text('成员（${members.length}）',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      for (final m in members)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 14,
                            child: Text((m['display_name']?.toString() ?? '?').substring(0, 1)),
                          ),
                          title: Text(m['display_name']?.toString() ?? ''),
                          subtitle: Text(m['role']?.toString() ?? ''),
                        ),
                      if (requests.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('入群申请', style: TextStyle(fontWeight: FontWeight.bold)),
                        for (final r in requests)
                          ListTile(
                            dense: true,
                            title: Text((r['display_name'] ??
                                    r['user']?['display_name'] ??
                                    '用户')
                                .toString()),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(
                                icon: const Icon(Icons.check, color: Colors.green),
                                onPressed: () =>
                                    _approve((r['id'] ?? r['user_id']) as int, true),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, color: Colors.red),
                                onPressed: () =>
                                    _approve((r['id'] ?? r['user_id']) as int, false),
                              ),
                            ]),
                          ),
                      ],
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

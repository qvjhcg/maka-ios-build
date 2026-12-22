import 'package:flutter/material.dart';

import '../app_state.dart';
import 'post_detail.dart';
import 'dm.dart';

/// 用户主页（对齐 Web 版：GET /api/users/{id} 返回 {user, posts}）。
class UserProfilePage extends StatefulWidget {
  const UserProfilePage({
    super.key,
    required this.app,
    required this.userId,
    this.name,
  });
  final AppState app;
  final int userId;
  final String? name;

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  Map<String, dynamic>? user;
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
      final d = await widget.app.api.get('/api/users/${widget.userId}');
      if (!mounted) return;
      setState(() {
        user = (d is Map && d['user'] is Map)
            ? Map<String, dynamic>.from(d['user'] as Map)
            : null;
        posts = (d is Map && d['posts'] is List)
            ? List<dynamic>.from(d['posts'] as List)
            : const [];
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _sendDm() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('给 ${user?['display_name'] ?? widget.name ?? '用户'} 发私信'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '写点什么…', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('发送')),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app.api.post('/api/dm', {
        'to_id': widget.userId,
        'content': ctrl.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已发送')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _report() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('举报用户'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '举报原因', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('提交')),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app.api.post('/api/reports', {
        'target_type': 'user',
        'target_id': widget.userId,
        'reason': ctrl.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已举报')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = user;
    final isMe = widget.app.user?['id'] == widget.userId;
    return Scaffold(
      appBar: AppBar(
        title: Text(u?['display_name']?.toString() ?? widget.name ?? '用户主页'),
        actions: [
          if (!isMe)
            IconButton(
              tooltip: '发私信',
              icon: const Icon(Icons.send_outlined),
              onPressed: _sendDm,
            ),
          if (!isMe)
            IconButton(
              tooltip: '举报',
              icon: const Icon(Icons.report_outlined),
              onPressed: _report,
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
                    padding: const EdgeInsets.all(12),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                CircleAvatar(
                                  radius: 28,
                                  backgroundImage: u?['avatar'] != null &&
                                          u!['avatar'].toString().isNotEmpty
                                      ? NetworkImage(widget.app.api.fullUrl(u['avatar'].toString()))
                                      : null,
                                  child: u?['avatar'] == null || u!['avatar'].toString().isEmpty
                                      ? Text((u?['display_name']?.toString() ?? '?').substring(0, 1))
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(u?['display_name']?.toString() ?? '用户',
                                          style: const TextStyle(
                                              fontSize: 18, fontWeight: FontWeight.bold)),
                                      Text(
                                        '#${u?['id'] ?? widget.userId}'
                                        '${u?['custom_id'] != null && u!['custom_id'].toString().isNotEmpty ? '  @${u['custom_id']}' : ''}',
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                              ]),
                              if (u?['title'] != null && u!['title'].toString().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Text('头衔：${u['title']}'),
                              ],
                              if (u?['bio'] != null && u!['bio'].toString().isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(u['bio'].toString()),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('动态（${posts.length}）',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      if (posts.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: Text('TA 还没有发布动态')),
                        ),
                      for (final p in posts)
                        Card(
                          child: ListTile(
                            title: Text((p['content'] ?? '').toString(),
                                maxLines: 3, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${p['like_count'] ?? 0} 赞 · ${p['comment_count'] ?? 0} 评论'),
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => PostDetailPage(
                                app: widget.app,
                                postId: p['id'] as int? ?? 0,
                              ),
                            )),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

import 'package:flutter/material.dart';

import '../app_state.dart';
import 'user_profile.dart';

/// 动态详情（http 接口返回 {post:{...}}，评论 {items}）。
class PostDetailPage extends StatefulWidget {
  const PostDetailPage({super.key, required this.app, required this.postId});
  final AppState app;
  final int postId;

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  Map<String, dynamic>? post;
  List<dynamic> comments = [];
  final _comment = TextEditingController();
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
      final d = await widget.app.api.get('/api/posts/${widget.postId}');
      // 接口返回 { post: {...} }
      final p = (d is Map && d['post'] is Map)
          ? Map<String, dynamic>.from(d['post'] as Map)
          : (d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{});
      final c = await widget.app.api.get('/api/posts/${widget.postId}/comments');
      setState(() {
        post = p;
        comments = (c is Map && c['items'] is List) ? c['items'] as List : const [];
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _like() async {
    try {
      await widget.app.api.post('/api/posts/${widget.postId}/like');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _sendComment([String? text]) async {
    final content = (text ?? _comment.text).trim();
    if (content.isEmpty) return;
    try {
      await widget.app
          .api
          .post('/api/posts/${widget.postId}/comments', {'content': content});
      _comment.clear();
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  /// 编辑可见范围（仅作者）。PUT /api/posts/{id} {visibility, visible_to, hidden_from}
  Future<void> _editVisibility() async {
    final p = post;
    if (p == null) return;
    String visibility = ['public', 'self', 'whitelist', 'blacklist']
            .contains(p['visibility'])
        ? p['visibility'] as String
        : 'public';
    final visibleTo = <int>[
      for (final v in (p['visible_to'] is List ? p['visible_to'] as List : const []))
        if (v is int) v
    ];
    final hiddenFrom = <int>[
      for (final v in (p['hidden_from'] is List ? p['hidden_from'] as List : const []))
        if (v is int) v
    ];

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final searchCtrl = TextEditingController();
          List<dynamic> found = [];
          bool searching = false;
          return AlertDialog(
            title: const Text('可见范围'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InputDecorator(
                    decoration: const InputDecoration(labelText: '谁可以看到'),
                    child: DropdownButton<String>(
                      value: visibility,
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'public', child: Text('🌍 所有人可见')),
                        DropdownMenuItem(value: 'self', child: Text('🔒 仅自己可见')),
                        DropdownMenuItem(value: 'whitelist', child: Text('👥 仅指定的人可见')),
                        DropdownMenuItem(value: 'blacklist', child: Text('🚫 指定的人不可见')),
                      ],
                      onChanged: (v) => setLocal(() => visibility = v ?? 'public'),
                    ),
                  ),
                  if (visibility == 'whitelist' || visibility == 'blacklist') ...[
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          decoration: const InputDecoration(
                              hintText: '搜索用户昵称/ID', isDense: true,
                              border: OutlineInputBorder()),
                          onSubmitted: (_) async {
                            if (searchCtrl.text.trim().isEmpty) return;
                            setLocal(() => searching = true);
                            try {
                              final d = await widget.app.api.get(
                                  '/api/search/users?q=${Uri.encodeComponent(searchCtrl.text.trim())}');
                              setLocal(() {
                                found = (d is Map && d['items'] is List)
                                    ? d['items'] as List
                                    : const [];
                                searching = false;
                              });
                            } catch (_) {
                              setLocal(() => searching = false);
                            }
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () async {
                          if (searchCtrl.text.trim().isEmpty) return;
                          setLocal(() => searching = true);
                          try {
                            final d = await widget.app.api.get(
                                '/api/search/users?q=${Uri.encodeComponent(searchCtrl.text.trim())}');
                            setLocal(() {
                              found = (d is Map && d['items'] is List)
                                  ? d['items'] as List
                                  : const [];
                              searching = false;
                            });
                          } catch (_) {
                            setLocal(() => searching = false);
                          }
                        },
                      ),
                    ]),
                    if (searching) const LinearProgressIndicator(),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 160,
                      child: ListView(
                        children: [
                          ...found.map((u) {
                            final uid = u['id'] as int?;
                            final list = visibility == 'whitelist' ? visibleTo : hiddenFrom;
                            final selected = uid != null && list.contains(uid);
                            return ListTile(
                              dense: true,
                              title: Text((u['display_name'] ?? '').toString()),
                              subtitle: Text('#$uid'),
                              trailing: Icon(selected
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked),
                              onTap: () => setLocal(() {
                                if (uid == null) return;
                                if (selected) {
                                  list.remove(uid);
                                } else {
                                  list.add(uid);
                                }
                              }),
                            );
                          }),
                          if (found.isEmpty && !searching)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('搜索用户后点选添加'),
                            ),
                        ],
                      ),
                    ),
                    Text('已选 ${visibility == 'whitelist' ? visibleTo.length : hiddenFrom.length} 人'),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
            ],
          );
        },
      ),
    );
    if (saved != true) return;
    try {
      await widget.app.api.put('/api/posts/${widget.postId}', {
        'visibility': visibility,
        'visible_to': visibility == 'whitelist' ? visibleTo : <int>[],
        'hidden_from': visibility == 'blacklist' ? hiddenFrom : <int>[],
      });
      _snack('可见范围已更新');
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
    final p = post;
    final isMine = p != null && p['author_id'] == widget.app.user?['id'];
    final author = p != null && p['author'] is Map
        ? p['author'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final images = (p != null && p['images'] is List)
        ? (p['images'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final liked = p != null && p['liked'] == true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('动态详情'),
        actions: [
          if (isMine)
            IconButton(
              tooltip: '可见范围',
              icon: const Icon(Icons.visibility_outlined),
              onPressed: _editVisibility,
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
              : Column(
                  children: [
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            if (p != null) ...[
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: () {
                                      final uid = author['id'];
                                      if (uid == null) return;
                                      Navigator.of(context).push(MaterialPageRoute(
                                        builder: (_) => UserProfilePage(
                                          app: widget.app,
                                          userId: uid as int,
                                          name: author['display_name']?.toString(),
                                        ),
                                      ));
                                    },
                                    child: CircleAvatar(
                                      radius: 16,
                                      backgroundImage: author['avatar'] != null &&
                                              author['avatar'].toString().isNotEmpty
                                          ? NetworkImage(
                                              '${widget.app.api.baseUrl}${author['avatar']}')
                                          : null,
                                      child: author['avatar'] == null ||
                                              author['avatar'].toString().isEmpty
                                          ? Text((author['display_name']?.toString() ?? '?')
                                              .substring(0, 1))
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () {
                                      final uid = author['id'];
                                      if (uid == null) return;
                                      Navigator.of(context).push(MaterialPageRoute(
                                        builder: (_) => UserProfilePage(
                                          app: widget.app,
                                          userId: uid as int,
                                          name: author['display_name']?.toString(),
                                        ),
                                      ));
                                    },
                                    child: Text(author['display_name']?.toString() ?? '',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(p['content']?.toString() ?? ''),
                              if (images.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: images
                                      .map((u) => ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: Image.network(
                                              u.startsWith('http')
                                                  ? u
                                                  : '${widget.app.api.baseUrl}$u',
                                              width: 100,
                                              height: 100,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => Container(
                                                width: 100,
                                                height: 100,
                                                color: Colors.black12,
                                                child: const Icon(
                                                    Icons.image_not_supported),
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: _like,
                                    icon: Icon(
                                        liked
                                            ? Icons.thumb_up
                                            : Icons.thumb_up_alt_outlined,
                                        size: 18),
                                    label: Text('${p['like_count'] ?? 0}'),
                                  ),
                                  Text('评论 ${p['comment_count'] ?? 0}'),
                                ],
                              ),
                              const Divider(),
                            ],
                            for (final c in comments)
                              ListTile(
                                dense: true,
                                title: Text(
                                  (c['author'] is Map
                                          ? (c['author']['display_name'] ?? '')
                                          : '')
                                      .toString(),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(c['content']?.toString() ?? ''),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _comment,
                                decoration: const InputDecoration(
                                  hintText: '写评论…',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                                onPressed: () => _sendComment(),
                                child: const Text('发送')),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

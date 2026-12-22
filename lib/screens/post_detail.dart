import 'package:flutter/material.dart';

import '../app_state.dart';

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

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = post;
    final author = p != null && p['author'] is Map
        ? p['author'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final images = (p != null && p['images'] is List)
        ? (p['images'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final liked = p != null && p['liked'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('动态详情')),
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
                                  CircleAvatar(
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
                                  const SizedBox(width: 8),
                                  Text(author['display_name']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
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

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import 'post_detail.dart';

/// 首页：签到、头像、身份徽章、时间、编号、点赞（乐观）、助推、评论、分享海报、搜索。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.app});
  final AppState app;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<dynamic> posts = [];
  bool loading = false;
  bool hasMore = false;
  bool checkedToday = false;
  bool checking = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => loading = true);
    try {
      final d = await widget.app.api.get('/api/feed?limit=10');
      posts
        ..clear()
        ..addAll((d is Map && d['items'] is List) ? d['items'] as List : const []);
      hasMore = d is Map && d['has_more'] == true;
      final c = await widget.app.api.get('/api/checkin/status');
      checkedToday = c is Map && c['checked_today'] == true;
      _loaded = true;
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (loading || posts.isEmpty) return;
    setState(() => loading = true);
    try {
      final last = posts.last as Map<String, dynamic>;
      final d = await widget.app.api.get('/api/feed?limit=10&before=${last['id']}');
      if (d is Map && d['items'] is List) {
        posts.addAll(d['items'] as List);
        hasMore = d['has_more'] == true;
      }
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _checkin() async {
    if (checking) return;
    setState(() => checking = true);
    try {
      final d = await widget.app.api.post('/api/checkin');
      setState(() => checkedToday = true);
      _snack('签到成功！获得 ${d['points']} 积分，已连签 ${d['streak']} 天');
      widget.app.loadMe();
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  Future<void> _like(Map<String, dynamic> p) async {
    final was = p['liked'] == true;
    final old = p['like_count'] ?? 0;
    setState(() {
      p['liked'] = !was;
      p['like_count'] = was ? (old - 1 < 0 ? 0 : old - 1) : old + 1;
    });
    try {
      await widget.app.api.post('/api/posts/${p['id']}/like');
    } catch (e) {
      if (mounted) {
        setState(() {
          p['liked'] = was;
          p['like_count'] = old;
        });
      }
      _snack(e.toString());
    }
  }

  Future<void> _boost(Map<String, dynamic> p) async {
    final ctrl = TextEditingController();
    final amount = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('助推积分'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: '助推积分（10-500）', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('助推')),
        ],
      ),
    );
    if (amount == null || amount.isEmpty) return;
    try {
      final pts = int.tryParse(amount) ?? 0;
      if (pts < 10 || pts > 500) {
        _snack('助推积分需为 10-500 的整数');
        return;
      }
      await widget.app.api
          .post('/api/posts/${p['id']}/boost', {'points': pts});
      _snack('助推成功');
      _refresh();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _commentInline(Map<String, dynamic> p) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('评论'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
              hintText: '写评论…', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('发送')),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app
          .api
          .post('/api/posts/${p['id']}/comments', {'content': ctrl.text.trim()});
      setState(() => p['comment_count'] = (p['comment_count'] ?? 0) + 1);
      _snack('评论成功');
    } catch (e) {
      _snack(e.toString());
    }
  }

  GlobalKey _posterKey = GlobalKey();

  /// 分享为海报：渲染成图片 + 系统分享面板。
  Future<void> _sharePoster(Map<String, dynamic> p) async {
    final author = p['author'] is Map ? p['author'] as Map : const {};
    _posterKey = GlobalKey();
    final captured = await showDialog<Uint8List>(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: _posterKey,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.indigo.shade400, Colors.blue.shade300],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const CircleAvatar(radius: 14, child: Text('玛', style: TextStyle(fontSize: 12))),
                        const SizedBox(width: 6),
                        const Text('玛卡之声社区',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ]),
                      const SizedBox(height: 8),
                      Text((p['content'] ?? '').toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 15)),
                      const SizedBox(height: 8),
                      Text('#${author['display_name'] ?? ''} · 帖子 #${p['id']}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                OutlinedButton.icon(
                  onPressed: () => _snapPoster(ctx),
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('分享到…'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(
                        text: '${p['content'] ?? ''}\n—— ${author['display_name'] ?? ''} @玛卡之声社区 #${p['id']}'));
                    _snack('已复制文案');
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('复制文案'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
    if (captured != null) {
      await _shareBytes(captured, p);
    }
  }

  Future<void> _snapPoster(BuildContext dialogCtx) async {
    try {
      final boundary = _posterKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      if (mounted) Navigator.of(dialogCtx).pop(Uint8List.fromList(bytes.buffer.asUint8List()));
    } catch (e) {
      _snack('生成海报失败：$e');
    }
  }

  Future<void> _shareBytes(Uint8List bytes, Map<String, dynamic> p) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/maka_poster_${p['id']}.png');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: '玛卡之声社区 · 帖子 #${p['id']}');
    } catch (e) {
      _snack('分享失败：$e');
    }
  }

  Future<void> _more(Map<String, dynamic> p) async {
    final isMine = p['author_id'] == widget.app.user?['id'];
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('分享为海报'),
              onTap: () => Navigator.pop(ctx, 'poster'),
            ),
            if (isMine)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('删除'),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ListTile(
              leading: const Icon(Icons.report_outlined),
              title: const Text('举报'),
              onTap: () => Navigator.pop(ctx, 'report'),
            ),
          ],
        ),
      ),
    );
    if (action == 'poster') {
      await _sharePoster(p);
    } else if (action == 'delete') {
      try {
        await widget.app.api.del('/api/posts/${p['id']}');
        posts.removeWhere((x) => x['id'] == p['id']);
        setState(() {});
        _snack('已删除');
      } catch (e) {
        _snack(e.toString());
      }
    } else if (action == 'report') {
      try {
        await widget.app.api.post(
            '/api/reports', {'target_type': 'post', 'target_id': p['id'], 'reason': '其他'});
        _snack('举报已提交，感谢你维护社区环境');
      } catch (e) {
        _snack(e.toString());
      }
    }
  }

  Future<void> _search() async {
    final ctrl = TextEditingController();
    final q = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('搜索帖子/用户'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
              hintText: '输入关键词…', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('搜索')),
        ],
      ),
    );
    if (q == null || q.isEmpty) return;
    try {
      final d = await widget.app
          .api
          .get('/api/search?q=${Uri.encodeComponent(q)}');
      final postItems =
          (d is Map && d['posts'] is List) ? d['posts'] as List : const [];
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('搜索：$q'),
          content: SizedBox(
            width: 360,
            height: 360,
            child: ListView(
              children: [
                for (final p in postItems)
                  ListTile(
                    dense: true,
                    title: Text((p['content'] ?? '').toString(),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text('#${p['id']} · ${p['author']?['display_name'] ?? ''}'),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PostDetailPage(
                              app: widget.app, postId: p['id'] as int)));
                    },
                  ),
                if (postItems.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(16), child: Text('没有找到相关帖子')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
          ],
        ),
      );
    } catch (e) {
      _snack(e.toString());
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final profile = app.user;
    final children = <Widget>[];

    children.add(Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundImage: profile?['avatar'] != null &&
                      profile!['avatar'].toString().isNotEmpty
                  ? NetworkImage('${app.api.baseUrl}${profile['avatar']}')
                  : null,
              child: profile?['avatar'] == null ||
                      profile!['avatar'].toString().isEmpty
                  ? Text((profile?['display_name']?.toString() ?? '?').substring(0, 1))
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(profile?['display_name']?.toString() ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    if (profile?['official_title'] != null &&
                        profile!['official_title'].toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _Badge(text: profile!['official_title'].toString()),
                      ),
                  ]),
                  Text('#${profile?['id'] ?? ''} · 积分 ${profile?['points'] ?? 0}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
            FilledButton.tonal(
              onPressed: checkedToday || checking ? null : _checkin,
              child: Text(checkedToday ? '今日已签到' : '签到'),
            ),
          ],
        ),
      ),
    ));

    if (_loaded && posts.isEmpty) {
      children.add(const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: Text('这里还很安静，发布第一条动态吧')),
      ));
    }

    for (final p in posts) {
      final post = p as Map<String, dynamic>;
      children.add(_PostCard(
        post: post,
        app: app,
        onLike: () => _like(post),
        onBoost: () => _boost(post),
        onMore: () => _more(post),
        onComment: () => _commentInline(post),
        onOpen: () async {
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                PostDetailPage(app: app, postId: post['id'] as int? ?? 0),
          ));
          _refresh();
        },
      ));
    }

    if (hasMore && posts.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: OutlinedButton(
            onPressed: loading ? null : _loadMore,
            child: Text(loading ? '加载中…' : '加载更多'),
          ),
        ),
      ));
    }

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(padding: const EdgeInsets.all(10), children: children),
          ),
        ),
        _FooterLinks(app: app, onSearch: _search),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.amber.withOpacity(0.6)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 10, color: Colors.orange)),
    );
  }
}

/// 页脚：用户协议 / 隐私声明 / 搜索（小程序独立页除外）。
class _FooterLinks extends StatelessWidget {
  const _FooterLinks({required this.app, required this.onSearch});
  final AppState app;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: () => _openDoc(context, '用户协议', 'https://makazs.xyz/terms'),
            child: const Text('用户协议', style: TextStyle(fontSize: 11)),
          ),
          TextButton(
            onPressed: () => _openDoc(context, '隐私声明', 'https://makazs.xyz/privacy'),
            child: const Text('隐私声明', style: TextStyle(fontSize: 11)),
          ),
          TextButton(
            onPressed: onSearch,
            child: const Text('搜索', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }

  void _openDoc(BuildContext context, String title, String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text('请访问网页版查看完整内容：\n$url'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        ],
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    required this.app,
    required this.onLike,
    required this.onBoost,
    required this.onMore,
    required this.onComment,
    required this.onOpen,
  });

  final Map<String, dynamic> post;
  final AppState app;
  final VoidCallback onLike;
  final VoidCallback onBoost;
  final VoidCallback onMore;
  final VoidCallback onComment;
  final VoidCallback onOpen;

  static String _timeAgo(dynamic ts) {
    if (ts == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch((ts as num).toInt());
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 30) return '${diff.inDays} 天前';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final author = post['author'] is Map
        ? post['author'] as Map<String, dynamic>
        : <String, dynamic>{};
    final images = (post['images'] is List)
        ? (post['images'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final liked = post['liked'] == true;
    final boosted = post['boost_total'] ?? 0;
    final customTitle = (author['title'] ?? author['official_title'] ?? '').toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundImage: author['avatar'] != null &&
                            author['avatar'].toString().isNotEmpty
                        ? NetworkImage('${app.api.baseUrl}${author['avatar']}')
                        : null,
                    child: author['avatar'] == null ||
                            author['avatar'].toString().isEmpty
                        ? Text((author['display_name']?.toString() ?? '?')
                            .substring(0, 1))
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(author['display_name']?.toString() ?? '匿名',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          if (author['official_badge'] == true)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: _Badge(
                                  text: author['official_title']?.toString() != null &&
                                          author['official_title'].toString().isNotEmpty
                                      ? author['official_title'].toString()
                                      : '官方'),
                            ),
                          if (customTitle.isNotEmpty && author['official_badge'] != true)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: _Badge(text: customTitle),
                            ),
                        ]),
                        Text(
                            '${_timeAgo(post['created_at'])} · #${post['id']}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.more_horiz, size: 20),
                    onPressed: onMore,
                    tooltip: '更多操作',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(post['content']?.toString() ?? ''),
              if (images.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: images
                      .map((u) => ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network(
                              u.startsWith('http') ? u : '${app.api.baseUrl}$u',
                              width: 90,
                              height: 90,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 90,
                                height: 90,
                                color: Colors.black12,
                                child: const Icon(Icons.image_not_supported),
                              ),
                            ),
                          ))
                      .toList(),
                ),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: onLike,
                    icon: Icon(
                        liked ? Icons.thumb_up : Icons.thumb_up_alt_outlined,
                        size: 18),
                    label: Text('${post['like_count'] ?? 0}'),
                  ),
                  TextButton.icon(
                    onPressed: onComment,
                    icon: const Icon(Icons.comment_outlined, size: 18),
                    label: Text('${post['comment_count'] ?? 0}'),
                  ),
                  TextButton.icon(
                    onPressed: onBoost,
                    icon: const Icon(Icons.rocket_launch_outlined, size: 18),
                    label: Text(boosted > 0 ? '助推 $boosted' : '助推'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

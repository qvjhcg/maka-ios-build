import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';

/// 发帖：文本 + 最多 9 图（相册选图）+ 可见性 + 名单 + 群组。
class ComposerPage extends StatefulWidget {
  const ComposerPage({super.key, required this.app, this.groupId});
  final AppState app;
  final int? groupId;

  @override
  State<ComposerPage> createState() => _ComposerPageState();
}

class _ComposerPageState extends State<ComposerPage> {
  final _text = TextEditingController();
  final List<String> _images = [];
  String _visibility = 'public';
  final List<int> _visibleTo = [];
  final List<int> _hiddenFrom = [];
  bool _busy = false;
  bool _uploading = false;
  String? _error;

  static const _visLabels = {
    'public': '👥 所有人可见',
    'self': '🔒 仅自己可见',
    'whitelist': '👥 仅谁可见',
    'blacklist': '🚫 谁不可见',
  };

  Future<void> _pickImage() async {
    if (_images.length >= 9) return _snack('最多 9 张图片');
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      setState(() => _uploading = true);
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('${widget.app.api.baseUrl}/api/upload/media'),
      );
      req.headers['Authorization'] = 'Bearer ${widget.app.api.token}';
      req.files.add(await http.MultipartFile.fromPath('file', picked.path));
      final res = await req.send();
      final body = await res.stream.bytesToString();
      final data = jsonDecode(body);
      final url = (data is Map ? (data['url'] ?? '') : '').toString();
      if (url.isNotEmpty && mounted) {
        setState(() => _images.add(url));
      } else {
        _snack('上传失败：${data is Map ? (data['error'] ?? '无返回地址') : data}');
      }
    } catch (e) {
      _snack('上传失败: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// 选择可见/不可见名单用户。
  Future<void> _pickUsers({required bool whitelist}) async {
    final target = whitelist ? _visibleTo : _hiddenFrom;
    final ctrl = TextEditingController();
    List<dynamic> found = [];
    bool searching = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(whitelist ? '选择可见的人' : '选择不可见的人'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      decoration: const InputDecoration(
                          hintText: '搜索昵称/ID', isDense: true,
                          border: OutlineInputBorder()),
                      onSubmitted: (_) async {
                        if (ctrl.text.trim().isEmpty) return;
                        setLocal(() => searching = true);
                        try {
                          final d = await widget.app.api.get(
                              '/api/search/users?q=${Uri.encodeComponent(ctrl.text.trim())}');
                          setLocal(() {
                            found = (d is Map && d['items'] is List)
                                ? d['items'] as List : const [];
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
                      if (ctrl.text.trim().isEmpty) return;
                      setLocal(() => searching = true);
                      try {
                        final d = await widget.app.api.get(
                            '/api/search/users?q=${Uri.encodeComponent(ctrl.text.trim())}');
                        setLocal(() {
                          found = (d is Map && d['items'] is List)
                              ? d['items'] as List : const [];
                          searching = false;
                        });
                      } catch (_) {
                        setLocal(() => searching = false);
                      }
                    },
                  ),
                ]),
                if (searching) const LinearProgressIndicator(),
                SizedBox(
                  height: 240,
                  child: ListView(
                    children: [
                      for (final u in found)
                        ListTile(
                          dense: true,
                          title: Text((u['display_name'] ?? '').toString()),
                          subtitle: Text('#${u['id']}'),
                          trailing: Icon(target.contains(u['id'])
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked),
                          onTap: () => setLocal(() {
                            final uid = u['id'] as int?;
                            if (uid == null) return;
                            if (target.contains(uid)) {
                              target.remove(uid);
                            } else {
                              target.add(uid);
                            }
                          }),
                        ),
                      if (!searching && found.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('输入关键词搜索用户'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('完成')),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _send() async {
    final content = _text.text.trim();
    if (content.isEmpty && _images.isEmpty) {
      setState(() => _error = '说点什么吧');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'content': content,
        'images': _images,
        'visibility': _visibility,
      };
      if (_visibility == 'whitelist') body['visible_to'] = _visibleTo;
      if (_visibility == 'blacklist') body['hidden_from'] = _hiddenFrom;
      if (widget.groupId != null) body['group_id'] = widget.groupId;
      await widget.app.api.post('/api/posts', body);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('发布成功')));
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
        title: const Text('发帖'),
        actions: [
          FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? '发布中…' : '发布'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _text,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: '分享点什么…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pickImage,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(_uploading ? '上传中…' : '图片 (${_images.length}/9)'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _visibility,
                    items: _visLabels.entries
                        .map((e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _visibility = v ?? 'public'),
                  ),
                ),
              ],
            ),
            if (_visibility == 'whitelist' || _visibility == 'blacklist') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.group_outlined),
                label: Text(_visibility == 'whitelist'
                    ? '选择可见的人（${_visibleTo.length}）'
                    : '选择不可见的人（${_hiddenFrom.length}）'),
                onPressed: () => _pickUsers(whitelist: _visibility == 'whitelist'),
              ),
            ],
            if (_images.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: List.generate(
                  _images.length,
                  (i) => Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          _images[i].startsWith('http')
                              ? _images[i]
                              : '${widget.app.api.baseUrl}${_images[i]}',
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 80,
                            height: 80,
                            color: Colors.black12,
                            child: const Icon(Icons.image),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: InkWell(
                          onTap: () => setState(() => _images.removeAt(i)),
                          child: const CircleAvatar(
                            radius: 10,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.close, size: 12, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../app_state.dart';

/// 发帖（复刻原版）：文本 + 最多 9 图 + 可见性 + 群组。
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
  bool _busy = false;
  bool _uploading = false;
  String? _error;

  static const _visLabels = {
    'public': '👥 所有人可见',
    'private': '🔒 仅自己可见',
    'whitelist': '👥 仅谁可见',
    'blacklist': '🚫 谁不可见',
  };

  Future<void> _pickImage() async {
    // 简单方案：选择文件路径（桌面/安卓可用）
    final path = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = TextEditingController();
        return AlertDialog(
          title: const Text('图片地址'),
          content: TextField(
            controller: c,
            decoration: const InputDecoration(
                hintText: '填入本地图片路径或图片 URL'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, c.text.trim()),
                child: const Text('添加')),
          ],
        );
      },
    );
    if (path == null || path.isEmpty) return;
    if (path.startsWith('http')) {
      if (_images.length >= 9) return _snack('最多 9 张图片');
      setState(() => _images.add(path));
      return;
    }
    final f = File(path);
    if (!f.existsSync()) return _snack('文件不存在');
    setState(() => _uploading = true);
    try {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('${widget.app.api.baseUrl}/api/upload-multi'),
      );
      req.headers['Authorization'] = 'Bearer ${widget.app.api.token}';
      req.files
          .add(await http.MultipartFile.fromPath('files', path));
      final res = await req.send();
      final body = await res.stream.bytesToString();
      final data = jsonDecode(body);
      final urls = (data['urls'] as List?)?.cast<String>() ?? [];
      if (mounted) {
        setState(() {
          _images.addAll(urls);
        });
      }
    } catch (e) {
      _snack('上传失败: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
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
          TextButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? '发布中…' : '发布'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          TextField(
            controller: _text,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: '分享此刻的想法',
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
              DropdownButton<String>(
                value: _visibility,
                items: _visLabels.entries
                    .map((e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _visibility = v ?? 'public'),
              ),
            ],
          ),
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
    );
  }
}

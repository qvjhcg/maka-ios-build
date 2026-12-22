import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../app_state.dart';

/// 按住说话（真实录音 + 上传 /api/upload/media + 发送语音）。
class VoiceRecorderButton extends StatefulWidget {
  const VoiceRecorderButton({
    super.key,
    required this.app,
    required this.onSend,
    this.small = false,
  });

  final AppState app;
  final void Function(String url, int durationSeconds) onSend;
  final bool small;

  @override
  State<VoiceRecorderButton> createState() => _VoiceRecorderButtonState();
}

class _VoiceRecorderButtonState extends State<VoiceRecorderButton> {
  final AudioRecorder _rec = AudioRecorder();
  bool _recording = false;
  bool _uploading = false;
  DateTime? _startedAt;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_recording || _uploading) return;
    try {
      // record 6.x: hasPermission(request: true) 会检查并按需弹出授权对话框
      final granted = await _rec.hasPermission(request: true);
      if (granted != true) {
        _snack('需要麦克风权限才能发送语音');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(), path: path);
      setState(() {
        _recording = true;
        _startedAt = DateTime.now();
      });
      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted) setState(() {});
      });
    } catch (e) {
      _snack('录音失败：$e');
    }
  }

  Future<void> _stop() async {
    if (!_recording) return;
    _ticker?.cancel();
    setState(() => _recording = false);
    String? path;
    try {
      path = await _rec.stop();
    } catch (e) {
      _snack('停止录音失败：$e');
      return;
    }
    final dur = _startedAt == null
        ? 1
        : DateTime.now().difference(_startedAt!).inSeconds.clamp(1, 3600);
    if (path == null) return;
    setState(() => _uploading = true);
    try {
      // 正确路由是 /api/upload/media（之前误写成 /api/upload-media → 404 HTML → jsonDecode 报 unexpected char）
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('${widget.app.api.baseUrl}/api/upload/media'),
      );
      req.headers['Authorization'] = 'Bearer ${widget.app.api.token}';
      req.files.add(await http.MultipartFile.fromPath('file', path));
      final res = await req.send();
      final body = await res.stream.bytesToString();
      dynamic data;
      try {
        data = jsonDecode(body);
      } catch (_) {
        _snack('上传失败（${res.statusCode}）: ${body.length > 120 ? body.substring(0, 120) : body}');
        return;
      }
      final url = (data is Map ? (data['url'] ?? '') : '').toString();
      if (url.isNotEmpty) {
        widget.onSend(url, dur);
      } else {
        _snack('上传失败：${data is Map ? (data['error'] ?? '无返回地址') : data}');
      }
    } catch (e) {
      _snack('上传失败：$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final secs = _startedAt == null
        ? 0
        : DateTime.now().difference(_startedAt!).inSeconds;
    final label = _uploading
        ? '上传中…'
        : _recording
            ? '松开 结束 (${secs}s)'
            : '按住说话';
    return GestureDetector(
      onLongPressStart: (_) => _start(),
      onLongPressEnd: (_) => _stop(),
      child: Container(
        height: widget.small ? 44 : 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: _recording
              ? Colors.red.withOpacity(0.85)
              : Colors.grey.withOpacity(0.2),
          borderRadius: BorderRadius.circular(28),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.mic, size: 20),
            const SizedBox(width: 8),
            Text(label),
          ],
        ),
      ),
    );
  }
}

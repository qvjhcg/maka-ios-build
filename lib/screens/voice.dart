import 'dart:async';

import 'package:flutter/material.dart';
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
      // 统一走 /api/upload/media（带状态码与错误信息处理，见 Api.uploadMedia）
      final url = await widget.app.api.uploadMedia(path!);
      widget.onSend(url, dur);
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

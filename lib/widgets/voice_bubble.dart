import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// 可点击播放的语音气泡。url 为语音文件地址，duration 为秒数。
/// mine=true 时用己方气泡配色。
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({
    super.key,
    required this.url,
    required this.duration,
    this.mine = false,
  });

  final String url;
  final int duration;
  final bool mine;

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  bool _started = false;
  Duration _position = Duration.zero;
  StreamSubscription? _posSub;
  StreamSubscription? _stateSub;
  StreamSubscription? _completeSub;

  @override
  void initState() {
    super.initState();
    _posSub = _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() {
        _playing = s == PlayerState.playing;
        if (s == PlayerState.completed || s == PlayerState.stopped) {
          _position = Duration.zero;
        }
      });
    });
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _position = Duration.zero);
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _stateSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (widget.url.isEmpty) return;
    try {
      if (_playing) {
        await _player.pause();
      } else if (_started && _position > Duration.zero) {
        // 暂停中：继续播放
        await _player.resume();
      } else {
        // 未播放，或已播放到结尾：重新播放
        await _player.play(UrlSource(widget.url));
        _started = true;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('播放失败：$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.duration > 0 ? widget.duration : 1;
    final shown = _playing || _position.inSeconds > 0
        ? _position.inSeconds
        : total;
    final progress = (_position.inSeconds / total).clamp(0.0, 1.0);
    final fg = widget.mine ? Colors.white : Colors.black87;
    return InkWell(
      onTap: _toggle,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: widget.mine ? Colors.indigo : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
              size: 24,
              color: fg,
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 120,
              height: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: fg.withOpacity(0.25),
                  color: fg,
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text("${shown}s",
                style: TextStyle(color: fg, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

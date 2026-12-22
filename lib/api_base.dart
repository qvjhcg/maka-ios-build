import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// 全局 API 客户端。默认连接 https://makazs.xyz（公网 Cloudflare 隧道）。
class Api {
  Api(this.baseUrl);

  final String baseUrl;
  String? token;

  Map<String, String> _headers({bool json = true}) {
    final h = <String, String>{'Accept': 'application/json'};
    if (json) h['Content-Type'] = 'application/json';
    if (token != null) h['Authorization'] = 'Bearer $token';
    return h;
  }

  Future<dynamic> get(String path) async {
    final res = await http.get(Uri.parse('$baseUrl$path'), headers: _headers());
    return _decode(res);
  }

  Future<dynamic> post(String path, [Map<String, dynamic>? body]) async {
    final res = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(res);
  }

  Future<dynamic> put(String path, [Map<String, dynamic>? body]) async {
    final res = await http.put(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(res);
  }

  Future<dynamic> del(String path) async {
    final res = await http.delete(Uri.parse('$baseUrl$path'), headers: _headers());
    return _decode(res);
  }

  /// 把后端返回的相对路径归一化为完整 URL，完整 URL 原样返回。
  String fullUrl(String url) {
    if (url.isEmpty) return url;
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('data:')) {
      return url;
    }
    return '$baseUrl${url.startsWith('/') ? '' : '/'}$url';
  }

  /// 上传媒体文件（图片/语音）到 /api/upload/media，返回归一化后的完整 URL。
  ///
  /// 兼容后端返回 `url` / `path` / `src` / `file_url` / `fileUrl` / `media_url`
  /// 任意字段；对非 2xx、非 JSON 响应给出可读的错误信息。
  Future<String> uploadMedia(String filePath) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/upload/media'),
    );
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    req.headers['Accept'] = 'application/json';
    req.files.add(await http.MultipartFile.fromPath('file', filePath));

    final res = await req.send().timeout(const Duration(seconds: 120));
    final body = await res.stream.bytesToString();

    dynamic data;
    try {
      data = jsonDecode(body);
    } catch (_) {
      // 非 JSON（如 404/502 的 HTML 页面）
      throw ApiException(
        '上传失败 (${res.statusCode})：${body.length > 160 ? '${body.substring(0, 160)}…' : body}',
        res.statusCode,
      );
    }

    if (res.statusCode >= 400) {
      final msg = data is Map && data['error'] is String
          ? data['error'] as String
          : '上传失败 (${res.statusCode})';
      throw ApiException(msg, res.statusCode);
    }

    var url = '';
    if (data is Map) {
      for (final k in const [
        'url',
        'path',
        'src',
        'file_url',
        'fileUrl',
        'media_url',
      ]) {
        final v = data[k];
        if (v is String && v.isNotEmpty) {
          url = v;
          break;
        }
      }
    }
    if (url.isEmpty) {
      throw ApiException('上传成功但未返回文件地址', 200);
    }
    return fullUrl(url);
  }

  dynamic _decode(http.Response res) {
    dynamic data;
    try {
      data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
    } catch (_) {
      data = <String, dynamic>{};
    }
    if (res.statusCode >= 400) {
      final msg = data is Map && data['error'] is String
          ? data['error'] as String
          : '请求失败 (${res.statusCode})';
      throw ApiException(msg, res.statusCode);
    }
    return data;
  }
}

class ApiException implements Exception {
  ApiException(this.message, this.statusCode);
  final String message;
  final int statusCode;
  @override
  String toString() => message;
}

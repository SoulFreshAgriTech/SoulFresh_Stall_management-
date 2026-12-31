import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status = 0]);

  final String message;
  final int status;

  @override
  String toString() => message;
}

/// One place for every call to the FastAPI backend.
class Api {
  String baseUrl = defaultBaseUrl();
  String? token;

  /// Called when the server says the login is no longer valid.
  void Function()? onExpired;

  static const _timeout = Duration(seconds: 25);

  /// Override with: flutter run --dart-define=API_URL=http://192.168.1.5:8003
  static String defaultBaseUrl() {
    const fromBuild = String.fromEnvironment('API_URL');
    if (fromBuild.isNotEmpty) return fromBuild;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // The Android emulator reaches the computer at this address.
      return 'http://10.0.2.2:8003';
    }
    return 'http://127.0.0.1:8003';
  }

  Uri _uri(String path, [Map<String, Object?>? query]) {
    final params = <String, dynamic>{};
    query?.forEach((key, value) {
      if (value == null || value == '') return;
      params[key] =
          value is List ? value.map((v) => '$v').toList() : value.toString();
    });
    final uri = Uri.parse('$baseUrl$path');
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  Map<String, String> get _headers => {
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
  }) async {
    final request = http.Request(method, _uri(path, query));
    request.headers.addAll(_headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _finish(request);
  }

  Future<http.Response> _finish(http.BaseRequest request) async {
    final sentToken = token;
    late final http.Response response;
    try {
      final stream = await request.send().timeout(_timeout);
      response = await http.Response.fromStream(stream).timeout(_timeout);
    } on TimeoutException {
      throw ApiException('The server took too long to answer. Try again.');
    } catch (_) {
      throw ApiException(
          'Cannot reach the server at $baseUrl. Check that it is running and that the address is right.');
    }
    if (response.statusCode >= 400) {
      if (response.statusCode == 401 &&
          sentToken != null &&
          sentToken == token) {
        onExpired?.call();
      }
      throw ApiException(_errorText(response), response.statusCode);
    }
    return response;
  }

  String _errorText(http.Response response) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final detail = data is Map ? data['detail'] : null;
      if (detail is String) return detail;
      if (detail is List) {
        return detail.whereType<Map>().map((e) {
          final loc = e['loc'];
          final field = loc is List && loc.isNotEmpty ? '${loc.last}' : '';
          return '${field.replaceAll('_', ' ')}: ${e['msg']}';
        }).join('\n');
      }
    } catch (_) {
      // The body was not JSON; use the general message below.
    }
    return 'The server returned an error (${response.statusCode}). Try again.';
  }

  dynamic _json(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes));

  Future<Map<String, dynamic>> getMap(String path,
          [Map<String, Object?>? query]) async =>
      _json(await _send('GET', path, query: query)) as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> getList(String path,
      [Map<String, Object?>? query]) async {
    final data = _json(await _send('GET', path, query: query)) as List;
    return data.cast<Map<String, dynamic>>();
  }

  Future<Uint8List> getBytes(String path,
          [Map<String, Object?>? query]) async =>
      (await _send('GET', path, query: query)).bodyBytes;

  Future<Map<String, dynamic>> post(String path, [Object? body]) async =>
      _json(await _send('POST', path, body: body)) as Map<String, dynamic>;

  Future<Map<String, dynamic>> put(String path, Object body) async =>
      _json(await _send('PUT', path, body: body)) as Map<String, dynamic>;

  Future<Map<String, dynamic>> patch(String path, [Object? body]) async =>
      _json(await _send('PATCH', path, body: body)) as Map<String, dynamic>;

  Future<void> delete(String path) async {
    await _send('DELETE', path);
  }

  /// Sends an Excel or PDF file. The server looks at the content to find out
  /// which one it is.
  Future<Map<String, dynamic>> uploadFile(
      String path, String name, Uint8List bytes) async {
    if (bytes.length > 5 * 1024 * 1024) {
      throw ApiException('The file must not be larger than 5 MB.');
    }
    final request = http.MultipartRequest('POST', _uri(path));
    request.headers.addAll(_headers);
    request.files
        .add(http.MultipartFile.fromBytes('file', bytes, filename: name));
    return _json(await _finish(request)) as Map<String, dynamic>;
  }

  Future<void> uploadPhoto(String path, Uint8List bytes) async {
    final isPng = bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50;
    final isJpg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (!isPng && !isJpg) throw ApiException('Choose a JPG or PNG photo.');
    final request = http.MultipartRequest('POST', _uri(path));
    request.headers.addAll(_headers);
    request.files.add(http.MultipartFile.fromBytes(
      'photo',
      bytes,
      filename: isPng ? 'photo.png' : 'photo.jpg',
      contentType: MediaType('image', isPng ? 'png' : 'jpeg'),
    ));
    await _finish(request);
  }
}

final api = Api();

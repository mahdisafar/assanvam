import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);

final class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.details});

  final String message;
  final int? statusCode;
  final Object? details;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

final class ApiClient {
  ApiClient({http.Client? client, FlutterSecureStorage? storage})
      : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  static const _tokenKey = 'hezari_loan_access_token';
  final http.Client _client;
  final FlutterSecureStorage _storage;
  String? _token;
  void Function()? onUnauthorized;

  String? get token => _token;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<void> loadToken() async {
    _token = await _storage.read(key: _tokenKey);
  }

  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
    _token = token;
  }

  Future<void> clearToken() async {
    _token = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<Map<String, dynamic>> getMap(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final data = await _request('GET', path, query: query);
    return _asMap(data);
  }

  Future<List<dynamic>> getList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final data = await _request('GET', path, query: query);
    return _asList(data);
  }

  Future<Map<String, dynamic>> postMap(String path, {Object? body}) async {
    final data = await _request('POST', path, body: body);
    return _asMap(data);
  }

  Future<Map<String, dynamic>> patchMap(String path, {Object? body}) async {
    final data = await _request('PATCH', path, body: body);
    return _asMap(data);
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
  }) async {
    final normalizedBase = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    var uri = Uri.parse('$normalizedBase$normalizedPath');
    if (query != null && query.isNotEmpty) {
      final cleaned = <String, dynamic>{
        for (final entry in query.entries)
          if (entry.value != null && entry.value.toString().isNotEmpty)
            entry.key: entry.value.toString(),
      };
      uri = uri.replace(queryParameters: cleaned);
    }

    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (hasToken) 'Authorization': 'Bearer $_token',
    };

    try {
      final request = http.Request(method, uri)
        ..headers.addAll(headers)
        ..body = body == null ? '' : jsonEncode(body);
      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      final text = utf8.decode(response.bodyBytes, allowMalformed: true);
      dynamic decoded;
      if (text.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(text);
        } on FormatException {
          decoded = null;
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final details =
            decoded is Map<dynamic, dynamic> ? decoded['detail'] : null;
        if (response.statusCode == 401) {
          await clearToken();
          onUnauthorized?.call();
        }
        throw ApiException(
          _errorMessage(response.statusCode, details, text),
          statusCode: response.statusCode,
          details: details ?? decoded,
        );
      }
      return decoded;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        'زمان انتظار پاسخ سرور به پایان رسید. دوباره تلاش کنید.',
      );
    } on http.ClientException {
      throw const ApiException(
        'ارتباط با سرور برقرار نشد. اتصال اینترنت و در دسترس بودن سرویس را بررسی کنید.',
      );
    } on FormatException {
      throw const ApiException('پاسخ سرور قابل خواندن نبود.');
    }
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    throw const ApiException('ساختار پاسخ سرور معتبر نیست.');
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List<dynamic>) return value;
    throw const ApiException('ساختار فهرست پاسخ سرور معتبر نیست.');
  }

  String _errorMessage(int status, Object? details, String rawBody) {
    if (details is String && details.trim().isNotEmpty) return details.trim();
    if (details is List && details.isNotEmpty) {
      final messages = details
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => item['msg'] ?? item['message'])
          .whereType<String>()
          .where((message) => message.trim().isNotEmpty)
          .toList(growable: false);
      if (messages.isNotEmpty) return messages.join(' • ');
    }
    if (details is Map<dynamic, dynamic>) {
      final message = details['message'] ?? details['msg'];
      if (message is String && message.trim().isNotEmpty) return message.trim();
    }
    if (rawBody.trim().isNotEmpty &&
        !rawBody.trim().startsWith('<') &&
        rawBody.length < 300) {
      return rawBody.trim();
    }
    return switch (status) {
      400 => 'اطلاعات ارسالی معتبر نیست. ورودی‌ها را بررسی کنید.',
      401 => 'نام کاربری یا گذرواژه صحیح نیست، یا نشست شما پایان یافته است.',
      403 => 'شما اجازه انجام این کار را ندارید.',
      404 => 'مورد درخواستی پیدا نشد.',
      409 => 'این درخواست با وضعیت فعلی پرونده سازگار نیست.',
      422 => 'برخی اطلاعات ارسالی کامل یا معتبر نیست.',
      500 || 502 || 503 => 'سرور در حال حاضر پاسخ نمی‌دهد. کمی بعد تلاش کنید.',
      _ => 'انجام درخواست ممکن نشد. دوباره تلاش کنید.',
    };
  }

  void close() => _client.close();
}

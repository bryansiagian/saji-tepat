import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// URL API. Ditetapkan saat build: --dart-define=API_BASE_URL=https://server-anda
/// (pengguna aplikasi tidak bisa mengubahnya).
/// Emulator Android memakai 10.0.2.2 untuk mengakses localhost laptop.
const String kDefaultApiBase = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8080');

/// Alamat dashboard web (dibuka di browser dari menu Lainnya).
/// Bisa diganti saat build: --dart-define=WEB_URL=https://domain-lain
const String kWebUrl = String.fromEnvironment('WEB_URL', defaultValue: 'https://sajitepat.web.id');

class ApiException implements Exception {
  final int status;
  final String code;
  final String message;
  final Map<String, String> fields;
  ApiException(this.status, this.code, this.message, [this.fields = const {}]);
  @override
  String toString() => message;
}

/// Penyimpanan token di secure storage (bukan SharedPreferences biasa).
class SecureStore {
  static const _s = FlutterSecureStorage();
  static Future<String?> token() => _s.read(key: 'token');
  static Future<void> setToken(String t) => _s.write(key: 'token', value: t);
  static Future<void> clearToken() => _s.delete(key: 'token');
  // Bersihkan alamat server lama yang dulu bisa diatur manual dari aplikasi.
  static Future<void> clearLegacyBaseUrl() => _s.delete(key: 'base_url');
}

class Api {
  Api._();
  static final Api I = Api._();

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 60),
    sendTimeout: const Duration(seconds: 60),
  ));
  String? _token;
  final String baseUrl = kDefaultApiBase;
  void Function()? onUnauthorized;

  Future<void> init() async {
    _token = await SecureStore.token();
    await SecureStore.clearLegacyBaseUrl();
  }

  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<void> setToken(String? t) async {
    _token = t;
    if (t == null) {
      await SecureStore.clearToken();
    } else {
      await SecureStore.setToken(t);
    }
  }

  Future<dynamic> _req(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.request(
        '$baseUrl$path',
        data: data,
        queryParameters: query,
        options: Options(method: method, headers: {if (_token != null) 'Authorization': 'Bearer $_token'}),
      );
      return res.data;
    } on DioException catch (e) {
      final r = e.response;
      if (r == null) {
        throw ApiException(0, 'NETWORK_ERROR', 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.');
      }
      if (r.statusCode == 401 && _token != null) onUnauthorized?.call();
      final body = r.data is Map ? r.data as Map : const {};
      final fields = <String, String>{};
      if (body['fields'] is Map) {
        (body['fields'] as Map).forEach((k, v) => fields['$k'] = '$v');
      }
      throw ApiException(r.statusCode ?? 0, '${body['code'] ?? 'HTTP_${r.statusCode}'}',
          '${body['message'] ?? 'Terjadi kesalahan. Silakan coba lagi.'}', fields);
    }
  }

  Future<dynamic> get(String p, {Map<String, dynamic>? query}) => _req('GET', p, query: query);
  Future<dynamic> post(String p, [Object? body]) => _req('POST', p, data: body ?? {});
  Future<dynamic> put(String p, Object body) => _req('PUT', p, data: body);
  Future<dynamic> patch(String p, Object body) => _req('PATCH', p, data: body);
  Future<dynamic> delete(String p) => _req('DELETE', p);
  Future<dynamic> upload(String p, FormData form) => _req('POST', p, data: form);
  Future<dynamic> uploadPut(String p, FormData form) => _req('PUT', p, data: form);

  /// URL lengkap foto dari path API ("/media/…").
  String media(String path) => '$baseUrl$path';

  /// Header otorisasi untuk Image.network (foto scan hanya untuk pemilik).
  Map<String, String> get authHeaders => {if (_token != null) 'Authorization': 'Bearer $_token'};
}

String errMsg(Object e) => e is ApiException ? e.message : 'Terjadi kesalahan tak terduga.';

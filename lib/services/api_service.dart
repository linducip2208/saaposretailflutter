import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import 'secure_token_storage.dart';
import 'tenant_service.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  /// HTTP client — dapat diganti di test (mis. MockClient dari http/testing).
  static http.Client client = http.Client();

  /// Dipanggil saat menerima 401 (token kedaluwarsa/dicabut).
  /// Di-wire di main.dart ke logout + navigasi login.
  static void Function()? onUnauthorized;

  /// Dipanggil saat backend menahan akses karena langganan tenant mati
  /// (402 + `SUBSCRIPTION_INACTIVE`). Di-wire di main.dart ke layar info.
  static void Function()? onSubscriptionInactive;

  /// Debounce 401 beruntun (beberapa request paralel) → satu navigasi saja.
  static DateTime? _lastUnauthorizedAt;

  /// Debounce 402 beruntun — satu request batch bisa memicu banyak 402.
  static DateTime? _lastInactiveAt;

  String? _token;

  Future<String?> get token async {
    if (_token != null) return _token;
    _token = await SecureTokenStorage().readToken();
    return _token;
  }

  Future<void> setToken(String token) async {
    _token = token;
    await SecureTokenStorage().writeToken(token);
  }

  Future<void> clearToken() async {
    _token = null;
    await SecureTokenStorage().clearToken();
    // Kunci prefs di-scope per tenant (lihat TenantService.scopeKey)
    // agar profil/outlet toko A tidak terbaca saat login toko B.
    final scope = TenantService().scopeKey;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_name_$scope');
    await prefs.remove('user_email_$scope');
    await prefs.remove('user_role_$scope');
    await prefs.remove('current_outlet_id_$scope');
    // Bersihkan sisa era pra-multi-tenant bila masih ada.
    await prefs.remove('user_name');
    await prefs.remove('user_email');
    await prefs.remove('user_role');
    await prefs.remove('current_outlet_id');
  }

  Map<String, String> _headers({bool auth = true}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth && _token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    // Resolusi tenant backend: subdomain diutamakan; header ini fallback
    // untuk IP/custom-domain yang tidak cocok pola subdomain.
    final slug = TenantService().tenantSlug;
    if (slug != null && slug.isNotEmpty) {
      headers['X-Tenant-Slug'] = slug;
    }
    return headers;
  }

  /// URI absolut ke endpoint API tenant aktif. Dipakai layar yang
  /// membangun request mentah (mis. multipart) agar konsisten dengan
  /// [TenantService.baseUrl] — jangan hard-code [ApiConfig.baseUrl].
  static Uri apiUri(String path, [Map<String, String?>? query]) {
    final base = Uri.parse('${TenantService().baseUrl}$path');
    if (query == null || query.isEmpty) return base;
    final cleaned = <String, String>{};
    query.forEach((key, value) {
      if (value != null && value.isNotEmpty) cleaned[key] = value;
    });
    if (cleaned.isEmpty) return base;
    return base.replace(queryParameters: {...base.queryParameters, ...cleaned});
  }

  /// Header otentikasi + tenant untuk request mentah (multipart/PUT/DELETE
  /// di luar [ApiService]). Token dibaca dari storage bila belum di memori.
  static Future<Map<String, String>> authedHeaders() async {
    String? token = ApiService()._token;
    try {
      token ??= await SecureTokenStorage().readToken();
    } catch (_) {
      // Storage tak tersedia (mis. widget test) — lanjut tanpa token.
    }
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    final slug = TenantService().tenantSlug;
    if (slug != null && slug.isNotEmpty) {
      headers['X-Tenant-Slug'] = slug;
    }
    return headers;
  }

  /// Bangun URI + query parameter yang di-encode aman.
  /// Nilai null/kosong diabaikan agar tidak mengirim `?search=`.
  Uri _uri(String path, Map<String, String?>? query) {
    final base = Uri.parse('${TenantService().baseUrl}$path');
    if (query == null || query.isEmpty) return base;
    final cleaned = <String, String>{};
    query.forEach((key, value) {
      if (value != null && value.isNotEmpty) cleaned[key] = value;
    });
    if (cleaned.isEmpty) return base;
    return base.replace(queryParameters: {...base.queryParameters, ...cleaned});
  }

  Future<dynamic> get(
    String path, {
    bool auth = true,
    Map<String, String?>? query,
  }) async {
    final uri = _uri(path, query);
    final response = await _send(
      () => client.get(uri, headers: _headers(auth: auth)),
    );
    return _handleResponse(response);
  }

  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    bool auth = true,
    Map<String, String?>? query,
  }) async {
    final uri = _uri(path, query);
    final headers = {..._headers(auth: auth), ...?extraHeaders};
    final response = await _send(
      () => client.post(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
    return _handleResponse(response);
  }

  /// Eksekusi request + timeout + normalisasi kegagalan jaringan.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(ApiConfig.requestTimeout);
    } on TimeoutException {
      throw ApiNetworkException(
        'Koneksi ke server timeout. Periksa jaringan lalu coba lagi.',
      );
    } on SocketException {
      throw ApiNetworkException(
        'Tidak dapat terhubung ke server. Periksa jaringan Anda.',
      );
    } on http.ClientException {
      throw ApiNetworkException(
        'Koneksi ke server gagal. Periksa jaringan Anda.',
      );
    }
  }

  dynamic _handleResponse(http.Response response) {
    dynamic body;
    try {
      body = response.body.isNotEmpty ? jsonDecode(response.body) : {};
    } catch (_) {
      body = {};
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    if (response.statusCode == 401) {
      _token = null;
      // Bersihkan juga token tersimpan — jangan hanya di memori.
      unawaited(() async {
        try {
          await clearToken();
        } catch (_) {
          // Storage tidak tersedia (mis. unit test) — abaikan.
        }
      }());
      final now = DateTime.now();
      if (_lastUnauthorizedAt == null ||
          now.difference(_lastUnauthorizedAt!) > const Duration(seconds: 3)) {
        _lastUnauthorizedAt = now;
        onUnauthorized?.call();
      }
    }
    if (response.statusCode == 402 &&
        body is Map &&
        body['code'] == 'SUBSCRIPTION_INACTIVE') {
      final now = DateTime.now();
      if (_lastInactiveAt == null ||
          now.difference(_lastInactiveAt!) > const Duration(seconds: 3)) {
        _lastInactiveAt = now;
        onSubscriptionInactive?.call();
      }
    }
    throw ApiException(
      statusCode: response.statusCode,
      message:
          (body is Map ? body['message'] : null) ??
          _humanMessage(response.statusCode),
      errors: body is Map ? body['errors'] : null,
      // Payload mentah (mis. daftar toko pada 409 MULTIPLE_TENANTS).
      data: body is Map ? Map<String, dynamic>.from(body) : null,
    );
  }

  /// Pesan manusiawi (Bahasa Indonesia) per status HTTP.
  static String _humanMessage(int status) {
    switch (status) {
      case 400:
        return 'Permintaan tidak valid.';
      case 401:
        return 'Sesi berakhir, silakan login kembali.';
      case 402:
        return 'Langganan toko tidak aktif. Hubungi pemilik toko.';
      case 403:
        return 'Anda tidak memiliki akses.';
      case 404:
        return 'Data tidak ditemukan.';
      case 409:
        return 'Data bentrok, coba lagi.';
      case 422:
        return 'Data tidak valid, periksa isian.';
      case 429:
        return 'Terlalu banyak percobaan, tunggu sebentar.';
      case 500:
        return 'Server bermasalah, coba lagi.';
      case 502:
      case 503:
        return 'Server sibuk, coba lagi.';
      default:
        if (status >= 500) return 'Server bermasalah, coba lagi.';
        return 'Request gagal.';
    }
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final dynamic errors;

  /// Payload mentah respons error (mis. `tenants` pada 409 MULTIPLE_TENANTS).
  final Map<String, dynamic>? data;

  ApiException({
    required this.statusCode,
    required this.message,
    this.errors,
    this.data,
  });

  /// True bila server meminta pemilih toko (multi-tenant, tanpa petunjuk).
  bool get isMultipleTenants =>
      statusCode == 409 && (data?['code'] == 'MULTIPLE_TENANTS');

  /// Daftar toko kandidat dari respons 409.
  List<TenantChoice> get tenants {
    final list = data?['tenants'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((m) => TenantChoice.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  @override
  String toString() => message;
}

/// Satu kandidat toko dari respons 409 MULTIPLE_TENANTS.
class TenantChoice {
  final String slug;
  final String companyName;
  final String role;

  const TenantChoice({
    required this.slug,
    required this.companyName,
    required this.role,
  });

  factory TenantChoice.fromJson(Map<String, dynamic> json) {
    return TenantChoice(
      slug: (json['slug'] ?? '').toString(),
      companyName: (json['company_name'] ?? json['slug'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
    );
  }
}

/// Kegagalan jaringan (timeout / tidak dapat terhubung ke server).
/// Dibedakan dari error HTTP agar pemanggil bisa fallback ke antrean offline.
/// [statusCode] = 0 karena tidak ada respons HTTP.
class ApiNetworkException extends ApiException {
  ApiNetworkException(String message) : super(statusCode: 0, message: message);
}

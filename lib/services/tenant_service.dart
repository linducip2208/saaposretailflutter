import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';

/// Identitas tenant SaaS yang aktif di perangkat ini.
///
/// Satu aplikasi melayani banyak toko: kasir memilih "kode toko" (slug)
/// sekali, lalu semua request memakai base URL subdomain tenant tersebut
/// (`https://{slug}.{central}/api/v1`) + header `X-Tenant-Slug` sebagai
/// fallback resolusi backend.
///
/// Token, outlet, dan antrean offline di-scope per tenant di lapisan
/// masing-masing ([SecureTokenStorage], [AuthService], [OfflineSyncService])
/// memakai [scopeKey], sehingga ganti toko tidak mencampur sesi/data.
class TenantService {
  static final TenantService _instance = TenantService._();
  factory TenantService() => _instance;
  TenantService._();

  static const _slugKey = 'saas_tenant_slug';
  static const _centralKey = 'saas_central_domain';
  static const _customUrlKey = 'saas_custom_base_url';

  static final RegExp slugPattern = RegExp(r'^[a-z0-9][a-z0-9_]{2,31}$');

  String? _slug;
  String? _central;
  String? _customUrl;

  /// Muat konfigurasi tersimpan. Dipanggil sekali saat startup
  /// (`main()`); tanpa ini service berlaku sebagai belum dikonfigurasi.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _slug = prefs.getString(_slugKey);
    _central = prefs.getString(_centralKey);
    _customUrl = prefs.getString(_customUrlKey);
  }

  /// Normalisasi input kasir: lowercase + trim.
  static String normalizeSlug(String input) =>
      input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');

  static bool isValidSlug(String slug) => slugPattern.hasMatch(slug);

  String? get tenantSlug {
    return _slug;
  }

  bool get isConfigured {
    return _slug != null &&
        _slug!.isNotEmpty &&
        (_customUrl != null && _customUrl!.isNotEmpty || _central != null);
  }

  /// Kunci scope untuk token/prefs/DB per tenant, mis. `toko_uji`.
  /// Tanpa konfigurasi → 'default' (mode server tunggal legacy).
  String get scopeKey {
    final slug = _slug;
    if (slug == null || slug.isEmpty) return 'default';
    final host = _hostOf(baseUrl).replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '${slug}_$host';
  }

  String get centralDomain {
    return _central ?? ApiConfig.centralDomain;
  }

  /// Base URL API aktif. Prioritas: custom URL override → subdomain tenant
  /// → default tunggal (belum dikonfigurasi / mode legacy).
  String get baseUrl {
    final custom = _customUrl;
    if (custom != null && custom.isNotEmpty) return custom;
    final slug = _slug;
    final central = _central ?? ApiConfig.centralDomain;
    if (slug != null && slug.isNotEmpty) {
      return 'https://$slug.$central/api/v1';
    }
    return ApiConfig.baseUrl;
  }

  static String _hostOf(String url) {
    try {
      return Uri.parse(url).host;
    } catch (_) {
      return url;
    }
  }

  /// Simpan konfigurasi toko. Melempar [ArgumentError] bila slug invalid.
  Future<void> configure({
    required String slug,
    String? centralDomain,
    String? customBaseUrl,
  }) async {
    final clean = normalizeSlug(slug);
    if (!isValidSlug(clean)) {
      throw ArgumentError(
        'Kode toko tidak valid (huruf kecil/angka/underscore, 3-32 karakter).',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_slugKey, clean);
    if (centralDomain != null && centralDomain.trim().isNotEmpty) {
      await prefs.setString(_centralKey, centralDomain.trim().toLowerCase());
    }
    if (customBaseUrl != null) {
      final url = customBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      if (url.isEmpty) {
        await prefs.remove(_customUrlKey);
      } else {
        await prefs.setString(_customUrlKey, url);
      }
    }
    _slug = clean;
    if (centralDomain != null && centralDomain.trim().isNotEmpty) {
      _central = centralDomain.trim().toLowerCase();
    }
    _customUrl = prefs.getString(_customUrlKey);
  }

  /// Keluar dari toko ini (dipakai "Ganti toko" di Pengaturan).
  /// Token/sesi per-tenant TIDAK dihapus agar login ulang cepat.
  Future<void> clearConfiguration() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_slugKey);
    await prefs.remove(_centralKey);
    await prefs.remove(_customUrlKey);
    _slug = null;
    _central = null;
    _customUrl = null;
  }

  /// Cek brand tenant ke server (endpoint publik, tanpa auth).
  /// Mengembalikan nama brand bila server + slug valid, null bila tidak
  /// terjangkau — dipakai konfirmasi di layar pilih toko.
  Future<String?> fetchBrandName({
    required String slug,
    String? centralDomain,
    String? customBaseUrl,
    http.Client? client,
  }) async {
    final clean = normalizeSlug(slug);
    if (!isValidSlug(clean)) return null;
    final central = (centralDomain ?? this.centralDomain).trim().toLowerCase();
    final base = (customBaseUrl != null && customBaseUrl.trim().isNotEmpty)
        ? customBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : 'https://$clean.$central/api/v1';
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(
            Uri.parse('$base/brand'),
            headers: {
              'Accept': 'application/json',
              'X-Tenant-Slug': clean,
            },
          )
          .timeout(ApiConfig.requestTimeout);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      final data = body is Map ? body['data'] : null;
      // Backend baru mengirim `name` (alias); backend lama hanya
      // `business_name` — dukung keduanya.
      final name = data is Map
          ? (data['name'] ?? data['business_name'])
          : (body is Map ? body['name'] : null);
      if (name is String && name.isNotEmpty) return name;
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Dipakai test untuk reset state tanpa SharedPreferences.
  void debugSetTestValues({String? slug, String? central, String? customUrl}) {
    _slug = slug;
    _central = central;
    _customUrl = customUrl;
  }
}

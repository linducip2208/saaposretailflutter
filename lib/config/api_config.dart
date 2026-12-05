class ApiConfig {
  /// Alamat API produksi default (mode server tunggal legacy); dapat
  /// dioverride saat build untuk staging/lokal tanpa mengubah kode:
  /// `flutter build apk --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1`
  ///
  /// Mode SaaS: [TenantService] menghitung base URL per toko
  /// (`https://{slug}.{central}/api/v1`); nilai ini hanya fallback bila
  /// toko belum dipilih.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://posretail.whitelabel.co.id/api/v1',
  );

  /// Domain central SaaS (tanpa scheme). Override:
  /// `flutter build apk --dart-define=SAAS_CENTRAL_DOMAIN=toko.example.id`
  static const String centralDomain = String.fromEnvironment(
    'SAAS_CENTRAL_DOMAIN',
    defaultValue: 'posretail.whitelabel.co.id',
  );

  /// Batas tunggu total per request HTTP (connect + baca respons).
  static const Duration requestTimeout = Duration(seconds: 15);
}

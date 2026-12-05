import 'dart:convert';

import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saas_pos_retail/services/api_service.dart';
import 'package:saas_pos_retail/services/auth_service.dart';
import 'package:saas_pos_retail/services/tenant_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    FlutterSecureStoragePlatform.instance =
        TestFlutterSecureStoragePlatform({});
    SharedPreferences.setMockInitialValues({});
  });

  setUp(() {
    TenantService().debugSetTestValues();
    ApiService.client = http.Client();
  });

  tearDown(() {
    ApiService.client = http.Client();
    TenantService().debugSetTestValues();
  });

  test('409 MULTIPLE_TENANTS membawa daftar toko', () async {
    ApiService.client = MockClient((request) async {
      expect(request.headers['X-Tenant-Slug'], isNull);
      return http.Response(
        jsonEncode({
          'message': 'Pilih toko untuk melanjutkan.',
          'code': 'MULTIPLE_TENANTS',
          'tenants': [
            {'slug': 'toko_a', 'company_name': 'Toko A', 'role': 'kasir'},
            {'slug': 'toko_b', 'company_name': 'Toko B', 'role': 'owner'},
          ],
        }),
        409,
      );
    });

    try {
      await AuthService().login('sama@toko.test', 'password');
      fail('seharusnya melempar ApiException');
    } on ApiException catch (e) {
      expect(e.isMultipleTenants, isTrue);
      expect(e.tenants, hasLength(2));
      expect(e.tenants.first.slug, 'toko_a');
      expect(e.tenants.first.companyName, 'Toko A');
    }
  });

  test('login dengan tenant_slug mengirim header + body', () async {
    String? header;
    Map<String, dynamic>? sentBody;
    ApiService.client = MockClient((request) async {
      header = request.headers['X-Tenant-Slug'];
      sentBody = request.body.isNotEmpty
          ? jsonDecode(request.body) as Map<String, dynamic>
          : null;
      return http.Response(
        jsonEncode({
          'token': 'tok-123',
          'user': {'id': 1, 'name': 'U', 'email': 'u@t.id'},
        }),
        200,
      );
    });

    await AuthService().login('u@t.id', 'password', tenantSlug: 'toko_b');
    expect(header, 'toko_b');
    expect(sentBody?['tenant_slug'], 'toko_b');
  });

  test('409 tanpa tenants → daftar kosong, bukan crash', () {
    final e = ApiException(
      statusCode: 409,
      message: 'x',
      data: {'code': 'MULTIPLE_TENANTS'},
    );
    expect(e.isMultipleTenants, isTrue);
    expect(e.tenants, isEmpty);
  });
}

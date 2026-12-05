import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saas_pos_retail/services/api_service.dart';
import 'package:saas_pos_retail/services/tenant_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TenantService().debugSetTestValues();
    ApiService.client = http.Client();
  });

  tearDown(() {
    ApiService.client = http.Client();
    TenantService().debugSetTestValues();
  });

  group('TenantService slug', () {
    test('normalisasi lowercase + trim', () {
      expect(TenantService.normalizeSlug('  Toko_UJI  '), 'toko_uji');
    });

    test('validasi pola backend', () {
      expect(TenantService.isValidSlug('toko_uji'), isTrue);
      expect(TenantService.isValidSlug('t1'), isFalse);
      expect(TenantService.isValidSlug('Slug Buruk!'), isFalse);
      expect(TenantService.isValidSlug('TOKO'), isFalse);
    });
  });

  group('TenantService baseUrl', () {
    test('tanpa konfigurasi → fallback default tunggal', () {
      expect(TenantService().isConfigured, isFalse);
      expect(
        TenantService().baseUrl,
        'https://posretail.whitelabel.co.id/api/v1',
      );
      expect(TenantService().scopeKey, 'default');
    });

    test('dengan slug → subdomain central', () {
      TenantService().debugSetTestValues(
        slug: 'toko_uji',
        central: 'toko.example.id',
      );
      expect(TenantService().isConfigured, isTrue);
      expect(
        TenantService().baseUrl,
        'https://toko_uji.toko.example.id/api/v1',
      );
      expect(TenantService().scopeKey.startsWith('toko_uji_'), isTrue);
    });

    test('custom URL override menang atas subdomain', () {
      TenantService().debugSetTestValues(
        slug: 'toko_uji',
        central: 'toko.example.id',
        customUrl: 'http://10.0.2.2:8000/api/v1',
      );
      expect(
        TenantService().baseUrl,
        'http://10.0.2.2:8000/api/v1',
      );
    });
  });

  group('ApiService tenant', () {
    test('header X-Tenant-Slug terkirim + base subdomain dipakai', () async {
      TenantService().debugSetTestValues(
        slug: 'toko_uji',
        central: 'toko.example.id',
      );
      String? header;
      Uri? url;
      ApiService.client = MockClient((request) async {
        header = request.headers['X-Tenant-Slug'];
        url = request.url;
        return http.Response('{}', 200);
      });
      await ApiService().get('/products', auth: false);
      expect(header, 'toko_uji');
      expect(url.toString().startsWith('https://toko_uji.toko.example.id'),
          isTrue);
    });

    test('tanpa tenant → tanpa header, base default', () async {
      String? header;
      Uri? url;
      ApiService.client = MockClient((request) async {
        header = request.headers['X-Tenant-Slug'];
        url = request.url;
        return http.Response('{}', 200);
      });
      await ApiService().get('/products', auth: false);
      expect(header, isNull);
      expect(url.toString().startsWith('https://posretail.whitelabel.co.id'),
          isTrue);
    });
  });

  group('TenantService.fetchBrandName', () {    test('brand valid dari envelope data', () async {
      final client = MockClient((request) async {
        expect(request.headers['X-Tenant-Slug'], 'toko_uji');
        return http.Response(
          jsonEncode({
            'data': {'name': 'Toko Uji'}
          }),
          200,
        );
      });
      final name = await TenantService().fetchBrandName(
        slug: 'toko_uji',
        centralDomain: 'toko.example.id',
        client: client,
      );
      expect(name, 'Toko Uji');
    });

    test('server 404 → null', () async {
      final client = MockClient((_) async => http.Response('x', 404));
      final name = await TenantService().fetchBrandName(
        slug: 'toko_uji',
        centralDomain: 'toko.example.id',
        client: client,
      );
      expect(name, isNull);
    });

    test('slug invalid → null tanpa request', () async {
      var called = false;
      final client = MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      });
      final name = await TenantService().fetchBrandName(
        slug: 'buruk!',
        centralDomain: 'toko.example.id',
        client: client,
      );
      expect(name, isNull);
      expect(called, isFalse);
    });
  });

  group('402 SUBSCRIPTION_INACTIVE', () {
    setUp(() {
      ApiService.onSubscriptionInactive = null;
    });

    tearDown(() {
      ApiService.onSubscriptionInactive = null;
    });

    test('callback dipicu sekali walau 402 paralel', () async {
      var calls = 0;
      ApiService.onSubscriptionInactive = () => calls++;
      ApiService.client = MockClient((_) async => http.Response(
            jsonEncode({
              'message': 'Langganan tidak aktif.',
              'code': 'SUBSCRIPTION_INACTIVE'
            }),
            402,
          ));
      Future<void> hit() async {
        try {
          await ApiService().get('/products', auth: false);
        } on ApiException catch (e) {
          expect(e.statusCode, 402);
        }
      }

      await Future.wait([hit(), hit(), hit()]);
      expect(calls, 1);
    });

    test('402 tanpa code khusus → tanpa callback', () async {
      var calls = 0;
      ApiService.onSubscriptionInactive = () => calls++;
      ApiService.client = MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Payment Required'}),
          402,
        ),
      );
      try {
        await ApiService().get('/products', auth: false);
        fail('seharusnya melempar ApiException');
      } on ApiException catch (e) {
        expect(e.statusCode, 402);
        // Pesan server dipakai apa adanya (bukan pesan manusiawi).
        expect(e.message, 'Payment Required');
      }
      expect(calls, 0);
    });
  });

  group('custom base URL (dev/emulator)', () {
    test('configure menyimpan override + baseUrl memakainya', () async {
      await TenantService().configure(
        slug: 'toko_uji',
        centralDomain: 'toko.example.id',
        customBaseUrl: 'http://10.0.2.2:8000/api/v1/',
      );
      expect(
        TenantService().baseUrl,
        'http://10.0.2.2:8000/api/v1',
      );
      expect(TenantService().isConfigured, isTrue);
    });

    test('fetchBrandName memakai custom URL + fallback business_name',
        () async {
      var url = '';
      final client = MockClient((request) async {
        url = request.url.toString();
        return http.Response(
          jsonEncode({
            'data': {'business_name': 'Toko Lama'}
          }),
          200,
        );
      });
      final name = await TenantService().fetchBrandName(
        slug: 'toko_uji',
        customBaseUrl: 'http://10.0.2.2:8000/api/v1/',
        client: client,
      );
      expect(url.startsWith('http://10.0.2.2:8000/api/v1/brand'), isTrue);
      expect(name, 'Toko Lama');
    });
  });
}

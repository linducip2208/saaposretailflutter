import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:saas_pos_retail/l10n/lang_provider.dart';
import 'package:saas_pos_retail/providers/auth_provider.dart';
import 'package:saas_pos_retail/screens/auth/tenant_picker_screen.dart';
import 'package:saas_pos_retail/services/api_service.dart';

Widget _wrap(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => LangProvider()),
      ChangeNotifierProvider(create: (_) => AuthProvider()),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('pemilih toko menampilkan daftar + tombol per toko', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        TenantPickerScreen(
          email: 'sama@toko.test',
          password: 'x',
          tenants: [
            TenantChoice(
              slug: 'toko_a',
              companyName: 'Toko A',
              role: 'kasir',
            ),
            TenantChoice(slug: 'toko_b', companyName: 'Toko B', role: ''),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Toko A'), findsOneWidget);
    expect(find.text('Toko B'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
    expect(find.byType(ElevatedButton), findsNothing);
  });
}

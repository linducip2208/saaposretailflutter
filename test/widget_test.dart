import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:saas_pos_retail/main.dart';

void main() {
  testWidgets('Splash screen renders SaaS POS Retail branding', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.byType(Image), findsOneWidget);

    expect(find.text('SaaS POS Retail'), findsOneWidget);

    expect(find.text('Mudah • Cepat • Terpercaya'), findsOneWidget);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}

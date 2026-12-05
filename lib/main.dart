import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'l10n/lang_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/order_provider.dart';
import 'providers/product_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/server_setup_screen.dart';
import 'screens/auth/subscription_inactive_screen.dart';
import 'screens/outlet/outlet_selection_screen.dart';
import 'services/api_service.dart';
import 'services/offline_sync_service.dart';
import 'services/tenant_service.dart';
import 'theme/app_theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  // Identitas tenant wajib dimuat sebelum request apa pun dibuat.
  await TenantService().load();

  // Token kedaluwarsa (401) di mana pun → bersihkan sesi lokal,
  // kosongkan keranjang, lalu kembali ke layar masuk.
  ApiService.onUnauthorized = () {
    final navContext = navigatorKey.currentContext;
    if (navContext != null) {
      navContext.read<AuthProvider>().expireSession();
      navContext.read<CartProvider>().clear();
    }
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  };

  // Langganan tenant mati (402) di mana pun → layar info + opsi
  // coba lagi / ganti toko. Sesi lokal dipertahankan (bukan 401).
  ApiService.onSubscriptionInactive = () {
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SubscriptionInactiveScreen()),
      (_) => false,
    );
  };

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LangProvider()..load()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => OrderProvider()),
        ChangeNotifierProvider(create: (_) => ProductProvider()),
      ],
      child: Consumer<LangProvider>(
        builder: (context, lang, _) => MaterialApp(
          title: 'SaaS POS Retail',
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.light,
          locale: lang.locale,
          home: const SplashScreen(),
        ),
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Navigasi (pushReplacement) tidak boleh jalan saat build pertama;
    // tunda sampai frame selesai agar aman di test maupun produksi.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAuth());
  }

  Future<void> _checkAuth() async {
    // SaaS: toko wajib dipilih dulu sebelum login.
    if (!TenantService().isConfigured) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const ServerSetupScreen()),
      );
      return;
    }
    // Buka antrean offline milik toko ini (isolasi antar tenant).
    try {
      await OfflineSyncService().init();
    } catch (_) {}
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final loggedIn = await auth.tryAutoLogin();

    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => loggedIn ? const OutletGate() : const LoginScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.primary, AppColors.primaryDark],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
                child: Image.asset(
                  'assets/app_icon.png',
                  width: 72,
                  height: 72,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text(
                'SaaS POS Retail',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Mudah • Cepat • Terpercaya',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../l10n/s.dart';
import '../../services/tenant_service.dart';
import '../../theme/app_theme.dart';
import 'login_screen.dart';
import 'server_setup_screen.dart';

/// Ditampilkan saat backend menahan akses (402 SUBSCRIPTION_INACTIVE):
/// trial/grace habis atau langganan ditangguhkan. Data toko utuh di server —
/// kasir tidak bisa transaksi sampai pemilik memperpanjang.
class SubscriptionInactiveScreen extends StatelessWidget {
  const SubscriptionInactiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.pause_circle_outline,
                      size: 56,
                      color: Colors.orange,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    S.t(context, 'Langganan toko tidak aktif'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    S.t(
                      context,
                      'Masa trial atau langganan {toko} telah berakhir. Data aman di server — hubungi pemilik toko untuk memperpanjang.',
                      {'toko': TenantService().tenantSlug ?? '-'},
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const LoginScreen(),
                        ),
                        (_) => false,
                      ),
                      child: Text(
                        S.t(context, 'Coba lagi'),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(
                        builder: (_) => const ServerSetupScreen(),
                      ),
                      (_) => false,
                    ),
                    icon: const Icon(Icons.storefront_outlined, size: 18),
                    label: Text(S.t(context, 'Ganti toko')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

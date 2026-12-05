import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/s.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/app_snackbar.dart';
import '../outlet/outlet_selection_screen.dart';

/// Tampil bila satu akun terdaftar di banyak toko (409 MULTIPLE_TENANTS).
/// Pengguna memilih toko, lalu login diulang dengan petunjuk tenant.
class TenantPickerScreen extends StatefulWidget {
  final String email;
  final String password;
  final List<TenantChoice> tenants;

  const TenantPickerScreen({
    super.key,
    required this.email,
    required this.password,
    required this.tenants,
  });

  @override
  State<TenantPickerScreen> createState() => _TenantPickerScreenState();
}

class _TenantPickerScreenState extends State<TenantPickerScreen> {
  String? _busySlug;
  String? _error;

  Future<void> _pick(TenantChoice tenant) async {
    setState(() {
      _busySlug = tenant.slug;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    try {
      final ok = await auth.login(
        widget.email,
        widget.password,
        tenantSlug: tenant.slug,
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const OutletGate()),
          (_) => false,
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _busySlug = null;
      });
      showAppSnackbar(context, e.message, type: SnackType.error);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busySlug = null;
      });
    } finally {
      if (mounted && _busySlug == tenant.slug && _error == null) {
        setState(() => _busySlug = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(S.t(context, 'Pilih Toko'))),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            S.t(context, 'Akun ini terdaftar di beberapa toko. Pilih toko untuk masuk.'),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: AppColors.error.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
              ),
            ),
          ...widget.tenants.map(
            (t) => Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(
                  t.companyName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${t.slug}${t.role.isNotEmpty ? ' • ${t.role}' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: _busySlug == t.slug
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _busySlug == null ? () => _pick(t) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/s.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/product_provider.dart';
import '../../services/offline_sync_service.dart';
import '../../services/tenant_service.dart';
import '../../theme/app_theme.dart';
import 'login_screen.dart';

/// Langkah pertama SaaS: kasir memasukkan kode toko (slug) + domain central
/// (atau URL staging kustom). Kode diverifikasi ke server (`GET /brand`)
/// sebelum disimpan agar salah ketik langsung ketahuan.
class ServerSetupScreen extends StatefulWidget {
  /// True bila dibuka dari Pengaturan (ada tombol kembali).
  final bool canPop;

  const ServerSetupScreen({super.key, this.canPop = false});

  @override
  State<ServerSetupScreen> createState() => _ServerSetupScreenState();
}

class _ServerSetupScreenState extends State<ServerSetupScreen> {
  final _slugCtrl = TextEditingController();
  final _centralCtrl = TextEditingController();
  final _customUrlCtrl = TextEditingController();
  bool _checking = false;
  bool _saving = false;
  String? _brandName;
  String? _error;

  String? get _customUrlOrNull {
    final v = _customUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    return v.isEmpty ? null : v;
  }

  @override
  void initState() {
    super.initState();
    _centralCtrl.text = TenantService().centralDomain;
    final existing = TenantService().tenantSlug;
    if (existing != null) _slugCtrl.text = existing;
  }

  @override
  void dispose() {
    _slugCtrl.dispose();
    _centralCtrl.dispose();
    _customUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final slug = TenantService.normalizeSlug(_slugCtrl.text);
    if (!TenantService.isValidSlug(slug)) {
      setState(() {
        _error = S.tn(
          context,
          'Kode toko tidak valid (huruf kecil/angka/underscore, 3-32 karakter).',
        );
        _brandName = null;
      });
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
      _brandName = null;
    });
    final name = await TenantService().fetchBrandName(
      slug: slug,
      centralDomain: _centralCtrl.text.trim().isEmpty
          ? null
          : _centralCtrl.text.trim(),
      customBaseUrl: _customUrlOrNull,
    );
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (name == null) {
        _error = S.tn(
          context,
          'Toko tidak ditemukan di server ini. Periksa kode & alamat server.',
        );
      } else {
        _brandName = name;
      }
    });
  }

  Future<void> _save() async {
    final slug = TenantService.normalizeSlug(_slugCtrl.text);
    if (!TenantService.isValidSlug(slug)) {
      setState(() {
        _error = S.tn(
          context,
          'Kode toko tidak valid (huruf kecil/angka/underscore, 3-32 karakter).',
        );
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await TenantService().configure(
        slug: slug,
        centralDomain: _centralCtrl.text.trim().isEmpty
            ? null
            : _centralCtrl.text.trim(),
        customBaseUrl: _customUrlCtrl.text,
      );
      // Antrean offline pindah ke DB toko ini (isolasi antar tenant).
      await OfflineSyncService().init();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
      return;
    }
    if (!mounted) return;
    // Reset sesi + cache in-memory agar tidak membawa user/katalog/order
    // toko lama ke toko baru (token per-tenant tetap tersimpan).
    try {
      context.read<AuthProvider>().expireSession();
      context.read<CartProvider>().clear();
      context.read<ProductProvider>().clear();
      context.read<OrderProvider>().clear();
    } catch (_) {}
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(S.t(context, 'Pilih Toko')),
        automaticallyImplyLeading: widget.canPop,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/app_icon.png', width: 72, height: 72),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    S.t(context, 'Sambungkan ke toko Anda'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    S.t(
                      context,
                      'Satu aplikasi untuk semua cabang. Masukkan kode toko dari admin.',
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  TextField(
                    controller: _slugCtrl,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: S.t(context, 'Kode toko'),
                      hintText: 'toko_uji',
                      prefixIcon: const Icon(Icons.storefront_outlined),
                    ),
                    onSubmitted: (_) => _check(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _centralCtrl,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: S.t(context, 'Alamat server'),
                      prefixIcon: const Icon(Icons.dns_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _customUrlCtrl,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: S.t(context, 'URL kustom (opsional)'),
                      hintText: 'http://10.0.2.2:8000/api/v1',
                      prefixIcon: const Icon(Icons.link_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: _checking ? null : _check,
                    icon: _checking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search),
                    label: Text(S.t(context, 'Cek toko')),
                  ),
                  if (_brandName != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: Colors.green.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            color: Colors.green,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _brandName!,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: AppColors.primary,
                                strokeWidth: 2.4,
                              ),
                            )
                          : Text(
                              S.t(context, 'Simpan & lanjutkan'),
                              style: const TextStyle(fontSize: 16),
                            ),
                    ),
                  ),
                  if (widget.canPop) ...[
                    const SizedBox(height: AppSpacing.sm),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(S.t(context, 'Batal')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

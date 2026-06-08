import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/widgets/sync_icon_button.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/services/access_control_service.dart';
import '../../auth/types/shared_access_config.dart';

class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final AccessControlService _accessService = AccessControlService();
  SharedAccessConfig? _accessConfig;
  bool _loadingAccess = false;
  String? _accessError;

  @override
  void initState() {
    super.initState();
    _loadAccessConfig();
  }

  Future<void> _loadAccessConfig() async {
    setState(() {
      _loadingAccess = true;
      _accessError = null;
    });
    try {
      final config = await _accessService.getConfig();
      if (!mounted) return;
      setState(() => _accessConfig = config);
    } catch (e) {
      if (!mounted) return;
      setState(() => _accessError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingAccess = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!
        : user?.email?.split('@').first ?? 'Administrador';
    final email = user?.email ?? '';
    final initials = _initials(name);
    final isOwner = _accessConfig?.isOwner(user?.uid) ?? false;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Perfil'),
        actions: const [SyncIconButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 86,
                  height: 86,
                  decoration: const BoxDecoration(
                    color: AppTheme.primaryBlue,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  email,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          _InfoTile(
            icon: Icons.admin_panel_settings_outlined,
            title: 'Rol',
            subtitle: isOwner ? 'Propietario (owner)' : 'Colaborador',
            color: AppTheme.primaryBlue,
          ),
          const SizedBox(height: 10),
          _InfoTile(
            icon: Icons.apartment_rounded,
            title: 'Sistema',
            subtitle: 'Mi Arriendo — Gestión de Arriendos',
            color: Colors.indigo,
          ),
          const SizedBox(height: 10),
          _InfoTile(
            icon: Icons.wifi_off_rounded,
            title: 'Arquitectura',
            subtitle: 'Offline-First con sincronización a Firebase Firestore',
            color: Colors.teal,
          ),
          const SizedBox(height: 10),
          _InfoTile(
            icon: Icons.school_outlined,
            title: 'Contexto',
            subtitle: 'Proyecto de Tesis — PUCE, Ingeniería en Sistemas',
            color: Colors.orange,
          ),

          // ─── Gestión de cuentas autorizadas (solo owner) ─────────────────
          const SizedBox(height: 24),
          _AuthorizedAccountsCard(
            config: _accessConfig,
            loading: _loadingAccess,
            error: _accessError,
            isOwner: isOwner,
            onAdd: (email) async {
              final updated = await _accessService.addAuthorizedEmail(email);
              if (mounted) setState(() => _accessConfig = updated);
            },
            onRemove: (email) async {
              final updated = await _accessService.removeAuthorizedEmail(email);
              if (mounted) setState(() => _accessConfig = updated);
            },
            onReload: _loadAccessConfig,
          ),

          const SizedBox(height: 32),
          OutlinedButton.icon(
            onPressed: () => _confirmLogout(context),
            icon: const Icon(Icons.logout_rounded, color: Colors.red),
            label: const Text(
              'Cerrar sesión',
              style: TextStyle(
                color: Colors.red,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: const BorderSide(color: Colors.red),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    return parts
        .take(2)
        .map((p) => p.isNotEmpty ? p[0].toUpperCase() : '')
        .join();
  }

  void _confirmLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Estás seguro de que deseas cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              // Capturamos el navigator ANTES del await para evitar
              // referencias a BuildContext tras async gap.
              final navigator = Navigator.of(context, rootNavigator: true);
              await context.read<AuthProvider>().logout();
              // Desmontamos la ProfileView (y cualquier otra pantalla
              // pusheada). Tras este pop, el AuthWrapper ya tiene
              // user == null y muestra LoginScreen automáticamente.
              if (!navigator.mounted) return;
              navigator.popUntil((route) => route.isFirst);
            },
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 6,
        ),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tarjeta de gestión de cuentas autorizadas (solo visible para el owner)
// ─────────────────────────────────────────────────────────────────────────────

class _AuthorizedAccountsCard extends StatelessWidget {
  final SharedAccessConfig? config;
  final bool loading;
  final String? error;
  final bool isOwner;
  final Future<void> Function(String email) onAdd;
  final Future<void> Function(String email) onRemove;
  final VoidCallback onReload;

  const _AuthorizedAccountsCard({
    required this.config,
    required this.loading,
    required this.error,
    required this.isOwner,
    required this.onAdd,
    required this.onRemove,
    required this.onReload,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.group_outlined,
                  color: AppTheme.primaryBlue,
                  size: 22,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Cuentas autorizadas',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                ),
                if (config != null)
                  Text(
                    '${config!.accountCount} / ${SharedAccessConfig.maxAuthorizedAccounts}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                IconButton(
                  onPressed: loading ? null : onReload,
                  icon: const Icon(Icons.refresh, size: 18),
                  tooltip: 'Refrescar',
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isOwner
                  ? 'Como propietario, puedes agregar o quitar correos autorizados para acceder a la app.'
                  : 'Solo el propietario puede modificar esta lista.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              Text(
                'Error: $error',
                style: const TextStyle(color: Colors.red, fontSize: 12),
              )
            else if (config == null)
              Text(
                'No se pudo cargar la configuración de acceso.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              )
            else ...[
              ...config!.authorizedEmails.map(
                (email) {
                  final isOwnerEmail = email == config!.ownerEmail;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          isOwnerEmail
                              ? Icons.star_rounded
                              : Icons.person_outline_rounded,
                          size: 18,
                          color: isOwnerEmail
                              ? Colors.amber.shade700
                              : AppTheme.primaryBlue,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            email,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isOwnerEmail
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (isOwnerEmail)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'OWNER',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.amber.shade800,
                              ),
                            ),
                          )
                        else if (isOwner)
                          IconButton(
                            onPressed: () => _confirmRemove(context, email),
                            icon: Icon(
                              Icons.remove_circle_outline,
                              color: Colors.red.shade400,
                              size: 20,
                            ),
                            tooltip: 'Quitar acceso',
                          ),
                      ],
                    ),
                  );
                },
              ),
              if (isOwner) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: config!.availableSlots > 0
                        ? () => _showAddDialog(context)
                        : null,
                    icon: const Icon(Icons.person_add_alt_1, size: 18),
                    label: Text(
                      config!.availableSlots > 0
                          ? 'Agregar correo autorizado'
                          : 'Límite alcanzado',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryBlue,
                      side: const BorderSide(color: AppTheme.primaryBlue),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  void _showAddDialog(BuildContext context) {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var saving = false;
    String? dialogError;
    String? successMessage;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            successMessage != null
                ? '✓ Correo agregado'
                : 'Agregar cuenta autorizada',
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  successMessage ??
                      'Ingresa el correo electrónico de la persona que tendrá acceso a la app.',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 14),
                if (successMessage == null)
                  TextFormField(
                    controller: controller,
                    enabled: !saving,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isEmpty) return 'Ingresa un correo';
                      if (!email.contains('@')) return 'Correo inválido';
                      return null;
                    },
                  ),
                if (dialogError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_outline,
                            color: Colors.red.shade700, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            dialogError!,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (successMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check_circle_outline,
                            color: Colors.green.shade700, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'La cuenta ya está autorizada para ingresar a la app. '
                            'Cierra sesión y entra con ese correo para verificar.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.green.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (successMessage == null)
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
            if (successMessage != null)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cerrar'),
              )
            else
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: saving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() {
                          saving = true;
                          dialogError = null;
                        });
                        try {
                          await onAdd(controller.text.trim());
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            saving = false;
                            successMessage =
                                'Se autorizó ${controller.text.trim()}';
                          });
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            saving = false;
                            dialogError = e.toString();
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Agregar'),
              ),
          ],
        ),
      ),
    );
  }

  void _confirmRemove(BuildContext context, String email) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Quitar acceso'),
        content: Text(
          '¿Seguro que deseas quitar el acceso de $email a la aplicación?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await onRemove(email);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('$email ya no tiene acceso a la app'),
                    backgroundColor: Colors.green,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(e.toString()),
                    backgroundColor: Colors.red,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
  }
}

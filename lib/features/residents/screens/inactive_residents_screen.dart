import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../models/resident_model.dart';
import '../../units/providers/units_provider.dart';
import '../providers/residents_provider.dart';
import 'resident_detail_screen.dart';

/// Screen that lists all inactive (deactivated) residents.
/// Accessible from the main [ResidentsView] via the AppBar icon button.
class InactiveResidentsScreen extends StatefulWidget {
  const InactiveResidentsScreen({super.key});

  @override
  State<InactiveResidentsScreen> createState() =>
      _InactiveResidentsScreenState();
}

class _InactiveResidentsScreenState extends State<InactiveResidentsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Consumer<ResidentsProvider>(
          builder: (_, provider, __) {
            final count = provider.inactiveResidents.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Residentes inactivos'),
                if (count > 0)
                  Text(
                    '$count registro${count == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: Colors.grey.shade400,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      body: Column(
        children: [
          // Info banner
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 15, color: Colors.grey.shade500),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Residentes que han finalizado su estadía. '
                    'Puedes reactivarlos en cualquier momento.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                ),
              ],
            ),
          ),
          // Search bar
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (q) => setState(() => _searchQuery = q),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, teléfono o cédula…',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFF5F6F8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                isDense: true,
              ),
            ),
          ),
          // List
          Expanded(
            child: Consumer<ResidentsProvider>(
              builder: (context, provider, _) {
                if (provider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }

                final all = provider.inactiveResidents;
                final filtered = _filter(all, _searchQuery);

                if (all.isEmpty) {
                  return _EmptyInactive(hasResidents: false);
                }

                if (filtered.isEmpty) {
                  return _EmptyInactive(hasResidents: true);
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) => _InactiveResidentCard(
                    resident: filtered[index],
                    onTap: () => _openDetail(context, filtered[index]),
                    onReactivate: () =>
                        _confirmReactivate(context, filtered[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<ResidentModel> _filter(List<ResidentModel> list, String query) {
    if (query.trim().isEmpty) return list;
    final q = query.trim().toLowerCase();
    return list.where((r) {
      return r.name.toLowerCase().contains(q) ||
          r.phone.contains(q) ||
          r.idNumber.toLowerCase().contains(q);
    }).toList();
  }

  void _openDetail(BuildContext context, ResidentModel resident) {
    // Reexpone también UnitsProvider para que el detalle pueda asignar unidad.
    UnitsProvider? unitsProvider;
    try {
      unitsProvider = context.read<UnitsProvider>();
    } catch (_) {}

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiProvider(
          providers: [
            ChangeNotifierProvider.value(
              value: context.read<ResidentsProvider>(),
            ),
            if (unitsProvider != null)
              ChangeNotifierProvider.value(value: unitsProvider),
          ],
          child: ResidentDetailScreen(residentId: resident.id),
        ),
      ),
    );
  }

  void _confirmReactivate(BuildContext context, ResidentModel resident) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Reactivar residente'),
        content: Text(
          '¿Reactivar a ${resident.name}?\n\n'
          'Volverá a aparecer en la lista de residentes activos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.person_add_outlined, size: 16),
            label: const Text('Reactivar'),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                await context.read<ResidentsProvider>().reactivateResident(
                  resident,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${resident.name} fue reactivado correctamente.',
                      ),
                      backgroundColor: Colors.green.shade600,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.toString()),
                      backgroundColor: Colors.red,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Inactive resident card
// ────────────────────────────────────────────────────────────────────────────

class _InactiveResidentCard extends StatelessWidget {
  final ResidentModel resident;
  final VoidCallback onTap;
  final VoidCallback onReactivate;

  const _InactiveResidentCard({
    required this.resident,
    required this.onTap,
    required this.onReactivate,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final lastDate = resident.updatedAt ?? resident.createdAt;
    final hadUnit = resident.currentPropertyName?.isNotEmpty == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.grey.shade50,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    resident.name.trim().isNotEmpty
                        ? resident.name
                              .trim()
                              .split(' ')
                              .take(2)
                              .map((w) => w[0].toUpperCase())
                              .join()
                        : '?',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            resident.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: Colors.grey.shade600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Inactivo',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Phone
                    Row(
                      children: [
                        Icon(
                          Icons.phone_outlined,
                          size: 13,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          resident.phone,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.badge_outlined,
                          size: 13,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          resident.idNumber,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Last unit & date
                    Row(
                      children: [
                        if (hadUnit) ...[
                          Icon(
                            Icons.apartment_outlined,
                            size: 13,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Última unidad: ${resident.currentPropertyName}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ] else ...[
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 12,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Baja: ${fmt.format(lastDate)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Reactivate button
                    SizedBox(
                      height: 32,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.green.shade700,
                          side: BorderSide(color: Colors.green.shade300),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: const Icon(Icons.person_add_outlined, size: 14),
                        label: const Text('Reactivar'),
                        onPressed: onReactivate,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Empty state
// ────────────────────────────────────────────────────────────────────────────

class _EmptyInactive extends StatelessWidget {
  final bool hasResidents;

  const _EmptyInactive({required this.hasResidents});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasResidents ? Icons.search_off : Icons.check_circle_outline,
              size: 72,
              color: hasResidents
                  ? Colors.grey.shade300
                  : Colors.green.shade200,
            ),
            const SizedBox(height: 16),
            Text(
              hasResidents ? 'Sin resultados' : '¡Sin bajas registradas!',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasResidents
                  ? 'No hay inactivos que coincidan con la búsqueda.'
                  : 'Todos los residentes registrados están activos.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
            ),
          ],
        ),
      ),
    );
  }
}

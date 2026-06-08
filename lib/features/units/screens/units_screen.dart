import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/widgets/sync_icon_button.dart';
import '../../../models/unit_model.dart';
import '../providers/units_provider.dart';

class UnitsScreen extends StatelessWidget {
  const UnitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => UnitsProvider(),
      child: const UnitsView(),
    );
  }
}

/// Public view — puede embeberse en un árbol que ya provee [UnitsProvider].
class UnitsView extends StatelessWidget {
  const UnitsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Ubicaciones'),
        actions: const [SyncIconButton()],
      ),
      body: Consumer<UnitsProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Colors.red),
                    const SizedBox(height: 12),
                    Text(provider.error!, textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          }

          if (provider.units.isEmpty) {
            return _EmptyUnits(
              onAddUnit: () => _showUnitDialog(context, provider, null, null),
            );
          }

          final grouped = _groupByLocation(provider.units);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: grouped.entries.map((entry) {
              return _LocationSection(
                locationName: entry.key,
                units: entry.value,
                isBaseAppUnit: provider.isBaseAppUnit,
                onAddUnit: () => _showUnitDialog(
                  context,
                  provider,
                  entry.key == 'Sin Ubicación' ? null : entry.key,
                  null,
                ),
                onEditUnit: (u) {
                  if (provider.isBaseAppUnit(u.id)) return;
                  _showUnitDialog(context, provider, u.locationName, u);
                },
                onDeleteUnit: (u) {
                  if (provider.isBaseAppUnit(u.id)) return;
                  _confirmDelete(context, provider, u);
                },
              );
            }).toList(),
          );
        },
      ),
      floatingActionButton: Consumer<UnitsProvider>(
        builder: (context, provider, _) => FloatingActionButton.extended(
          heroTag: null,
          onPressed: () => _showUnitDialog(context, provider, null, null),
          icon: const Icon(Icons.add),
          label: const Text('Nueva Ubicación'),
          backgroundColor: AppTheme.primaryBlue,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  // ─── Grouping ─────────────────────────────────────────────────────────────

  Map<String, List<UnitModel>> _groupByLocation(List<UnitModel> units) {
    final map = <String, List<UnitModel>>{};
    for (final unit in units) {
      final loc = unit.locationName.trim().isNotEmpty
          ? unit.locationName.trim()
          : 'Sin Ubicación';
      map.putIfAbsent(loc, () => []).add(unit);
    }
    // Sort each group by orderIndex then name
    for (final key in map.keys) {
      map[key]!.sort((a, b) {
        final cmp = a.orderIndex.compareTo(b.orderIndex);
        return cmp != 0 ? cmp : a.name.compareTo(b.name);
      });
    }
    // Sort groups: alphabetical, "Sin Locación" last
    final keys = map.keys.toList()
      ..sort((a, b) {
        if (a == 'Sin Ubicación') return 1;
        if (b == 'Sin Ubicación') return -1;
        return a.compareTo(b);
      });
    return {for (final k in keys) k: map[k]!};
  }

  // ─── Dialogs ──────────────────────────────────────────────────────────────

  void _showUnitDialog(
    BuildContext context,
    UnitsProvider provider,
    String? prefilledLocation,
    UnitModel? unit,
  ) {
    final existingLocations = provider.units
        .map((u) => u.locationName.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    showDialog<void>(
      context: context,
      builder: (_) => _UnitFormDialog(
        unit: unit,
        prefilledLocation: prefilledLocation,
        existingLocations: existingLocations,
        onSave: (locationName, name, description, price, paymentDueDay) async {
          final locId =
              locationName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
          try {
            if (unit == null) {
              await provider.createUnit(
                locationId: locId,
                locationName: locationName,
                name: name,
                description: description,
                price: price,
                paymentDueDay: paymentDueDay,
              );
            } else {
              await provider.updateUnit(
                unit.copyWith(
                  locationId: locId,
                  locationName: locationName,
                  name: name,
                  description: description,
                  price: price,
                  paymentDueDay: paymentDueDay,
                ),
              );
            }
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(unit == null ? 'Unidad agregada' : 'Unidad actualizada'),
                  backgroundColor: Colors.green,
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
    );
  }

  void _confirmDelete(
    BuildContext context,
    UnitsProvider provider,
    UnitModel unit,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Eliminar unidad'),
        content: Text('¿Eliminar "${unit.name}"? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await provider.deleteUnit(unit);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Unidad eliminada'),
                      backgroundColor: Colors.green,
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
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Location Section  (header con gradiente oscuro, cuerpo blanco)
// ─────────────────────────────────────────────────────────────────────────────

class _LocationSection extends StatefulWidget {
  final String locationName;
  final List<UnitModel> units;
  final bool Function(String unitId) isBaseAppUnit;
  final VoidCallback onAddUnit;
  final ValueChanged<UnitModel> onEditUnit;
  final ValueChanged<UnitModel> onDeleteUnit;

  const _LocationSection({
    required this.locationName,
    required this.units,
    required this.isBaseAppUnit,
    required this.onAddUnit,
    required this.onEditUnit,
    required this.onDeleteUnit,
  });

  @override
  State<_LocationSection> createState() => _LocationSectionState();
}

class _LocationSectionState extends State<_LocationSection>
    with SingleTickerProviderStateMixin {
  bool _expanded = true;
  late final AnimationController _ctrl;
  late final Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    );
    _expandAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      _expanded ? _ctrl.forward() : _ctrl.reverse();
    });
  }

  @override
  Widget build(BuildContext context) {
    final occupied = widget.units.where((u) => u.isOccupied).length;
    final total = widget.units.length;
    final isSinUbicacion = widget.locationName == 'Sin Ubicación';

    // Gradiente del header según locación
    final gradient = isSinUbicacion
        ? LinearGradient(
            colors: [Colors.blueGrey.shade700, Colors.blueGrey.shade900],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : const LinearGradient(
            colors: [Color(0xFF1A3A6C), Color(0xFF2D5BA8)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );

    final shadowColor = isSinUbicacion
        ? Colors.blueGrey.withValues(alpha: 0.3)
        : const Color(0xFF1A3A6C).withValues(alpha: 0.28);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header con gradiente ──────────────────────────────────────
            GestureDetector(
              onTap: _toggle,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                decoration: BoxDecoration(gradient: gradient),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        isSinUbicacion
                            ? Icons.help_outline_rounded
                            : Icons.location_city_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.locationName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              color: Colors.white,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              _HeaderChip(
                                label:
                                    '$total unidad${total == 1 ? '' : 'es'}',
                              ),
                              const SizedBox(width: 6),
                              _HeaderChip(
                                label:
                                    '$occupied ocupada${occupied == 1 ? '' : 's'}',
                                highlight: occupied > 0,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 240),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white.withValues(alpha: 0.85),
                        size: 26,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Cuerpo blanco (unidades + botón agregar) ──────────────────
            SizeTransition(
              sizeFactor: _expandAnim,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  children: [
                    ...widget.units.map(
                      (unit) => _UnitCard(
                        unit: unit,
                        isReadOnly: widget.isBaseAppUnit(unit.id),
                        onEdit: () => widget.onEditUnit(unit),
                        onDelete: () => widget.onDeleteUnit(unit),
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Botón agregar unidad en esta locación
                    InkWell(
                      onTap: widget.onAddUnit,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: AppTheme.primaryBlue.withValues(alpha: 0.28),
                          ),
                          borderRadius: BorderRadius.circular(10),
                          color: AppTheme.primaryBlue.withValues(alpha: 0.04),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_circle_outline,
                              size: 16,
                              color: AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isSinUbicacion
                                  ? 'Agregar unidad'
                                  : 'Agregar unidad en ${widget.locationName}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chip blanco semitransparente sobre fondo oscuro del header.
class _HeaderChip extends StatelessWidget {
  final String label;
  final bool highlight;

  const _HeaderChip({required this.label, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: highlight
            ? Colors.orange.withValues(alpha: 0.32)
            : Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Unit Card
// ─────────────────────────────────────────────────────────────────────────────

class _UnitCard extends StatelessWidget {
  final UnitModel unit;
  final bool isReadOnly;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _UnitCard({
    required this.unit,
    required this.isReadOnly,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isOccupied = unit.isOccupied;
    final statusColor = isOccupied ? Colors.indigo : Colors.green;
    final statusLabel = isOccupied ? 'Ocupada' : 'Libre';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade100),
      ),
      color: const Color(0xFFF8F9FA),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.primaryBlue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.door_front_door_outlined,
                color: AppTheme.primaryBlue,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          unit.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppTheme.appBarTitleColor,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (unit.description?.isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    Text(
                      unit.description!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      _UnitBadge(
                        icon: Icons.attach_money_rounded,
                        label: unit.price > 0
                            ? '\$${unit.price.toStringAsFixed(2)}'
                            : 'Sin canon',
                        color: Colors.green.shade700,
                      ),
                      _UnitBadge(
                        icon: Icons.event_available_outlined,
                        label: 'Día ${unit.paymentDueDay}',
                        color: Colors.orange.shade700,
                      ),
                      if (unit.currentResidentName?.isNotEmpty == true)
                        _UnitBadge(
                          icon: Icons.person_rounded,
                          label: unit.currentResidentName!,
                          color: Colors.indigo,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (isReadOnly)
              Padding(
                padding: const EdgeInsets.only(left: 6, right: 4),
                child: Tooltip(
                  message: 'Gestionada desde la app base',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blueGrey.shade100),
                    ),
                    child: Icon(
                      Icons.cloud_done_outlined,
                      size: 15,
                      color: Colors.blueGrey.shade400,
                    ),
                  ),
                ),
              )
            else
              PopupMenuButton<String>(
                onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                icon: Icon(
                  Icons.more_vert,
                  color: Colors.grey.shade400,
                  size: 20,
                ),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Editar'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Colors.red,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Eliminar',
                          style: TextStyle(color: Colors.red),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _UnitBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _UnitBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyUnits extends StatelessWidget {
  final VoidCallback onAddUnit;

  const _EmptyUnits({required this.onAddUnit});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.apartment_outlined,
              size: 72,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 16),
            Text(
              'Sin ubicaciones ni unidades',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Registra tu primera ubicación con sus\nunidades habitacionales.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onAddUnit,
              icon: const Icon(Icons.add),
              label: const Text('Nueva Ubicación'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Unit Form Dialog  (con selector de locación)
// ─────────────────────────────────────────────────────────────────────────────

class _UnitFormDialog extends StatefulWidget {
  final UnitModel? unit;
  final String? prefilledLocation;
  final List<String> existingLocations;
  final Future<void> Function(
    String locationName,
    String name,
    String? description,
    double price,
    int paymentDueDay,
  ) onSave;

  const _UnitFormDialog({
    this.unit,
    this.prefilledLocation,
    required this.existingLocations,
    required this.onSave,
  });

  @override
  State<_UnitFormDialog> createState() => _UnitFormDialogState();
}

class _UnitFormDialogState extends State<_UnitFormDialog> {
  static const String _kNew = '__NUEVA__';

  final _formKey = GlobalKey<FormState>();
  String? _selectedLocation;
  final _newLocationController = TextEditingController();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _priceController;
  late final TextEditingController _dueDayController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final prefilled =
        (widget.prefilledLocation ?? widget.unit?.locationName ?? '').trim();

    if (widget.existingLocations.isEmpty) {
      // No hay locaciones → siempre muestra campo de texto
      _selectedLocation = _kNew;
      _newLocationController.text = prefilled;
    } else if (prefilled.isNotEmpty &&
        widget.existingLocations.contains(prefilled)) {
      _selectedLocation = prefilled;
    } else if (prefilled.isNotEmpty) {
      // Tiene valor pero no está en la lista → nueva locación
      _selectedLocation = _kNew;
      _newLocationController.text = prefilled;
    } else {
      _selectedLocation = null; // usuario debe elegir
    }

    _nameController =
        TextEditingController(text: widget.unit?.name ?? '');
    _descController =
        TextEditingController(text: widget.unit?.description ?? '');
    _priceController = TextEditingController(
      text: widget.unit != null && widget.unit!.price > 0
          ? widget.unit!.price.toStringAsFixed(2)
          : '',
    );
    _dueDayController = TextEditingController(
      text: (widget.unit?.paymentDueDay ?? 1).toString(),
    );
  }

  @override
  void dispose() {
    _newLocationController.dispose();
    _nameController.dispose();
    _descController.dispose();
    _priceController.dispose();
    _dueDayController.dispose();
    super.dispose();
  }

  bool get _showNewLocationField =>
      widget.existingLocations.isEmpty || _selectedLocation == _kNew;

  String get _effectiveLocationName {
    if (_showNewLocationField) return _newLocationController.text.trim();
    return _selectedLocation?.trim() ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.unit == null ? 'Nueva Ubicación / Unidad' : 'Editar Unidad'),
      scrollable: true,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Location selector ──
            if (widget.existingLocations.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: _selectedLocation,
                decoration: const InputDecoration(
                  labelText: 'Ubicación *',
                  prefixIcon: Icon(Icons.location_city_outlined, size: 20),
                  border: OutlineInputBorder(),
                ),
                hint: const Text('Seleccionar ubicación'),
                items: [
                  ...widget.existingLocations.map(
                    (loc) => DropdownMenuItem(value: loc, child: Text(loc)),
                  ),
                  DropdownMenuItem(
                    value: _kNew,
                    child: Row(
                      children: [
                        Icon(Icons.add, size: 16, color: AppTheme.primaryBlue),
                        const SizedBox(width: 4),
                        Text(
                          'Nueva ubicación...',
                          style: TextStyle(color: AppTheme.primaryBlue),
                        ),
                      ],
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedLocation = v),
                validator: (_) => _effectiveLocationName.isEmpty
                    ? 'Selecciona o escribe una ubicación'
                    : null,
              ),
              if (_showNewLocationField) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _newLocationController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la nueva ubicación *',
                    hintText: 'Ej: Edificio Los Pinos',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => _showNewLocationField &&
                          (v?.trim().isEmpty ?? true)
                      ? 'Escribe el nombre de la ubicación'
                      : null,
                ),
              ],
            ] else ...[
              // No hay ubicaciones aún → campo directo
              TextFormField(
                controller: _newLocationController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Ubicación / Edificio *',
                  hintText: 'Ej: Edificio Los Pinos',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.location_city_outlined, size: 20),
                ),
                validator: (v) => v?.trim().isEmpty == true
                    ? 'La ubicación es obligatoria'
                    : null,
              ),
            ],
            const SizedBox(height: 12),
            // ── Unit name ──
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre de la unidad *',
                hintText: 'Ej: Departamento 101',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  v?.trim().isEmpty == true ? 'El nombre es requerido' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descController,
              decoration: const InputDecoration(
                labelText: 'Descripción (opcional)',
                hintText: 'Ej: Piso 1, 2 habitaciones',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _priceController,
                    decoration: const InputDecoration(
                      labelText: 'Canon mensual',
                      hintText: '250.00',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      final raw = v?.trim() ?? '';
                      if (raw.isEmpty) return null;
                      if (double.tryParse(raw.replaceAll(',', '.')) == null) {
                        return 'Inválido';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _dueDayController,
                    decoration: const InputDecoration(
                      labelText: 'Día de cobro',
                      hintText: '1',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final value = int.tryParse(v?.trim() ?? '');
                      if (value == null || value < 1 || value > 31) {
                        return 'Día 1-31';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryBlue,
            foregroundColor: Colors.white,
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Guardar'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final locName = _effectiveLocationName;
    if (locName.isEmpty) return;

    setState(() => _isSaving = true);
    try {
      await widget.onSave(
        locName,
        _nameController.text.trim(),
        _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
        double.tryParse(
              _priceController.text.trim().replaceAll(',', '.'),
            ) ??
            0.0,
        int.tryParse(_dueDayController.text.trim()) ?? 1,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

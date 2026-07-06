import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/widgets/sync_icon_button.dart';
import '../../../models/resident_model.dart';
import '../../../models/unit_model.dart';
import '../../units/providers/units_provider.dart';
import '../providers/properties_location_provider.dart';
import '../providers/residents_provider.dart';
import 'add_edit_resident_screen.dart';
import 'inactive_residents_screen.dart';
import 'resident_detail_screen.dart';

class ResidentsScreen extends StatelessWidget {
  const ResidentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ResidentsProvider(),
      child: const ResidentsView(),
    );
  }
}

/// Vista pública — embebible en un árbol que ya provee [ResidentsProvider].
class ResidentsView extends StatefulWidget {
  const ResidentsView({super.key});

  @override
  State<ResidentsView> createState() => _ResidentsViewState();
}

class _ResidentsViewState extends State<ResidentsView> {
  bool _isSearching = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _startSearch() => setState(() => _isSearching = true);

  void _stopSearch() {
    setState(() {
      _isSearching = false;
      _searchQuery = '';
      _searchCtrl.clear();
    });
  }

  /// Reexpone los providers del árbol principal en la ruta empujada.
  /// Sin esto, las pantallas hijas no ven [UnitsProvider] (catálogo de
  /// unidades) y no pueden asignar vivienda.
  Widget _withProviders(BuildContext context, Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: context.read<ResidentsProvider>()),
        ChangeNotifierProvider.value(value: context.read<UnitsProvider>()),
      ],
      child: child,
    );
  }

  void _openDetail(BuildContext context, ResidentModel resident) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _withProviders(
          context,
          ResidentDetailScreen(residentId: resident.id),
        ),
      ),
    );
  }

  void _openInactiveScreen(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _withProviders(context, const InactiveResidentsScreen()),
      ),
    );
  }

  void _addResident(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _withProviders(context, const AddEditResidentScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: _isSearching
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _stopSearch,
              )
            : null,
        title: _isSearching
            ? _InlineSearchField(
                controller: _searchCtrl,
                onChanged: (q) => setState(() => _searchQuery = q),
              )
            : Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          AppTheme.primaryBlue,
                          AppTheme.secondaryViolet,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.groups_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Residentes',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
        actions: _isSearching
            ? const []
            : [
                // Botón residentes inactivos con badge de conteo
                Consumer<ResidentsProvider>(
                  builder: (_, provider, __) {
                    final count = provider.inactiveResidents.length;
                    return _ActionButton(
                      icon: Icons.history_rounded,
                      color: AppTheme.secondaryViolet,
                      badge: count > 0 ? count : null,
                      tooltip: 'Historial de residentes',
                      onTap: () => _openInactiveScreen(context),
                    );
                  },
                ),
                const SizedBox(width: 4),
                // Botón de búsqueda
                _ActionButton(
                  icon: Icons.search_rounded,
                  color: AppTheme.primaryBlue,
                  tooltip: 'Buscar residente',
                  onTap: _startSearch,
                ),
                const SizedBox(width: 4),
                const SyncIconButton(),
                const SizedBox(width: 8),
              ],
      ),
      body: Consumer<ResidentsProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.error != null) {
            return _ErrorState(message: provider.error!);
          }

          final hasSearch = _searchQuery.trim().isNotEmpty;

          if (hasSearch) {
            final results = _filterResidents(
              provider.activeResidents,
              _searchQuery,
            );
            if (results.isEmpty) {
              return const _EmptyState(mode: _EmptyMode.search);
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
              itemCount: results.length,
              itemBuilder: (ctx, i) => _ResidentCard(
                resident: results[i],
                onTap: () => _openDetail(context, results[i]),
              ),
            );
          }

          if (provider.activeResidents.isEmpty) {
            return const _EmptyState(mode: _EmptyMode.noResidents);
          }

          return _GroupedResidentsList(
            provider: provider,
            onTap: (r) => _openDetail(context, r),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _addResident(context),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Nuevo residente'),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
      ),
    );
  }

  List<ResidentModel> _filterResidents(
    List<ResidentModel> residents,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    return residents.where((r) {
      return r.name.toLowerCase().contains(q) ||
          r.phone.contains(q) ||
          r.idNumber.toLowerCase().contains(q) ||
          (r.currentPropertyName?.toLowerCase().contains(q) ?? false) ||
          (r.currentLocationName?.toLowerCase().contains(q) ?? false);
    }).toList();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Grouped list
// ─────────────────────────────────────────────────────────────────────────────

class _GroupedResidentsList extends StatelessWidget {
  final ResidentsProvider provider;
  final void Function(ResidentModel) onTap;

  const _GroupedResidentsList({required this.provider, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Estrategia 1–3: cross-reference con UnitsProvider (colección thesis-app)
    List<UnitModel> units = [];
    try {
      units = context.watch<UnitsProvider>().units;
    } catch (_) {}

    final unitByResidentId = <String, UnitModel>{};
    final unitById = <String, UnitModel>{};
    for (final unit in units) {
      unitById[unit.id] = unit;
      final rid = (unit.currentResidentId ?? '').trim();
      if (rid.isNotEmpty) unitByResidentId[rid] = unit;
    }

    // Estrategia 4: mapa propertyId → locationName desde la colección
    // [properties] de la app base (residentes importados)
    PropertiesLocationProvider? propsProvider;
    try {
      propsProvider = context.watch<PropertiesLocationProvider>();
    } catch (_) {}

    String? locationOf(ResidentModel r) {
      // 1. Campo directo en el documento del residente (asignado por tesis-app)
      if (r.currentLocationName?.isNotEmpty == true) {
        return r.currentLocationName;
      }

      // 2. Unidad de la tesis que tiene currentResidentId == r.id
      final byResId = unitByResidentId[r.id];
      if (byResId != null && byResId.locationName.isNotEmpty) {
        return byResId.locationName;
      }

      // 3. Unidad cuyo id coincide con currentPropertyId (asignación previa de tesis)
      final propId = (r.currentPropertyId ?? '').trim();
      if (propId.isNotEmpty) {
        final byProp = unitById[propId];
        if (byProp != null && byProp.locationName.isNotEmpty) {
          return byProp.locationName;
        }
      }

      // 4. Colección [properties] de la app base: propertyId → location
      if (propId.isNotEmpty && propsProvider != null) {
        final baseLoc = propsProvider.locationForProperty(propId);
        if (baseLoc != null && baseLoc.isNotEmpty) return baseLoc;
      }

      return null;
    }

    String unitNameOf(ResidentModel r) {
      if (r.currentPropertyName?.isNotEmpty == true) {
        return r.currentPropertyName!;
      }
      return unitByResidentId[r.id]?.name ??
          unitById[r.currentPropertyId ?? '']?.name ??
          '';
    }

    int cmp(ResidentModel a, ResidentModel b) {
      final u = unitNameOf(
        a,
      ).toLowerCase().compareTo(unitNameOf(b).toLowerCase());
      if (u != 0) return u;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    }

    // ── Filtro anti-fantasmas de la app base ──────────────────────────────
    // La app base crea un nuevo documento en [residents] por cada asignación
    // sin desactivar el anterior.  Para saber quién vive HOY en un
    // departamento, la fuente de verdad es [properties/{id}.residentId].
    //
    // Regla:
    //  • Si currentPropertyId existe en [properties] (app base) →
    //    mostrar SOLO si resident.id == properties[propId].residentId.
    //  • Si currentPropertyId apunta a [units] (tesis) o está vacío →
    //    mostrar sin restricción extra.
    bool isCurrentTenant(ResidentModel r) {
      if (propsProvider == null) return true;
      final propId = (r.currentPropertyId ?? '').trim();
      if (propId.isEmpty) return true;
      if (!propsProvider.isBaseAppProperty(propId)) return true;
      final currentId = propsProvider.activeResidentIdForProperty(propId);
      if (currentId == null || currentId.isEmpty) return true;
      return r.id == currentId;
    }

    final visibleResidents = provider.activeResidents
        .where(isCurrentTenant)
        .toList();

    // ── Agrupación por ubicación ──────────────────────────────────────────
    final locationGroups = <String, List<ResidentModel>>{};
    final withoutLocation = <ResidentModel>[];

    for (final r in visibleResidents) {
      final loc = locationOf(r);
      if (loc != null && loc.isNotEmpty) {
        locationGroups.putIfAbsent(loc, () => []).add(r);
      } else {
        withoutLocation.add(r);
      }
    }

    for (final list in locationGroups.values) {
      list.sort(cmp);
    }
    withoutLocation.sort(cmp);

    final sortedLocations = locationGroups.keys.toList()..sort();

    // Si sólo hay una sección con ubicación y ninguno sin ubicación,
    // evitamos mostrar la sección "Sin ubicación" si está vacía.
    final sections = <_SectionGroup>[];
    for (final loc in sortedLocations) {
      sections.add(
        _SectionGroup(
          title: loc,
          icon: Icons.location_on_rounded,
          color: AppTheme.secondaryViolet,
          residents: locationGroups[loc]!,
        ),
      );
    }
    if (withoutLocation.isNotEmpty) {
      sections.add(
        _SectionGroup(
          title: 'Sin ubicación asignada',
          icon: Icons.person_search_outlined,
          color: Colors.orange.shade600,
          residents: withoutLocation,
        ),
      );
    }

    if (sections.isEmpty) {
      return const _EmptyState(mode: _EmptyMode.noResidents);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 80),
      itemCount: sections.length,
      itemBuilder: (ctx, i) =>
          _LocationSection(section: sections[i], onTap: onTap),
    );
  }
}

class _SectionGroup {
  final String title;
  final IconData icon;
  final Color color;
  final List<ResidentModel> residents;

  const _SectionGroup({
    required this.title,
    required this.icon,
    required this.color,
    required this.residents,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Location section (expansible)
// ─────────────────────────────────────────────────────────────────────────────

class _LocationSection extends StatelessWidget {
  final _SectionGroup section;
  final void Function(ResidentModel) onTap;

  const _LocationSection({required this.section, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey('loc_${section.title}'),
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          childrenPadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: section.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(section.icon, size: 14, color: section.color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  section.title.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: section.color,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: section.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${section.residents.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: section.color,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
          children: section.residents
              .map((r) => _ResidentCard(resident: r, onTap: () => onTap(r)))
              .toList(),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Resident card
// ─────────────────────────────────────────────────────────────────────────────

class _ResidentCard extends StatelessWidget {
  final ResidentModel resident;
  final VoidCallback onTap;

  const _ResidentCard({required this.resident, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasUnit = resident.currentPropertyName?.isNotEmpty == true;
    final balance = resident.accountBalance;
    final hasDebt = balance < -0.1;
    final hasCredit = balance > 0.1;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasDebt
              ? Colors.red.shade100
              : Colors.grey.withValues(alpha: 0.15),
          width: hasDebt ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Avatar con iniciales y color dinámico
              _ResidentAvatar(name: resident.name),
              const SizedBox(width: 12),

              // Info central
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Nombre
                    Text(
                      resident.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: Color(0xFF101828),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),

                    // Teléfono
                    if (resident.phone.isNotEmpty)
                      _InfoRow(
                        icon: Icons.phone_outlined,
                        text: resident.phone,
                      ),

                    // Unidad asignada
                    if (hasUnit) ...[
                      const SizedBox(height: 2),
                      _InfoRow(
                        icon: Icons.home_work_rounded,
                        text: resident.currentPropertyName!,
                        color: AppTheme.primaryBlue,
                        bold: true,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Derecha: balance + chevron
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (hasDebt || hasCredit) ...[
                    _BalanceChip(balance: balance, isDebt: hasDebt),
                    const SizedBox(height: 4),
                  ],
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.grey.shade300,
                    size: 22,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets
// ─────────────────────────────────────────────────────────────────────────────

class _ResidentAvatar extends StatelessWidget {
  final String name;

  const _ResidentAvatar({required this.name});

  // Paleta de colores para el avatar según inicial
  static const _palette = [
    Color(0xFF3F51B5), // blue
    Color(0xFF7E57C2), // violet
    Color(0xFF0288D1), // light blue
    Color(0xFF00897B), // teal
    Color(0xFF43A047), // green
    Color(0xFFF4511E), // deep orange
    Color(0xFF8E24AA), // purple
    Color(0xFF00ACC1), // cyan
  ];

  Color get _color {
    if (name.isEmpty) return _palette[0];
    return _palette[name.codeUnitAt(0) % _palette.length];
  }

  String get _initials {
    final parts = name.trim().split(' ').where((w) => w.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: Text(
          _initials,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: _color,
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  final bool bold;

  const _InfoRow({
    required this.icon,
    required this.text,
    this.color,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = color ?? Colors.grey.shade600;
    return Row(
      children: [
        Icon(icon, size: 13, color: textColor),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: textColor,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _BalanceChip extends StatelessWidget {
  final double balance;
  final bool isDebt;

  const _BalanceChip({required this.balance, required this.isDebt});

  @override
  Widget build(BuildContext context) {
    final color = isDebt ? Colors.red.shade600 : Colors.green.shade700;
    final bgColor = isDebt ? Colors.red.shade50 : Colors.green.shade50;
    final icon = isDebt ? Icons.trending_down_rounded : Icons.savings_outlined;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            '\$${balance.abs().toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AppBar action button circular
// ─────────────────────────────────────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String? tooltip;
  final int? badge;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.tooltip,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            if (badge != null && badge! > 0)
              Positioned(
                top: 2,
                right: 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  constraints: const BoxConstraints(minWidth: 16),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge! > 99 ? '99+' : '$badge',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    textAlign: TextAlign.center,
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
// Inline search field
// ─────────────────────────────────────────────────────────────────────────────

class _InlineSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _InlineSearchField({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: controller,
        autofocus: true,
        style: const TextStyle(fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Buscar por nombre, cédula, unidad…',
          hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade400),
          border: InputBorder.none,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 18,
            color: Colors.grey.shade400,
          ),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.clear_rounded,
                    size: 16,
                    color: Colors.grey.shade400,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          isDense: true,
        ),
        onChanged: onChanged,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty / Error states
// ─────────────────────────────────────────────────────────────────────────────

enum _EmptyMode { noResidents, search }

class _EmptyState extends StatelessWidget {
  final _EmptyMode mode;

  const _EmptyState({required this.mode});

  @override
  Widget build(BuildContext context) {
    final isSearch = mode == _EmptyMode.search;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                isSearch
                    ? Icons.search_off_rounded
                    : Icons.people_outline_rounded,
                size: 40,
                color: Colors.grey.shade300,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isSearch ? 'Sin resultados' : 'No hay residentes activos',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              isSearch
                  ? 'Intenta con otro nombre, cédula o teléfono'
                  : 'Agrega el primer residente con el botón inferior',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade400),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;

  const _ErrorState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 32,
                color: Colors.red.shade400,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}

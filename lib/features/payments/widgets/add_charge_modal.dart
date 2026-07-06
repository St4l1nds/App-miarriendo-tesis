import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../models/resident_model.dart';
import '../../residents/providers/residents_provider.dart';
import '../providers/payments_provider.dart';

class AddChargeModal extends StatefulWidget {
  final ResidentModel? preselectedResident;

  const AddChargeModal({super.key, this.preselectedResident});

  static Future<void> show(BuildContext context, {ResidentModel? resident}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: context.read<PaymentsProvider>()),
          ChangeNotifierProvider.value(
            value: context.read<ResidentsProvider>(),
          ),
        ],
        child: AddChargeModal(preselectedResident: resident),
      ),
    );
  }

  @override
  State<AddChargeModal> createState() => _AddChargeModalState();
}

class _AddChargeModalState extends State<AddChargeModal> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descController = TextEditingController();

  ResidentModel? _selectedResident;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedResident = widget.preselectedResident;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final fmt = DateFormat('dd/MM/yyyy');

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.assignment_outlined,
                      color: Colors.orange.shade700,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Registrar cargo / deuda',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'El monto será debitado del saldo del residente.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
              const SizedBox(height: 16),
              _ResidentSelector(
                selected: _selectedResident,
                onSelected: (r) => setState(() => _selectedResident = r),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monto del cargo *',
                  prefixText: '\$ ',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Ingresa el monto';
                  final value = _parseMoney(v);
                  if (value == null) return 'Monto inválido';
                  if (value <= 0) return 'Debe ser mayor a 0';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: _pickDueDate,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Fecha vencimiento: ',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      Text(
                        fmt.format(_dueDate),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: Colors.grey.shade400,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descController,
                decoration: const InputDecoration(
                  labelText: 'Motivo / Descripción *',
                  hintText: 'Ej: Arriendo mes de enero, reparación...',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
                validator: (v) => v?.trim().isEmpty == true
                    ? 'Ingresa el motivo del cargo'
                    : null,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade700,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Registrar cargo',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedResident == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona un residente'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await context.read<PaymentsProvider>().registerCharge(
        resident: _selectedResident!,
        amount: _parseMoney(_amountController.text)!,
        dueDate: _dueDate,
        description: _descController.text.trim(),
      );

      if (mounted) {
        // Evita un pop doble si el usuario cerró el modal durante el guardado.
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          Navigator.pop(context);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cargo registrado exitosamente'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  double? _parseMoney(String? raw) {
    if (raw == null) return null;
    return double.tryParse(raw.trim().replaceAll(',', '.'));
  }
}

class _ResidentSelector extends StatelessWidget {
  final ResidentModel? selected;
  final ValueChanged<ResidentModel> onSelected;

  const _ResidentSelector({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Consumer<ResidentsProvider>(
      builder: (context, provider, _) {
        final residents = provider.activeResidents
            .where((r) => r.currentPropertyId?.isNotEmpty == true)
            .toList();

        if (residents.isEmpty) {
          return InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Residente *',
              prefixIcon: Icon(Icons.person_outline, size: 20),
              border: OutlineInputBorder(),
            ),
            child: Text(
              'No hay residentes activos con unidad asignada',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          );
        }

        return DropdownButtonFormField<String>(
          // ignore: deprecated_member_use
          value: residents.any((r) => r.id == selected?.id)
              ? selected?.id
              : null,
          decoration: const InputDecoration(
            labelText: 'Residente *',
            prefixIcon: Icon(Icons.person_outline, size: 20),
            border: OutlineInputBorder(),
          ),
          hint: const Text('Seleccionar residente'),
          items: residents
              .map(
                (r) => DropdownMenuItem(
                  value: r.id,
                  child: Text(
                    r.currentPropertyName?.isNotEmpty == true
                        ? '${r.name} — ${r.currentPropertyName}'
                        : r.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (id) {
            final r = residents.firstWhere((r) => r.id == id);
            onSelected(r);
          },
          validator: (v) =>
              v == null || v.isEmpty ? 'Selecciona un residente' : null,
        );
      },
    );
  }
}

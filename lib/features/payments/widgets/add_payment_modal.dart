import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../models/payment_model.dart';
import '../../../models/resident_model.dart';
import '../../residents/providers/residents_provider.dart';
import '../../units/providers/units_provider.dart';
import '../providers/payments_provider.dart';

class AddPaymentModal extends StatefulWidget {
  final ResidentModel? preselectedResident;
  final double? prefilledAmount;
  final DateTime? prefilledDueDate;
  /// Cuando no es null, el modal paga este cargo existente (no crea documento nuevo).
  final PaymentModel? chargeToClose;

  const AddPaymentModal({
    super.key,
    this.preselectedResident,
    this.prefilledAmount,
    this.prefilledDueDate,
    this.chargeToClose,
  });

  static Future<void> show(
    BuildContext context, {
    ResidentModel? resident,
    double? prefilledAmount,
    DateTime? prefilledDueDate,
    PaymentModel? chargeToClose,
  }) {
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
          ChangeNotifierProvider.value(value: context.read<UnitsProvider>()),
        ],
        child: AddPaymentModal(
          preselectedResident: resident,
          prefilledAmount:     prefilledAmount,
          prefilledDueDate:    prefilledDueDate,
          chargeToClose:       chargeToClose,
        ),
      ),
    );
  }

  @override
  State<AddPaymentModal> createState() => _AddPaymentModalState();
}

class _AddPaymentModalState extends State<AddPaymentModal> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _amountPaidController = TextEditingController();
  final _descController = TextEditingController();

  ResidentModel? _selectedResident;
  DateTime _dueDate = DateTime.now();
  DateTime _paidDate = DateTime.now();
  String _paymentType = 'FULL';
  String? _paymentMethod;
  bool _isSaving = false;

  static const _paymentMethods = [
    'Efectivo',
    'Transferencia',
    'Cheque',
    'Otro',
  ];

  @override
  void initState() {
    super.initState();
    _selectedResident = widget.preselectedResident;
    if (widget.prefilledAmount != null && widget.prefilledAmount! > 0) {
      _amountController.text = widget.prefilledAmount!.toStringAsFixed(2);
    }
    if (widget.prefilledDueDate != null) {
      _dueDate = widget.prefilledDueDate!;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _amountPaidController.dispose();
    _descController.dispose();
    super.dispose();
  }

  bool get _isClosingCharge => widget.chargeToClose != null;
  bool get _isPartial => _paymentType == 'PARTIAL';

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
                  Text(
                    _isClosingCharge ? 'Pagar cargo' : 'Registrar pago',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              if (_isClosingCharge) ...[
                const SizedBox(height: 4),
                Text(
                  'Cargo: \$${widget.chargeToClose!.amount.toStringAsFixed(2)}'
                  ' · ${widget.chargeToClose!.residentName}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ],
              const SizedBox(height: 16),
              // Residente — bloqueado si se paga un cargo existente
              if (_isClosingCharge)
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Residente',
                    prefixIcon: Icon(Icons.person_outline, size: 20),
                    border: OutlineInputBorder(),
                  ),
                  child: Text(
                    widget.chargeToClose!.residentName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                )
              else
                _ResidentSelector(
                  selected: _selectedResident,
                  onSelected: (r, suggestedAmount) {
                    setState(() => _selectedResident = r);
                    if (!_isClosingCharge &&
                        _amountController.text.isEmpty &&
                        suggestedAmount != null &&
                        suggestedAmount > 0) {
                      _amountController.text =
                          suggestedAmount.toStringAsFixed(2);
                    }
                  },
                ),
              const SizedBox(height: 14),
              _PaymentTypeSelector(
                selected: _paymentType,
                showAdvance: !_isClosingCharge,
                onSelected: (t) => setState(() => _paymentType = t),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: _paymentType == 'ADVANCE'
                      ? 'Monto del saldo a favor *'
                      : 'Monto del arriendo *',
                  prefixText: '\$ ',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Ingresa el monto';
                  final value = _parseMoney(v);
                  if (value == null) return 'Monto inválido';
                  if (value <= 0) return 'Debe ser mayor a 0';
                  return null;
                },
              ),
              if (_isPartial) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _amountPaidController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Monto recibido *',
                    prefixText: '\$ ',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if (!_isPartial) return null;
                    if (v == null || v.trim().isEmpty) {
                      return 'Ingresa el monto recibido';
                    }
                    final value = _parseMoney(v);
                    if (value == null) return 'Monto inválido';
                    if (value <= 0) return 'Debe ser mayor a 0';
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 14),
              _DateRow(
                label: 'Fecha vencimiento',
                date: _dueDate,
                onTap: () => _pickDate(isDue: true),
              ),
              const SizedBox(height: 10),
              _DateRow(
                label: 'Fecha de pago',
                date: _paidDate,
                onTap: () => _pickDate(isDue: false),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: _paymentMethod,
                decoration: const InputDecoration(
                  labelText: 'Método de pago',
                  border: OutlineInputBorder(),
                ),
                hint: const Text('Seleccionar (opcional)'),
                items: _paymentMethods
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setState(() => _paymentMethod = v),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descController,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryBlue,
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
                          'Registrar pago',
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

  Future<void> _pickDate({required bool isDue}) async {
    final initial = isDue ? _dueDate : _paidDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        if (isDue) {
          _dueDate = picked;
        } else {
          _paidDate = picked;
        }
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    // Si no es pago de cargo, requiere residente seleccionado
    if (!_isClosingCharge && _selectedResident == null) {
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
      final amount = _parseMoney(_amountController.text)!;
      final amountPaid =
          _isPartial && _amountPaidController.text.trim().isNotEmpty
              ? _parseMoney(_amountPaidController.text)
              : null;
      final desc = _descController.text.trim().isEmpty
          ? null
          : _descController.text.trim();

      if (_isClosingCharge) {
        // ── Pagar cargo existente (actualiza el documento, no crea uno nuevo)
        final charge = widget.chargeToClose!;
        final residentsProvider = context.read<ResidentsProvider>();
        final resident = residentsProvider.residents
            .where((r) => r.id == charge.residentId)
            .firstOrNull;
        if (resident == null) {
          throw 'No se encontró el residente del cargo.';
        }
        await context.read<PaymentsProvider>().payCharge(
          charge:       charge,
          resident:     resident,
          paidDate:     _paidDate,
          paymentType:  _paymentType,
          amountPaid:   _isPartial ? amountPaid : null,
          description:  desc,
          paymentMethod: _paymentMethod,
        );
      } else {
        // ── Pago independiente (crea documento nuevo)
        await context.read<PaymentsProvider>().registerPayment(
          resident:     _selectedResident!,
          amount:       amount,
          dueDate:      _dueDate,
          paidDate:     _paidDate,
          paymentType:  _paymentType,
          amountPaid:   amountPaid,
          description:  desc,
          paymentMethod: _paymentMethod,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pago registrado exitosamente'),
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
  final void Function(ResidentModel resident, double? suggestedAmount) onSelected;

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
            double? suggestedAmount;
            final propertyId = r.currentPropertyId;
            if (propertyId != null && propertyId.isNotEmpty) {
              try {
                final unitsProvider = context.read<UnitsProvider>();
                final unit = unitsProvider.units
                    .where((u) => u.id == propertyId)
                    .firstOrNull;
                if (unit != null && unit.price > 0) {
                  suggestedAmount = unit.price;
                }
              } catch (_) {}
            }
            onSelected(r, suggestedAmount);
          },
          validator: (v) =>
              v == null || v.isEmpty ? 'Selecciona un residente' : null,
        );
      },
    );
  }
}

class _PaymentTypeSelector extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;
  final bool showAdvance;

  const _PaymentTypeSelector({
    required this.selected,
    required this.onSelected,
    this.showAdvance = true,
  });

  @override
  Widget build(BuildContext context) {
    final types = [
      ('FULL', 'Pago completo'),
      ('PARTIAL', 'Pago parcial'),
      if (showAdvance) ('ADVANCE', 'Anticipo / Saldo a favor'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tipo de pago',
          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: types.map((t) {
            final isSelected = t.$1 == selected;
            return ChoiceChip(
              label: Text(t.$2, style: const TextStyle(fontSize: 13)),
              selected: isSelected,
              onSelected: (_) => onSelected(t.$1),
              selectedColor: AppTheme.primaryBlue,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : Colors.black87,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _DateRow extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _DateRow({
    required this.label,
    required this.date,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              '$label: ',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            Text(
              fmt.format(date),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            Icon(Icons.edit_outlined, size: 16, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }
}

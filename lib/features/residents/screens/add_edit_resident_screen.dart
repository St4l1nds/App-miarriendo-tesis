import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../models/resident_model.dart';
import '../providers/residents_provider.dart';

class AddEditResidentScreen extends StatefulWidget {
  final ResidentModel? resident;

  const AddEditResidentScreen({super.key, this.resident});

  @override
  State<AddEditResidentScreen> createState() => _AddEditResidentScreenState();
}

class _AddEditResidentScreenState extends State<AddEditResidentScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _idController;
  late final TextEditingController _emailController;
  late final TextEditingController _notesController;
  late final TextEditingController _depositController;
  bool _isSaving = false;

  bool get _isEditing => widget.resident != null;

  @override
  void initState() {
    super.initState();
    final r = widget.resident;
    _nameController = TextEditingController(text: r?.name ?? '');
    _phoneController = TextEditingController(text: r?.phone ?? '');
    _idController = TextEditingController(text: r?.idNumber ?? '');
    _emailController = TextEditingController(text: r?.email ?? '');
    _notesController = TextEditingController(text: r?.notes ?? '');
    _depositController = TextEditingController(
      text: r?.securityDepositTotal != null && r!.securityDepositTotal > 0
          ? r.securityDepositTotal.toStringAsFixed(2)
          : '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _idController.dispose();
    _emailController.dispose();
    _notesController.dispose();
    _depositController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar Residente' : 'Nuevo Residente'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: const Text(
              'Guardar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _SectionCard(
              title: 'Datos personales',
              children: [
                _Field(
                  controller: _nameController,
                  label: 'Nombre completo *',
                  hint: 'Ej: Juan Pérez',
                  icon: Icons.person_outline,
                  validator: (v) => v?.trim().isEmpty == true
                      ? 'El nombre es obligatorio'
                      : null,
                ),
                const SizedBox(height: 14),
                _Field(
                  controller: _phoneController,
                  label: 'Teléfono *',
                  hint: 'Ej: 0991234567',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: (v) => v?.trim().isEmpty == true
                      ? 'El teléfono es obligatorio'
                      : null,
                ),
                const SizedBox(height: 14),
                _Field(
                  controller: _idController,
                  label: 'Cédula / ID *',
                  hint: 'Ej: 1712345678',
                  icon: Icons.badge_outlined,
                  validator: (v) => v?.trim().isEmpty == true
                      ? 'La cédula/ID es obligatoria'
                      : null,
                ),
                const SizedBox(height: 14),
                _Field(
                  controller: _emailController,
                  label: 'Correo electrónico',
                  hint: 'Opcional',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: 'Depósito de garantía',
              children: [
                _Field(
                  controller: _depositController,
                  label: 'Monto total de garantía',
                  hint: '0.00',
                  icon: Icons.security_outlined,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    if (double.tryParse(v.trim()) == null) {
                      return 'Ingresa un número válido';
                    }
                    return null;
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: 'Notas',
              children: [
                TextFormField(
                  controller: _notesController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Observaciones adicionales (opcional)',
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: Color(0xFFFAFAFA),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            if (_isSaving)
              const Center(child: CircularProgressIndicator())
            else
              ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  _isEditing ? 'Guardar cambios' : 'Registrar residente',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final provider = context.read<ResidentsProvider>();
      final deposit = double.tryParse(_depositController.text.trim()) ?? 0.0;

      if (_isEditing) {
        final updated = widget.resident!.copyWith(
          name: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          idNumber: _idController.text.trim(),
          email: _emailController.text.trim(),
          notes: _notesController.text.trim(),
          securityDepositTotal: deposit,
        );
        await provider.updateResident(updated);
      } else {
        await provider.createResident(
          name: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          idNumber: _idController.text.trim(),
          email: _emailController.text.trim(),
          notes: _notesController.text.trim(),
          securityDepositTotal: deposit,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing ? 'Residente actualizado' : 'Residente registrado',
            ),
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
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 20),
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: const Color(0xFFFAFAFA),
      ),
    );
  }
}

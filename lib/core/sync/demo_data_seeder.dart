import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../constants/app_constants.dart';

/// Sembrador de datos profesionales de demostración para la defensa de tesis.
///
/// Genera un conjunto coherente y realista de datos que cubre TODOS los
/// escenarios funcionales descritos en el Capítulo VI de la tesis, de modo
/// que el tribunal pueda verificar visualmente cada caso:
///
///   • 2 ubicaciones (Edificio Norte / Edificio Sur)
///   • 8 unidades (4 por ubicación), 6 ocupadas y 2 vacantes
///   • 6 residentes activos con UUID v4 conforme RFC 4122
///   • Pagos que cubren los 6 estados clave:
///       - PAGADO completo (historial)             → A TIEMPO
///       - ABONO PARCIAL (incompleto)              → deuda parcial
///       - SALDO A FAVOR (anticipo)                → balance positivo
///       - PENDIENTE del mes actual (por cobrar)   → PRÓXIMO
///       - ATRASADO (1–7 días de mora)             → ATRASADO
///       - VENCIDO (> 7 días de mora)              → VENCIDO
///
/// Escribe directamente en Firestore mediante un `WriteBatch` atómico
/// (requiere conexión a internet). NO encola — está pensado para preparar
/// el estado antes de las capturas y pruebas, no para uso offline.
///
/// Las colecciones que toca (`residents`, `units`, `global_payments`) son
/// las mismas que usa la app en producción; los datos sembrados son
/// indistinguibles de los reales y se sincronizan normalmente.
class DemoDataSeeder {
  DemoDataSeeder._();

  static final DemoDataSeeder instance = DemoDataSeeder._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const Uuid _uuid = Uuid();

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Genera y persiste el conjunto completo de datos de demostración.
  /// Devuelve un [SeedReport] con el conteo de cada entidad creada.
  Future<SeedReport> seedProfessionalDemoData() async {
    final report = SeedReport();
    final now = DateTime.now();
    final batch = _db.batch();

    // ─── Definición de ubicaciones ─────────────────────────────────────────
    const norte = _Location(id: 'edificio_norte', name: 'Edificio Norte');
    const sur = _Location(id: 'edificio_sur', name: 'Edificio Sur');

    // ─── Definición de unidades ────────────────────────────────────────────
    final units = <_SeedUnit>[
      _SeedUnit(loc: norte, name: 'Apt 101', price: 300, dueDay: 5, order: 0),
      _SeedUnit(loc: norte, name: 'Apt 102', price: 350, dueDay: 5, order: 1),
      _SeedUnit(loc: norte, name: 'Apt 103', price: 280, dueDay: 10, order: 2),
      _SeedUnit(loc: norte, name: 'Apt 104', price: 400, dueDay: 1, order: 3),
      _SeedUnit(loc: sur, name: 'Apt 201', price: 320, dueDay: 5, order: 4),
      _SeedUnit(loc: sur, name: 'Apt 202', price: 300, dueDay: 5, order: 5),
      _SeedUnit(loc: sur, name: 'Apt 203', price: 380, dueDay: 15, order: 6),
      _SeedUnit(loc: sur, name: 'Apt 204', price: 420, dueDay: 1, order: 7),
    ];

    // Asignar un UUID a cada unidad.
    for (final u in units) {
      u.id = _uuid.v4();
    }

    // ─── Definición de residentes (6 — ocupan las primeras 6 unidades) ─────
    // Apt 104 (índice 3) y Apt 204 (índice 7) quedan VACANTES a propósito.
    final residents = <_SeedResident>[
      _SeedResident(
        name: 'Juan Pérez Méndez',
        phone: '0991111111',
        idNumber: '1710000001',
        unit: units[0], // Apt 101
        scenario: _Scenario.alDiaConPendiente,
      ),
      _SeedResident(
        name: 'María García López',
        phone: '0992222222',
        idNumber: '1710000002',
        unit: units[1], // Apt 102
        scenario: _Scenario.abonoParcial,
      ),
      _SeedResident(
        name: 'Carlos Rodríguez Núñez',
        phone: '0993333333',
        idNumber: '1710000003',
        unit: units[2], // Apt 103
        scenario: _Scenario.vencido,
      ),
      _SeedResident(
        name: 'Andrea Vega Torres',
        phone: '0994444444',
        idNumber: '1710000004',
        unit: units[4], // Apt 201
        scenario: _Scenario.saldoAFavor,
      ),
      _SeedResident(
        name: 'Luis Morales Castro',
        phone: '0995555555',
        idNumber: '1710000005',
        unit: units[5], // Apt 202
        scenario: _Scenario.atrasado,
      ),
      _SeedResident(
        name: 'Sofía Herrera Díaz',
        phone: '0996666666',
        idNumber: '1710000006',
        unit: units[6], // Apt 203
        scenario: _Scenario.buenHistorial,
      ),
    ];

    for (final r in residents) {
      r.id = _uuid.v4();
    }

    // ─── Escribir UNIDADES ─────────────────────────────────────────────────
    for (final u in units) {
      // ¿Esta unidad tiene residente asignado?
      final occupant = residents.where((r) => r.unit.id == u.id).firstOrNull;
      final unitRef = _db.collection(AppConstants.unitsCollection).doc(u.id);
      batch.set(unitRef, {
        'id': u.id,
        'locationId': u.loc.id,
        'locationName': u.loc.name,
        'name': u.name,
        'description': null,
        'price': u.price,
        'paymentDueDay': u.dueDay,
        'orderIndex': u.order,
        'currentResidentId': occupant?.id,
        'currentResidentName': occupant?.name,
        'syncVersion': 1,
        'createdBy': _uid,
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });
      report.units++;
      report.locations.add(u.loc.name);
    }

    // ─── Escribir RESIDENTES + sus PAGOS ───────────────────────────────────
    for (final r in residents) {
      // Cada escenario devuelve sus pagos Y el saldo final exacto del
      // residente, evitando recalcular (y posibles dobles conteos).
      final result = _buildPaymentsForScenario(r, now);
      final payments = result.payments;
      r.accountBalance = result.balance;

      // Documento del residente.
      final residentRef = _db
          .collection(AppConstants.residentsCollection)
          .doc(r.id);
      batch.set(residentRef, {
        'name': r.name,
        'phone': r.phone,
        'idNumber': r.idNumber,
        'email': '',
        'currentPropertyId': r.unit.id,
        'currentPropertyName': r.unit.name,
        'currentLocationId': r.unit.loc.id,
        'currentLocationName': r.unit.loc.name,
        'isActive': true,
        'notes': 'Residente de demostración (datos de prueba para la tesis).',
        'accountBalance': r.accountBalance,
        'securityDepositTotal': r.unit.price, // 1 mes de depósito
        'securityDepositPayments': <Map<String, dynamic>>[],
        'stayHistory': [
          {
            'propertyId': r.unit.id,
            'propertyName': r.unit.name,
            'location': r.unit.loc.name,
            'startDate': Timestamp.fromDate(_monthsAgo(now, 6)),
            'endDate': null,
          },
        ],
        'syncVersion': 1,
        'createdBy': _uid,
        'createdAt': Timestamp.fromDate(_monthsAgo(now, 6)),
        'updatedAt': Timestamp.fromDate(now),
      });
      report.residents++;

      // Documentos de pago del residente.
      for (final p in payments) {
        final payRef = _db
            .collection(AppConstants.paymentsCollection)
            .doc(_uuid.v4());
        final sortDate = p.paidDate ?? p.dueDate;
        batch.set(payRef, {
          'unitId': r.unit.id,
          'unitName': r.unit.name,
          'propertyId': r.unit.id,
          'propertyName': r.unit.name,
          'residentId': r.id,
          'residentName': r.name,
          'amount': p.amount,
          'amountPaid': p.amountPaid,
          'dueDate': Timestamp.fromDate(p.dueDate),
          'paidDate': p.paidDate != null
              ? Timestamp.fromDate(p.paidDate!)
              : null,
          'sortDate': Timestamp.fromDate(sortDate),
          'isPaid': p.isPaid,
          'proofUrl': null,
          'description': p.description,
          'paymentMethod': p.isPaid ? 'Efectivo' : null,
          'registeredBy': _uid,
          'paymentType': p.paymentType,
          'balanceAfterPayment': p.balanceAfterPayment,
          'statusLabel': p.statusLabel,
          'isManualAdjustment': false,
          'localTimestamp': Timestamp.fromDate(sortDate),
          'syncVersion': 1,
          'createdBy': _uid,
          'createdAt': Timestamp.fromDate(sortDate),
          'updatedAt': Timestamp.fromDate(sortDate),
        });
        report.payments++;
        if (p.isPaid) {
          report.paidPayments++;
        } else {
          report.pendingPayments++;
        }
      }
    }

    // ─── Commit atómico ────────────────────────────────────────────────────
    await batch.commit();

    if (kDebugMode) {
      debugPrint('[DemoDataSeeder] $report');
    }

    return report;
  }

  // ─── Construcción de pagos por escenario ─────────────────────────────────

  ({List<_SeedPayment> payments, double balance}) _buildPaymentsForScenario(
    _SeedResident r,
    DateTime now,
  ) {
    final price = r.unit.price;
    final dueDay = r.unit.dueDay;

    DateTime dueOn(int monthsAgo) {
      final base = _monthsAgo(now, monthsAgo);
      final day = dueDay.clamp(1, 28);
      return DateTime(base.year, base.month, day);
    }

    DateTime daysFromNow(int days) {
      final today = DateTime(now.year, now.month, now.day);
      return today.add(Duration(days: days));
    }

    // Pago completo de un mes pasado (queda en historial, "A TIEMPO").
    _SeedPayment full(int monthsAgo, double balanceAfter) {
      final due = dueOn(monthsAgo);
      return _SeedPayment(
        amount: price,
        amountPaid: price,
        dueDate: due,
        paidDate: due, // pagado el día de vencimiento → A TIEMPO
        isPaid: true,
        paymentType: 'FULL',
        statusLabel: 'PAGADO',
        balanceAfterPayment: balanceAfter,
        description: 'Arriendo ${_monthName(due)} ${due.year}',
      );
    }

    switch (r.scenario) {
      // ── Al día + un cargo PRÓXIMO a vencer (por cobrar) ─────────────────
      case _Scenario.alDiaConPendiente:
        final due = daysFromNow(5); // vence en 5 días → PRÓXIMO
        return (
          payments: [
            full(2, 0),
            full(1, 0),
            _SeedPayment(
              amount: price,
              amountPaid: null,
              dueDate: due,
              paidDate: null,
              isPaid: false,
              paymentType: 'CHARGE',
              statusLabel: _statusForUnpaid(due, now),
              balanceAfterPayment: -price,
              description: 'Arriendo ${_monthName(due)} ${due.year}',
            ),
          ],
          balance: -price, // debe el mes por cobrar
        );

      // ── Abono parcial: abono en historial + saldo pendiente en pagos ────
      case _Scenario.abonoParcial:
        final dueMes = dueOn(0);
        const abono = 200.0;
        final restante = price - abono; // saldo que aún debe
        final dueRestante = daysFromNow(3); // saldo vence en 3 días
        return (
          payments: [
            // Mes anterior pagado completo.
            full(1, 0),
            // Abono parcial del mes actual (HISTORIAL, "ABONO PARCIAL").
            _SeedPayment(
              amount: price,
              amountPaid: abono,
              dueDate: dueMes,
              paidDate: dueMes,
              isPaid: true,
              paymentType: 'PARTIAL',
              statusLabel: 'ABONO PARCIAL',
              balanceAfterPayment: -restante,
              description:
                  'Abono parcial arriendo ${_monthName(dueMes)} '
                  '${dueMes.year} (\$${abono.toStringAsFixed(0)} de '
                  '\$${price.toStringAsFixed(0)})',
            ),
            // Saldo pendiente del abono (PENDIENTES, por cobrar).
            _SeedPayment(
              amount: restante,
              amountPaid: null,
              dueDate: dueRestante,
              paidDate: null,
              isPaid: false,
              paymentType: 'CHARGE',
              statusLabel: _statusForUnpaid(dueRestante, now),
              balanceAfterPayment: -restante,
              description:
                  'Saldo pendiente arriendo ${_monthName(dueMes)} '
                  '${dueMes.year}',
            ),
          ],
          balance: -restante, // debe solo el saldo, sin doble conteo
        );

      // ── Cargo vencido (> 7 días de mora) ────────────────────────────────
      case _Scenario.vencido:
        final due = daysFromNow(-15); // venció hace 15 días
        return (
          payments: [
            _SeedPayment(
              amount: price,
              amountPaid: null,
              dueDate: due,
              paidDate: null,
              isPaid: false,
              paymentType: 'CHARGE',
              statusLabel: 'VENCIDO',
              balanceAfterPayment: -price,
              description: 'Arriendo ${_monthName(due)} ${due.year}',
            ),
          ],
          balance: -price,
        );

      // ── Saldo a favor (anticipo) ────────────────────────────────────────
      case _Scenario.saldoAFavor:
        final dueCurrent = dueOn(0);
        final dueNext = _monthsAgo(now, -1); // próximo mes
        return (
          payments: [
            full(1, 0),
            // Pago del mes actual.
            _SeedPayment(
              amount: price,
              amountPaid: price,
              dueDate: dueCurrent,
              paidDate: dueCurrent,
              isPaid: true,
              paymentType: 'FULL',
              statusLabel: 'PAGADO',
              balanceAfterPayment: 0,
              description:
                  'Arriendo ${_monthName(dueCurrent)} '
                  '${dueCurrent.year}',
            ),
            // Anticipo del próximo mes (SALDO A FAVOR).
            _SeedPayment(
              amount: price,
              amountPaid: price,
              dueDate: dueNext,
              paidDate: now,
              isPaid: true,
              paymentType: 'ADVANCE',
              statusLabel: 'SALDO A FAVOR',
              balanceAfterPayment: price,
              description:
                  'Anticipo arriendo ${_monthName(dueNext)} '
                  '${dueNext.year}',
            ),
          ],
          balance: price, // saldo a favor
        );

      // ── Atrasado (1–7 días de mora) ─────────────────────────────────────
      case _Scenario.atrasado:
        final due = daysFromNow(-3); // venció hace 3 días
        return (
          payments: [
            _SeedPayment(
              amount: price,
              amountPaid: null,
              dueDate: due,
              paidDate: null,
              isPaid: false,
              paymentType: 'CHARGE',
              statusLabel: 'ATRASADO',
              balanceAfterPayment: -price,
              description: 'Arriendo ${_monthName(due)} ${due.year}',
            ),
          ],
          balance: -price,
        );

      // ── Buen historial (3 pagos completos consecutivos) ─────────────────
      case _Scenario.buenHistorial:
        return (payments: [full(3, 0), full(2, 0), full(1, 0)], balance: 0);
    }
  }

  // ─── Helpers de fechas ───────────────────────────────────────────────────

  DateTime _monthsAgo(DateTime from, int months) {
    // months negativo = futuro
    var year = from.year;
    var month = from.month - months;
    while (month <= 0) {
      month += 12;
      year -= 1;
    }
    while (month > 12) {
      month -= 12;
      year += 1;
    }
    final day = from.day.clamp(1, 28);
    return DateTime(year, month, day);
  }

  String _statusForUnpaid(DateTime due, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final dueDate = DateTime(due.year, due.month, due.day);
    final diff = today.difference(dueDate).inDays;
    if (diff > 7) return 'VENCIDO';
    if (diff > 0) return 'ATRASADO';
    if (diff <= 0 && diff >= -7) return 'PROXIMO';
    return 'PENDIENTE';
  }

  String _monthName(DateTime d) {
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    return months[d.month - 1];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Modelos internos del seeder
// ─────────────────────────────────────────────────────────────────────────────

enum _Scenario {
  alDiaConPendiente,
  abonoParcial,
  vencido,
  saldoAFavor,
  atrasado,
  buenHistorial,
}

class _Location {
  final String id;
  final String name;
  const _Location({required this.id, required this.name});
}

class _SeedUnit {
  final _Location loc;
  final String name;
  final double price;
  final int dueDay;
  final int order;
  String id = '';

  _SeedUnit({
    required this.loc,
    required this.name,
    required this.price,
    required this.dueDay,
    required this.order,
  });
}

class _SeedResident {
  final String name;
  final String phone;
  final String idNumber;
  final _SeedUnit unit;
  final _Scenario scenario;
  String id = '';
  double accountBalance = 0;

  _SeedResident({
    required this.name,
    required this.phone,
    required this.idNumber,
    required this.unit,
    required this.scenario,
  });
}

class _SeedPayment {
  final double amount;
  final double? amountPaid;
  final DateTime dueDate;
  final DateTime? paidDate;
  final bool isPaid;
  final String paymentType;
  final String statusLabel;
  final double balanceAfterPayment;
  final String description;

  _SeedPayment({
    required this.amount,
    required this.amountPaid,
    required this.dueDate,
    required this.paidDate,
    required this.isPaid,
    required this.paymentType,
    required this.statusLabel,
    required this.balanceAfterPayment,
    required this.description,
  });
}

/// Reporte del resultado del sembrado de datos.
class SeedReport {
  int locationsCount = 0;
  int units = 0;
  int residents = 0;
  int payments = 0;
  int paidPayments = 0;
  int pendingPayments = 0;
  final Set<String> locations = <String>{};

  @override
  String toString() {
    return 'SeedReport(ubicaciones: ${locations.length}, unidades: $units, '
        'residentes: $residents, pagos: $payments '
        '[$paidPayments pagados, $pendingPayments pendientes])';
  }
}

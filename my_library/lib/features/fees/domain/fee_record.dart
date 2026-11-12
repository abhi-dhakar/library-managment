import 'package:equatable/equatable.dart';

class FeePayment extends Equatable {
  const FeePayment({required this.id, required this.amount, required this.method, required this.date, this.notes = ''});
  final String id;
  final double amount;
  final String method;
  final DateTime date;
  final String notes;
  factory FeePayment.fromMap(Map<String, dynamic> map) => FeePayment(
    id: map['id'] as String? ?? '', amount: (map['amount'] as num).toDouble(),
    method: map['payment_method'] as String? ?? '',
    date: DateTime.parse(map['payment_date'] as String), notes: map['notes'] as String? ?? '',
  );
  @override List<Object?> get props => [id, amount, method, date, notes];
}

class FeeRecord extends Equatable {
  const FeeRecord({required this.id, required this.studentId, required this.studentName,
    required this.type, required this.month, required this.year, required this.amount,
    required this.date, required this.paid, this.notes = '', this.payments = const []});
  final String id, studentId, studentName, type, notes;
  final int month, year;
  final double amount, paid;
  final DateTime date;
  final List<FeePayment> payments;
  double get remaining => (amount - paid).clamp(0, amount).toDouble();
  String get status => remaining <= 0 ? 'Paid' : paid > 0 ? 'Partially Paid' : 'Pending';
  factory FeeRecord.fromLedger(Map<String, dynamic> map, String studentName) => FeeRecord(
    id: map['id'] as String, studentId: map['student_id'] as String, studentName: studentName,
    type: map['fee_type'] as String, month: (map['billing_month'] as num).toInt(),
    year: (map['billing_year'] as num).toInt(), amount: (map['amount'] as num).toDouble(),
    date: DateTime.parse(map['fee_date'] as String), paid: (map['paid'] as num).toDouble(),
    notes: map['notes'] as String? ?? '',
    payments: ((map['payments'] as List?) ?? const []).map((e) => FeePayment.fromMap(Map<String,dynamic>.from(e as Map))).toList(),
  );
  @override List<Object?> get props => [id, studentId, studentName, type, month, year, amount, date, paid, notes, payments];
}

class FeeOverview extends Equatable {
  const FeeOverview({this.today = 0, this.month = 0, this.pending = 0, this.studentsPending = 0, this.cash = 0, this.online = 0});
  final double today, month, pending, cash, online;
  final int studentsPending;
  factory FeeOverview.fromMap(Map<String,dynamic> map) => FeeOverview(
    today: (map['today_collection'] as num? ?? 0).toDouble(), month: (map['month_collection'] as num? ?? 0).toDouble(),
    pending: (map['total_pending'] as num? ?? 0).toDouble(), studentsPending: (map['students_pending'] as num? ?? 0).toInt(),
    cash: (map['cash_collection'] as num? ?? 0).toDouble(), online: (map['online_collection'] as num? ?? 0).toDouble());
  @override List<Object?> get props => [today, month, pending, studentsPending, cash, online];
}

import 'package:intl/intl.dart';
import 'package:my_library/core/utils/money_format.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';
import 'package:my_library/features/students/domain/student_model.dart';

enum MessageTemplate {
  feeReminder('Fee reminder'),
  paymentConfirmation('Payment confirmation'),
  announcement('Library announcement'),
  custom('Custom message');

  const MessageTemplate(this.label);
  final String label;
}

class MessageComposer {
  const MessageComposer._();

  static String? compose({
    required MessageTemplate template,
    required StudentModel student,
    required String libraryName,
    required List<FeeRecord> feeRecords,
    String body = '',
  }) {
    final greeting = 'Hello ${student.fullName},';
    final signature = '\n\n— $libraryName';
    switch (template) {
      case MessageTemplate.feeReminder:
        final pending = feeRecords.where((fee) => fee.studentId == student.id && fee.remaining > 0).toList();
        if (pending.isEmpty) return null;
        final outstanding = pending.fold<double>(0, (sum, fee) => sum + fee.remaining);
        final cycles = pending.map((fee) => '${DateFormat.MMM().format(DateTime(2020, fee.month))} ${fee.year}').toSet().join(', ');
        return '$greeting this is a friendly reminder that your outstanding library fees are '
            '${MoneyFormat.amount(outstanding)} for $cycles. Please contact us if you have already paid.$signature';

      case MessageTemplate.paymentConfirmation:
        final payments = <({FeeRecord fee, FeePayment payment})>[];
        for (final fee in feeRecords.where((fee) => fee.studentId == student.id)) {
          for (final payment in fee.payments) {
            payments.add((fee: fee, payment: payment));
          }
        }
        if (payments.isEmpty) return null;
        payments.sort((a, b) => b.payment.date.compareTo(a.payment.date));
        final latest = payments.first;
        return '$greeting we received ${MoneyFormat.amount(latest.payment.amount)} via '
            '${latest.payment.method} on ${DateFormat.yMMMd().format(latest.payment.date)} '
            'for your ${DateFormat.MMMM().format(DateTime(2020, latest.fee.month))} ${latest.fee.year} fee. Thank you!$signature';

      case MessageTemplate.announcement:
      case MessageTemplate.custom:
        final trimmed = body.trim();
        if (trimmed.isEmpty) return null;
        final personalized = trimmed
            .replaceAll('{name}', student.fullName)
            .replaceAll('{library}', libraryName);
        return '$greeting\n\n$personalized$signature';
    }
  }

  /// WhatsApp expects a country calling code. Ten-digit local IN mobile
  /// numbers use the entered country prefix; already international numbers
  /// remain untouched. Leading zeroes and punctuation are normalized.
  static String normalizePhone(String value, {String countryCode = '91'}) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    final prefix = countryCode.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('0') && digits.length == 11) digits = digits.substring(1);
    if (digits.length == 10 && prefix.isNotEmpty) digits = '$prefix$digits';
    return digits;
  }
}

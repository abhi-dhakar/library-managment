import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';
import 'package:my_library/features/messaging/domain/message_composer.dart';
import 'package:my_library/features/students/domain/student_model.dart';

void main() {
  const student = StudentModel(id: 's1', fullName: 'Anita Rao', mobile: '09876543210');
  final due = FeeRecord(
    id: 'f1', studentId: 's1', studentName: 'Anita Rao', type: 'Monthly',
    month: 11, year: 2026, amount: 1000, paid: 250, date: DateTime(2026, 11, 5),
    payments: [FeePayment(id: 'p1', amount: 250, method: 'UPI', date: DateTime(2026, 11, 6))],
  );

  test('fee reminder includes calculated outstanding balance and billing cycle', () {
    final message = MessageComposer.compose(
      template: MessageTemplate.feeReminder,
      student: student,
      libraryName: 'Sunrise Library',
      feeRecords: [due],
    );
    expect(message, contains('₹750.00'));
    expect(message, contains('Nov 2026'));
    expect(message, contains('Sunrise Library'));
  });

  test('payment confirmation uses actual payment method and date', () {
    final message = MessageComposer.compose(
      template: MessageTemplate.paymentConfirmation,
      student: student,
      libraryName: 'Sunrise Library',
      feeRecords: [due],
    );
    expect(message, contains('₹250.00 via UPI'));
    expect(message, contains('Nov 6, 2026'));
  });

  test('custom message personalizes placeholders and requires text', () {
    expect(MessageComposer.compose(
      template: MessageTemplate.custom,
      student: student,
      libraryName: 'Sunrise Library',
      feeRecords: const [],
    ), isNull);
    final message = MessageComposer.compose(
      template: MessageTemplate.custom,
      student: student,
      libraryName: 'Sunrise Library',
      feeRecords: const [],
      body: 'Hi {name}, welcome to {library}.',
    );
    expect(message, contains('Hi Anita Rao, welcome to Sunrise Library.'));
  });

  test('mobile numbers normalize to WhatsApp international format', () {
    expect(MessageComposer.normalizePhone('09876 543210'), '919876543210');
    expect(MessageComposer.normalizePhone('+91-98765-43210'), '919876543210');
    expect(MessageComposer.normalizePhone('1234567890', countryCode: '+1'), '11234567890');
  });
}

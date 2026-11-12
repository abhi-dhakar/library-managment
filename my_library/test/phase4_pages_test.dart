import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/core/state/async_list_state.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/fees/domain/fee_provider.dart';
import 'package:my_library/features/messaging/presentation/messaging_page.dart';
import 'package:my_library/features/reports/presentation/reports_page.dart';
import 'package:my_library/features/students/domain/student_providers.dart';

class _FakeBatches extends StateNotifier<AsyncListState<BatchModel>> {
  _FakeBatches() : super(const AsyncListState<BatchModel>(hasLoaded: true));
}

class _FakeDirectory extends StateNotifier<StudentDirectoryState> {
  _FakeDirectory() : super(const StudentDirectoryState(hasLoaded: true));
}

void main() {
  testWidgets('messaging page offers recipient scopes and templates with review notice', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentLibraryIdProvider.overrideWithValue(''),
        currentMemberProvider.overrideWithValue(null),
        batchesProvider.overrideWith((ref) => _FakeBatches()),
        studentDirectoryProvider.overrideWith((ref) => _FakeDirectory()),
        feeLedgerProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(home: MessagingPage()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp messages'), findsOneWidget);
    expect(find.textContaining('Review and send each message yourself'), findsOneWidget);
    expect(find.text('Recipients'), findsOneWidget);
    expect(find.text('Message template'), findsOneWidget);
  });

  testWidgets('reports page presents date-range and export workflow', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentLibraryIdProvider.overrideWithValue(''),
        batchesProvider.overrideWith((ref) => _FakeBatches()),
      ],
      child: const MaterialApp(home: ReportsPage()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Reports & exports'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Date range'), findsOneWidget);
    expect(find.text('Run report'), findsOneWidget);
    expect(find.text('Choose a report'), findsOneWidget);
  });
}

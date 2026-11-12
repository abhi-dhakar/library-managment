import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/fees/data/fee_datasource.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';

final feeDatasourceProvider = Provider<FeeDatasource>((ref) => FeeDatasource(ref.watch(supabaseClientProvider)));
final feeLedgerProvider = FutureProvider<List<FeeRecord>>((ref) async {
  final libraryId = ref.watch(currentLibraryIdProvider);
  if (libraryId.isEmpty) return const [];
  return ref.watch(feeDatasourceProvider).fetchLedger(libraryId);
});
final feeOverviewProvider = FutureProvider<FeeOverview>((ref) async {
  final libraryId = ref.watch(currentLibraryIdProvider);
  if (libraryId.isEmpty) return const FeeOverview();
  return ref.watch(feeDatasourceProvider).overview(libraryId);
});

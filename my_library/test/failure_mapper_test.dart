import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/errors/failure_mapper.dart';

void main() {
  test('socket and timeout errors become recoverable network failures', () {
    expect(mapSupabaseError(const SocketException('offline')), isA<NetworkFailure>());
    expect(mapSupabaseError(TimeoutException('request timed out')), isA<NetworkFailure>());
  });

  test('existing failures are preserved without losing their category', () {
    const failure = ValidationFailure('Invalid amount');
    expect(identical(mapSupabaseError(failure), failure), isTrue);
  });
}

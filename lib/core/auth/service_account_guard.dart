import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

Future<({String source, String nonce})> serviceAccountGuard(
  String expected,
) async {
  final nonce = List.generate(
    24,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final source = await rootBundle.loadString('assets/service_account_guard.js');
  return (
    source: source
        .replaceAll('__EXPECTED_ACCOUNT__', jsonEncode(expected))
        .replaceAll('__GUARD_NONCE__', jsonEncode(nonce)),
    nonce: nonce,
  );
}

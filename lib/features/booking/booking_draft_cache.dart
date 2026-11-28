import 'dart:convert';

/// Editing data only; never a running task or submission consent.
class BookingDraftCache {
  static int generation = 0;
  static final _drafts = <String, String>{};
  static Map<String, dynamic>? read(String account) => _drafts[account] == null
      ? null
      : jsonDecode(_drafts[account]!) as Map<String, dynamic>;
  static void put(String account, Map<String, dynamic> draft) {
    _drafts[account] = jsonEncode(draft);
  }

  static void clear() {
    generation++;
    _drafts.clear();
  }
}

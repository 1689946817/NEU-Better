import 'dart:convert';

/// Reusable preferences share the account's encrypted draft envelope. Dated
/// execution and submission consent are deliberately never copied into presets.
class BookingPresets {
  BookingPresets._(this.entries, this.selected);
  final List<Map<String, dynamic>> entries;
  String? selected;
  static Map<String, dynamic> preferences(Map<String, dynamic> draft) =>
      jsonDecode(
        jsonEncode({
          for (final key in [
            'companions',
            'slots',
            'courts',
            'customCourtsText',
            'anyCourt',
            'executionClock',
          ])
            if (draft.containsKey(key)) key: draft[key],
          if (!draft.containsKey('executionClock') &&
              _legacyClock(draft) != null)
            'executionClock': _legacyClock(draft),
        }),
      ) as Map<String, dynamic>;
  static String? _legacyClock(Map<String, dynamic> draft) {
    final raw = draft['executeAt'];
    final at = raw is String ? DateTime.tryParse(raw) : null;
    return at == null
        ? null
        : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  }

  factory BookingPresets.fromDraft(Map<String, dynamic>? draft) {
    final raw = draft?['presets'];
    final entries = <Map<String, dynamic>>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map &&
            item['id'] is String &&
            item['name'] is String &&
            item['preferences'] is Map) {
          entries.add({
            'id': item['id'],
            'name': item['name'],
            'preferences': preferences(
              Map<String, dynamic>.from(item['preferences'] as Map),
            ),
          });
        }
      }
    } else if (draft != null) {
      entries.add({
        'id': 'default',
        'name': '默认预设',
        'preferences': preferences(draft),
      });
    }
    final selected = draft?['selectedPreset'];
    return BookingPresets._(
      entries,
      entries.any((p) => p['id'] == selected)
          ? selected as String
          : entries.firstOrNull?['id'] as String?,
    );
  }
  Map<String, dynamic> get selectedPreferences => preferences(
    entries.where((p) => p['id'] == selected).firstOrNull?['preferences']
            as Map<String, dynamic>? ??
        {},
  );
  void save(String name, Map<String, dynamic> draft) {
    name = name.trim();
    if (name.isEmpty || name.length > 40) throw ArgumentError('预设名称须为 1–40 字');
    if (entries.any((p) => p['name'] == name)) {
      throw ArgumentError('预设名称重复');
    }
    final existing = entries.where((p) => p['name'] == name).firstOrNull;
    final id =
        existing?['id'] as String? ??
        DateTime.now().microsecondsSinceEpoch.toString();
    entries.removeWhere((p) => p['id'] == id);
    entries.add({'id': id, 'name': name, 'preferences': preferences(draft)});
    selected = id;
  }

  void update(Map<String, dynamic> draft) {
    for (final entry in entries) {
      if (entry['id'] == selected) entry['preferences'] = preferences(draft);
    }
  }

  void rename(String name) {
    name = name.trim();
    if (name.isEmpty ||
        name.length > 40 ||
        entries.any((p) => p['id'] != selected && p['name'] == name)) {
      throw ArgumentError('名称为空、过长或重复');
    }
    for (final entry in entries) {
      if (entry['id'] == selected) entry['name'] = name;
    }
  }

  void deleteSelected() {
    entries.removeWhere((p) => p['id'] == selected);
    selected = entries.firstOrNull?['id'] as String?;
  }

  Map<String, dynamic> toJson() => {
    'presets': entries,
    'selectedPreset': selected,
  };
}

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_presets.dart';

void main() {
  test('migrates partial legacy draft and never retains dated execution or consent in preset', () {
    final presets = BookingPresets.fromDraft({
      'companions': [
        {'name': 'partial', 'no': ''},
      ],
      'date': '2026-01-01',
      'executeAt': 'later',
      'autoCreate': true,
    });
    expect(presets.entries.single['name'], '默认预设');
    expect(presets.selectedPreferences['companions'], [
      {'name': 'partial', 'no': ''},
    ]);
    expect(presets.selectedPreferences.containsKey('date'), isFalse);
    expect(presets.selectedPreferences.containsKey('autoCreate'), isFalse);
  });
  test('named CRUD and selected restoration preserve independent copies', () {
    final presets = BookingPresets.fromDraft(null);
    presets.save('晚场', {
      'companions': [
        {'name': 'A', 'no': ''},
      ],
    });
    final restored = BookingPresets.fromDraft(presets.toJson());
    expect(restored.selectedPreferences['companions'], [
      {'name': 'A', 'no': ''},
    ]);
    restored.rename('早场');
    expect(restored.entries.single['name'], '早场');
    restored.deleteSelected();
    expect(restored.entries, isEmpty);
  });
  test('legacy dated execution migrates into a reusable clock only', () {
    final presets = BookingPresets.fromDraft({
      'executeAt': '2026-11-26T12:30:00',
      'companions': [],
    });
    expect(presets.selectedPreferences['executionClock'], '12:30');
    expect(presets.selectedPreferences.containsKey('executeAt'), isFalse);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';

void main() {
  test('calendar requires explicit Monday anchor and keeps outside dates nullable', () {
    final term = AgendaTerm(id: '2026', monday: DateTime(2026, 12, 28), weeks: 3);
    expect(term.weekOn(DateTime(2027, 1, 3)), 1);
    expect(term.weekOn(DateTime(2027, 1, 4)), 2);
    expect(term.weekOn(DateTime(2026, 12, 27)), isNull);
    expect(term.weekOn(DateTime(2027, 1, 18)), isNull);
    expect(() => AgendaTerm(id: 'x', monday: DateTime(2026, 12, 29)), throwsArgumentError);
    expect(AgendaTerm(id: 'x').weekOn(DateTime(2026)), isNull);
  });
  test('week exceptions retain identity through anchor change; date events stay fixed', () {
    final term = AgendaTerm(id: 't', monday: DateTime(2024, 2, 26));
    final series = AgendaEvent(id: 's', title: 'weekly', termId: 't', weeks: {1, 2}, weekday: 4);
    final fixed = AgendaEvent(id: 'd', title: 'fixed', date: DateTime(2024, 2, 29));
    final doc = AgendaDocument(terms: [term], events: [series, fixed], exceptions: [
      AgendaException(seriesId: 's', week: 2, cancelled: true),
    ]);
    expect(doc.onDate(DateTime(2024, 2, 29)).length, 2);
    expect(doc.onDate(DateTime(2024, 3, 7)), isEmpty);
    final preview = doc.previewAnchor('t', DateTime(2024, 3, 4));
    expect(preview.single.before, DateTime(2024, 2, 29));
    expect(preview.single.after, DateTime(2024, 3, 7));
    final moved = doc.withAnchor('t', DateTime(2024, 3, 4));
    expect(moved.onDate(DateTime(2024, 2, 29)).single.event.id, 'd');
    expect(moved.onDate(DateTime(2024, 3, 7)).single.event.id, 's');
  });
  test('arbitrary minute intervals reject overnight and overlap boundaries correctly', () {
    expect(() => AgendaEvent(id: 'x', title: 'x', date: DateTime(2026), start: 1380, end: 30), throwsArgumentError);
    final a = AgendaEvent(id: 'a', title: 'a', date: DateTime(2026), start: 30, end: 75);
    final b = AgendaEvent(id: 'b', title: 'b', date: DateTime(2026), start: 75, end: 100);
    expect(a.overlaps(b), isFalse);
    expect(a.overlaps(b.copyWith(start: 60)), isTrue);
  });
}

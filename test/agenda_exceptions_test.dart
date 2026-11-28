import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
void main(){
 test('term rejects invalid week/day and collection inputs cannot mutate saved rules',(){
 final term=AgendaTerm(id:'t',monday:DateTime(2026,12,28),weeks:2);
 expect(()=>term.dateFor(0,1),throwsArgumentError);expect(()=>term.dateFor(1,8),throwsArgumentError);
 final weeks={1};final event=AgendaEvent(id:'s',title:'series',termId:'t',weeks:weeks);
 weeks.add(2);expect(event.weeks,{1});
 });
 test('relative exception date offset and stable identity move with anchor across year',(){
 final d=AgendaDocument(terms:[AgendaTerm(id:'t',monday:DateTime(2026,12,28))],events:[AgendaEvent(id:'s',title:'s',termId:'t',weeks:{1},weekday:1)],exceptions:[AgendaException(seriesId:'s',week:1,dayOffset:8,replacement:AgendaEvent(id:'other',title:'changed',date:DateTime(2027,1,5)))]);
 expect(d.onDate(DateTime(2027,1,5)).single.key,'s:1');
 final p=d.previewAnchor('t',DateTime(2027,1,4));expect(p.single.before,DateTime(2027,1,5));expect(p.single.after,DateTime(2027,1,12));
 });
}

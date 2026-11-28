import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
void main(){test('document rejects duplicate identities and unanchored recurring events',(){
 expect(()=>AgendaDocument.fromJson({'version':1,'todos':[AgendaTodo(id:'t',title:'a').toJson(),AgendaTodo(id:'t',title:'b').toJson()],'events':[],'terms':[],'exceptions':[]}),throwsFormatException);
 expect(()=>AgendaDocument.fromJson({'version':1,'todos':[],'events':[AgendaEvent(id:'e',title:'e',termId:'missing',weeks:{1}).toJson()],'terms':[],'exceptions':[]}),throwsFormatException);
});}

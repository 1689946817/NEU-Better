import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_calendar.dart';
import 'package:neu_better_pro/features/agenda/agenda_store.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';
void main(){
 testWidgets('Sunday viewport passes actual course date and teaching week to editor',(tester)async{
 final data=TimetableData(termName:'t',totalWeeks:4,currentWeek:1,termStartDate:DateTime(2026,12,28),sessions:[CourseSession(id:'sun',name:'Sunday week one',teacher:'',room:'',className:'',day:7,startPeriod:1,endPeriod:2,weeks:{1}),CourseSession(id:'mon',name:'Monday week two',teacher:'',room:'',className:'',day:1,startPeriod:1,endPeriod:2,weeks:{2})]);
 DateTime? tapped;int? week;
 await tester.pumpWidget(MaterialApp(home:Scaffold(body:AgendaCalendar(data:data,sundayFirst:true,initialDate:DateTime(2027,1,3),onOpenCourse:(c,date,w){tapped=date;week=w;}))));await tester.pump();
 expect(find.text('Sunday week one'),findsOneWidget);expect(find.text('Monday week two'),findsOneWidget);
 await tester.tap(find.text('Monday week two'));await tester.pump();expect(tapped,DateTime(2027,1,4));expect(week,2);
 });
 testWidgets('empty timetable still offers personal calendar and unbounded date navigation',(tester)async{
 final dir=(await tester.runAsync(()=>Directory.systemTemp.createTemp('calendar')))!;addTearDown(()=>tester.runAsync(()=>dir.delete(recursive:true)));
 tester.view.physicalSize=const Size(320,800);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
 await tester.pumpWidget(MaterialApp(home:Scaffold(body:AgendaCalendar(data:TimetableData.empty,store:AgendaStore(account:'a',file:File('${dir.path}/a')),initialDate:DateTime(2027,1,1)))));
 await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:100)));await tester.pumpAndSettle();
 expect(find.byTooltip('添加个人日程'),findsOneWidget);expect(find.text('2027-01-01'),findsOneWidget);expect(find.textContaining('非教学周'),findsOneWidget);expect(tester.takeException(),isNull);
 await tester.tap(find.byTooltip('下一段日期'));await tester.pumpAndSettle();expect(find.text('2027-01-08'),findsOneWidget);
});}

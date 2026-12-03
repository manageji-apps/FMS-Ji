import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fms_ji/core/app_state.dart';
import 'package:fms_ji/core/db.dart';
import 'package:fms_ji/core/report_data.dart';
import 'package:fms_ji/core/store.dart';
import 'package:fms_ji/core/util.dart';
import 'package:fms_ji/screens/dashboard.dart';
import 'package:fms_ji/screens/forms.dart';
import 'package:fms_ji/screens/notifications_screen.dart';
import 'package:fms_ji/screens/reports_screen.dart';
import 'package:fms_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tAccount: {"name": "Sample name", "kind": "Bank", "opening": "100", "balance": "100", "minBalance": "100"},
    tTxn: {"txnDate": "2026-11-25", "kind": "Expenditure", "head": "Sample head", "amount": "100", "payee": "Sample payee", "note": "Sample note"},
    tBudget: {"fy": "Sample financial year", "department": "Sample department", "head": "Sample head", "planned": "100", "revised": "100", "forecast": "100", "actual": "100", "variance": "100"},
    tSpend: {"spendDate": "2026-12-05", "description": "Sample description", "amount": "100", "payee": "Sample payee"},
    tCashplan: {"planDate": "2026-11-25", "kind": "Expected receipt", "party": "Sample party", "amount": "100", "status": "Planned"},
    tPayreq: {"payee": "Sample payee", "reqDate": "2026-11-25", "amount": "100", "purpose": "Sample purpose", "account": "Sample pay from", "status": "Requested", "approver1": "Sample approver1", "approver2": "Sample approver2"},
    tLoan: {"lender": "Sample lender", "amount": "100", "outstanding": "100", "emi": "100", "dueDate": "2026-12-05", "rate": "2", "status": "Active"},
    tAsset: {"name": "Sample name", "kind": "Fixed asset", "purchaseDate": "2026-11-25", "cost": "100", "depPct": "2", "depreciation": "100", "bookValue": "100"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });
  test('account: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tAccount]!);
    final d = await accountBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('txn: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tTxn]!);
    final d = await txnBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('budget: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tBudget]!);
    final d = await budgetBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('spend: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tSpend]!);
    final d = await spendBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('asset: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tAsset]!);
    final d = await assetBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
}

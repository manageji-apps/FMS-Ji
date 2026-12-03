import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Funds and accounts', 'Overdue funds and accounts', 'Income and expenditure', 'Income and expenditure by kind', 'Income and expenditure by head', 'Annual budgets and forecasts', 'Annual budgets and forecasts by department', 'Overdue annual budgets and forecasts', 'Actual spending', 'Cash flow plan', 'Cash flow plan by status', 'Cash flow plan by kind', 'Overdue cash flow plan', 'Payment approvals', 'Payment approvals by status', 'Overdue payment approvals', 'Loans and liabilities'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Funds and accounts':
      final rows = [for (final x in await Store.sorted(tAccount)) if (true) [x.s('name'), x.s('kind'), x.s('opening'), x.s('balance'), x.s('minBalance')]];
      return ReportTable(name, ['Name', 'Kind', 'Opening', 'Balance', 'Minimum balance'], rows, notes: []);
    case 'Overdue funds and accounts':
      final rows = [for (final x in await Store.sorted(tAccount)) if ((accountAlert(x) == 3)) [x.s('name'), x.s('kind'), x.s('opening'), x.s('balance'), x.s('minBalance')]];
      return ReportTable(name, ['Name', 'Kind', 'Opening', 'Balance', 'Minimum balance'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Income and expenditure':
      final rows = [for (final x in await Store.sorted(tTxn)) if (r.has(x.s('txnDate'))) [x.s('accountName'), d(x, 'txnDate'), x.s('kind'), x.s('head'), x.s('amount'), x.s('payee')]];
      return ReportTable(name, ['Fund / account', 'Txn date', 'Kind', 'Head', 'Amount', 'Payee'], rows, notes: []);
    case 'Income and expenditure by kind':
      final rs = [for (final x in await Store.list(tTxn)) if (r.has(x.s('txnDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('kind').isEmpty ? '(none)' : x.s('kind'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('amount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Kind', 'Count', 'Amount'], rows, notes: [r.label]);
    case 'Income and expenditure by head':
      final rs = [for (final x in await Store.list(tTxn)) if (r.has(x.s('txnDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('head').isEmpty ? '(none)' : x.s('head'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('amount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Head', 'Count', 'Amount'], rows, notes: [r.label]);
    case 'Annual budgets and forecasts':
      final rows = [for (final x in await Store.sorted(tBudget)) if (true) [x.s('fy'), x.s('department'), x.s('head'), x.s('planned'), x.s('revised'), x.s('forecast')]];
      return ReportTable(name, ['Financial year', 'Department', 'Head', 'Planned', 'Revised', 'Forecast'], rows, notes: []);
    case 'Annual budgets and forecasts by department':
      final rs = [for (final x in await Store.list(tBudget)) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('department').isEmpty ? '(none)' : x.s('department'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('planned')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Department', 'Count', 'Planned'], rows, notes: [r.label]);
    case 'Overdue annual budgets and forecasts':
      final rows = [for (final x in await Store.sorted(tBudget)) if ((budgetAlert(x) == 3)) [x.s('fy'), x.s('department'), x.s('head'), x.s('planned'), x.s('revised'), x.s('forecast')]];
      return ReportTable(name, ['Financial year', 'Department', 'Head', 'Planned', 'Revised', 'Forecast'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Actual spending':
      final rows = [for (final x in await Store.sorted(tSpend)) if (r.has(x.s('spendDate'))) [x.s('budgetName'), d(x, 'spendDate'), x.s('description'), x.s('amount'), x.s('payee')]];
      return ReportTable(name, ['Budget', 'Spend date', 'Description', 'Amount', 'Payee'], rows, notes: []);
    case 'Cash flow plan':
      final rows = [for (final x in await Store.sorted(tCashplan)) if (r.has(x.s('planDate'))) [d(x, 'planDate'), x.s('kind'), x.s('party'), x.s('amount'), x.s('status')]];
      return ReportTable(name, ['Plan date', 'Kind', 'Party', 'Amount', 'Status'], rows, notes: []);
    case 'Cash flow plan by status':
      final rs = [for (final x in await Store.list(tCashplan)) if (r.has(x.s('planDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Cash flow plan by kind':
      final rs = [for (final x in await Store.list(tCashplan)) if (r.has(x.s('planDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('kind').isEmpty ? '(none)' : x.s('kind'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('amount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Kind', 'Count', 'Amount'], rows, notes: [r.label]);
    case 'Overdue cash flow plan':
      final rows = [for (final x in await Store.sorted(tCashplan)) if (r.has(x.s('planDate')) && (cashplanAlert(x) == 3)) [d(x, 'planDate'), x.s('kind'), x.s('party'), x.s('amount'), x.s('status')]];
      return ReportTable(name, ['Plan date', 'Kind', 'Party', 'Amount', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Payment approvals':
      final rows = [for (final x in await Store.sorted(tPayreq)) if (r.has(x.s('reqDate'))) [x.s('no'), x.s('payee'), d(x, 'reqDate'), x.s('amount'), x.s('purpose'), x.s('account'), x.s('status')]];
      return ReportTable(name, ['No', 'Payee', 'Req date', 'Amount', 'Purpose', 'Pay from', 'Status'], rows, notes: []);
    case 'Payment approvals by status':
      final rs = [for (final x in await Store.list(tPayreq)) if (r.has(x.s('reqDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue payment approvals':
      final rows = [for (final x in await Store.sorted(tPayreq)) if (r.has(x.s('reqDate')) && (payreqAlert(x) == 3)) [x.s('no'), x.s('payee'), d(x, 'reqDate'), x.s('amount'), x.s('purpose'), x.s('account'), x.s('status')]];
      return ReportTable(name, ['No', 'Payee', 'Req date', 'Amount', 'Purpose', 'Pay from', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Loans and liabilities':
      final rows = [for (final x in await Store.sorted(tLoan)) if (r.has(x.s('dueDate'))) [x.s('lender'), x.s('amount'), x.s('outstanding'), x.s('emi'), d(x, 'dueDate'), x.s('rate')]];
      return ReportTable(name, ['Lender', 'Amount', 'Outstanding', 'Instalment', 'Due date', 'Interest %'], rows, notes: []);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}

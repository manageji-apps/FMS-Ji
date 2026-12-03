import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tAccount = 'account';
const tTxn = 'txn';
const tBudget = 'budget';
const tSpend = 'spend';
const tCashplan = 'cashplan';
const tPayreq = 'payreq';
const tLoan = 'loan';
const tAsset = 'asset';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tAccount, tTxn, tBudget, tSpend, tCashplan, tPayreq, tLoan, tAsset, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tAccount, tBudget, tCashplan, tPayreq, tLoan, tAsset};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const accountKind = ['Bank', 'Cash', 'Fund', 'Cost centre'];
const txnKind = ['Income', 'Expenditure', 'Transfer in', 'Transfer out'];
const cashplanKind = ['Expected receipt', 'Expected payment'];
const cashplanStatus = ['Planned', 'Done', 'Missed'];
const payreqStatus = ['Requested', 'First approved', 'Approved', 'Rejected', 'Paid'];
const loanStatus = ['Active', 'Closed'];
const assetKind = ['Fixed asset', 'Investment'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specAccount = Spec(
  type: tAccount, title: 'Fund / account', plural: 'Funds and accounts', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('kind', 'Kind', FT.choice, opts: accountKind, def: 'Bank'),
    Fld('opening', 'Opening', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('minBalance', 'Minimum balance', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), (r.s('balance').isEmpty ? '' : money(num_(r, 'balance')))]),
  alert: (r) => accountAlert(r),
  beforeSave: accountBefore,
  children: [ChildDef(tTxn, 'accountId', 'Income and expenditure')],
);

final specTxn = Spec(
  type: tTxn, title: 'Income / expenditure', plural: 'Income and expenditure', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('accountId', 'Fund / account', FT.ref, ref: tAccount, req: true),
    Fld('txnDate', 'Txn date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: txnKind, def: 'Expenditure'),
    Fld('head', 'Head', FT.text, req: true),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('payee', 'Payee', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('head'), r.s('payee')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('txnDate')), r.s('kind'), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  dateKey: 'txnDate',
  descending: true,
  beforeSave: txnBefore,
  afterSave: txnAfter,
);

final specBudget = Spec(
  type: tBudget, title: 'Budget', plural: 'Annual budgets and forecasts', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('fy', 'Financial year', FT.text, req: true),
    Fld('department', 'Department', FT.text, req: true),
    Fld('head', 'Head', FT.text, req: true),
    Fld('planned', 'Planned', FT.money),
    Fld('revised', 'Revised', FT.money),
    Fld('forecast', 'Forecast', FT.money),
    Fld('actual', 'Actual', FT.money),
    Fld('variance', 'Variance', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('department'), r.s('head')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('fy'), (r.s('planned').isEmpty ? '' : money(num_(r, 'planned'))), (r.s('actual').isEmpty ? '' : money(num_(r, 'actual')))]),
  alert: (r) => budgetAlert(r),
  beforeSave: budgetBefore,
  children: [ChildDef(tSpend, 'budgetId', 'Actual spending')],
);

final specSpend = Spec(
  type: tSpend, title: 'Actual spending', plural: 'Actual spending', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('budgetId', 'Budget', FT.ref, ref: tBudget, req: true),
    Fld('spendDate', 'Spend date', FT.date, req: true),
    Fld('description', 'Description', FT.text),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('payee', 'Payee', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('budgetName'), r.s('description')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('spendDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  dateKey: 'spendDate',
  descending: true,
  beforeSave: spendBefore,
  afterSave: spendAfter,
);

final specCashplan = Spec(
  type: tCashplan, title: 'Cash flow plan', plural: 'Cash flow plan', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('planDate', 'Plan date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: cashplanKind, def: 'Expected receipt'),
    Fld('party', 'Party', FT.text),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('status', 'Status', FT.choice, opts: cashplanStatus, def: 'Planned'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('kind'), r.s('party')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('planDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('status')]),
  statusKey: 'status',
  dateKey: 'planDate',
  descending: true,
  alert: (r) => cashplanAlert(r),
  actions: [
      RecAction('Done', Icons.task_alt, (r) => r.s('status') == 'Planned' || r.s('status') == 'Missed', (r) => {'status': 'Done'}, roles: {'org_admin', 'cfo', 'officer'}, ),
      RecAction('Missed', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Planned', (r) => {'status': 'Missed'}, roles: {'org_admin', 'cfo', 'officer'}, ),
    ],
);

final specPayreq = Spec(
  type: tPayreq, title: 'Payment request', plural: 'Payment approvals', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('payee', 'Payee', FT.text, req: true),
    Fld('reqDate', 'Req date', FT.date, req: true),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('purpose', 'Purpose', FT.text),
    Fld('account', 'Pay from', FT.text),
    Fld('status', 'Status', FT.choice, opts: payreqStatus, def: 'Requested'),
    Fld('approver1', 'Approver1', FT.text),
    Fld('approver2', 'Approver2', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('payee')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('reqDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'PAY',
  dateKey: 'reqDate',
  descending: true,
  alert: (r) => payreqAlert(r),
  actions: [
      RecAction('First approval', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Requested', (r) => {'status': 'First approved', 'approver1': AppState.instance.userName}, roles: {'org_admin', 'cfo', 'depthead'}, ),
      RecAction('Final approval', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'First approved', (r) => {'status': 'Approved', 'approver2': AppState.instance.userName}, roles: {'org_admin', 'cfo'}, confirm: 'Approve this payment? A second person must approve it.', ),
      RecAction('Reject', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Requested' || r.s('status') == 'First approved', (r) => {'status': 'Rejected'}, roles: {'org_admin', 'cfo'}, ),
      RecAction('Mark paid', Icons.payments_rounded, (r) => r.s('status') == 'Approved', (r) => {'status': 'Paid'}, roles: {'org_admin', 'cfo', 'officer'}, ),
    ],
);

final specLoan = Spec(
  type: tLoan, title: 'Loan / liability', plural: 'Loans and liabilities', icon: Icons.build_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('lender', 'Lender', FT.text, req: true),
    Fld('amount', 'Amount', FT.money),
    Fld('outstanding', 'Outstanding', FT.money),
    Fld('emi', 'Instalment', FT.money),
    Fld('dueDate', 'Due date', FT.date),
    Fld('rate', 'Interest %', FT.number),
    Fld('status', 'Status', FT.choice, opts: loanStatus, def: 'Active'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('lender')]),
  subtitleOf: (r) => _joinNonEmpty([(r.s('outstanding').isEmpty ? '' : money(num_(r, 'outstanding'))), fmtDate(r.s('dueDate')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'dueDate',
  descending: true,
  alert: (r) => loanAlert(r),
);

final specAsset = Spec(
  type: tAsset, title: 'Asset / investment', plural: 'Assets and investments', icon: Icons.folder_rounded, color: const Color(0xFF6B7A90),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('kind', 'Kind', FT.choice, opts: assetKind, def: 'Fixed asset'),
    Fld('purchaseDate', 'Purchase date', FT.date),
    Fld('cost', 'Cost', FT.money),
    Fld('depPct', 'Depreciation % per year', FT.number),
    Fld('depreciation', 'Depreciation', FT.money),
    Fld('bookValue', 'Book value', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), (r.s('cost').isEmpty ? '' : money(num_(r, 'cost'))), (r.s('bookValue').isEmpty ? '' : money(num_(r, 'bookValue')))]),
  dateKey: 'purchaseDate',
  descending: true,
  beforeSave: assetBefore,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tAccount: specAccount,
  tTxn: specTxn,
  tBudget: specBudget,
  tSpend: specSpend,
  tCashplan: specCashplan,
  tPayreq: specPayreq,
  tLoan: specLoan,
  tAsset: specAsset,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tPayreq && f.key == 'status' && !Perms.hasAny({'org_admin', 'cfo'})) return [for (final o in f.opts) if (o != 'Approved') o];
  if (spec.type == tPayreq && f.key == 'status' && !Perms.hasAny({'org_admin', 'cfo', 'officer'})) return [for (final o in f.opts) if (o != 'Paid') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int accountAlert(Rec r) => num_(r, 'minBalance') > 0 && num_(r, 'balance') < num_(r, 'minBalance') ? 3 : (num_(r, 'minBalance') > 0 && num_(r, 'balance') < num_(r, 'minBalance') * 1.2 ? 2 : 1);

Future<Map<String, dynamic>?> accountBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tAccount)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<Map<String, dynamic>?> txnBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

Future<void> txnAfter(Rec rec) async {
  final pid = rec.s('accountId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tTxn)) {
        if (c.s('accountId') != pid) continue;
        sum += _nv(c.data['amount']) * ({'Expenditure', 'Transfer out'}.contains('${c.data['kind'] ?? ''}') ? -1 : 1);
      }
      final nd = <String, dynamic>{...p.data, 'balance': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await accountBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tAccount, id: p.id, data: nd2, audit: false);
    }
  }
}

int budgetAlert(Rec r) => num_(r, 'planned') <= 0 ? 0 : (num_(r, 'actual') > num_(r, 'planned') ? 3 : (num_(r, 'actual') >= num_(r, 'planned') * 0.8 ? 2 : 1));

Map<String, dynamic> _calcBudget(Map<String, dynamic> d) {
  d['variance'] = double.parse((_nv(d['actual'])-_nv(d['planned'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> budgetBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['fy'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tBudget)).any((x) => x.s('fy').toLowerCase() == '${d['fy'] ?? ''}'.toLowerCase() && x.s('department').toLowerCase() == '${d['department'] ?? ''}'.toLowerCase() && x.s('head').toLowerCase() == '${d['head'] ?? ''}'.toLowerCase())) {
      _say('This fy + department + head already exists.');
      return null;
    }
  }
  _calcBudget(d);
  return d;
}

Future<Map<String, dynamic>?> spendBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

Future<void> spendAfter(Rec rec) async {
  final pid = rec.s('budgetId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tSpend)) {
        if (c.s('budgetId') != pid) continue;
        sum += _nv(c.data['amount']) * 1;
      }
      final nd = <String, dynamic>{...p.data, 'actual': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await budgetBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tBudget, id: p.id, data: nd2, audit: false);
    }
  }
}

int cashplanAlert(Rec r) {
  if ({'Done'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('planDate'), 5);
}

int payreqAlert(Rec r) {
  if ({'Paid', 'Rejected'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('reqDate'), 3);
}

int loanAlert(Rec r) {
  if ({'Closed'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('dueDate'), 7);
}

Map<String, dynamic> _calcAsset(Map<String, dynamic> d) {
  d['bookValue'] = double.parse((_nv(d['cost'])-_nv(d['depreciation'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> assetBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tAsset)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  _calcAsset(d);
  return d;
}
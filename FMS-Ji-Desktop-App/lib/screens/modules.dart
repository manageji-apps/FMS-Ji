import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Funds and accounts', const Color(0xFF2F6AE0), () => Perms.canRead(tAccount), () => EntityListScreen(spec: specAccount)),
      Module(Icons.receipt_long_rounded, 'Income and expenditure', const Color(0xFF2EA66B), () => Perms.canRead(tTxn), () => EntityListScreen(spec: specTxn, prefill: {'txnDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Annual budgets and forecasts', const Color(0xFFF08A24), () => Perms.canRead(tBudget), () => EntityListScreen(spec: specBudget)),
      Module(Icons.event_note_rounded, 'Actual spending', const Color(0xFF8B6CF0), () => Perms.canRead(tSpend), () => EntityListScreen(spec: specSpend, prefill: {'spendDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Cash flow plan', const Color(0xFFE5484D), () => Perms.canRead(tCashplan), () => EntityListScreen(spec: specCashplan, prefill: {'planDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Payment approvals', const Color(0xFF0EA5C6), () => Perms.canRead(tPayreq), () => EntityListScreen(spec: specPayreq, prefill: {'reqDate': dateStr(today())})),
      Module(Icons.build_rounded, 'Loans and liabilities', const Color(0xFFF0668F), () => Perms.canRead(tLoan), () => EntityListScreen(spec: specLoan)),
      Module(Icons.folder_rounded, 'Assets and investments', const Color(0xFF6B7A90), () => Perms.canRead(tAsset), () => EntityListScreen(spec: specAsset)),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tAccount)) (Icons.people_alt_rounded, 'Add fund / account', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specAccount)),
      if (Perms.canWrite(tTxn)) (Icons.receipt_long_rounded, 'Add income / expenditure', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specTxn, prefill: {'txnDate': dateStr(today())})),
      if (Perms.canWrite(tBudget)) (Icons.inventory_2_rounded, 'Add budget', const Color(0xFFF08A24), () => EntityEditScreen(spec: specBudget)),
      if (Perms.canWrite(tSpend)) (Icons.event_note_rounded, 'Add actual spending', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specSpend, prefill: {'spendDate': dateStr(today())})),
      if (Perms.canWrite(tCashplan)) (Icons.assignment_rounded, 'Add cash flow plan', const Color(0xFFE5484D), () => EntityEditScreen(spec: specCashplan, prefill: {'planDate': dateStr(today())})),
      if (Perms.canWrite(tPayreq)) (Icons.payments_rounded, 'Add payment request', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specPayreq, prefill: {'reqDate': dateStr(today())})),
      if (Perms.canWrite(tLoan)) (Icons.build_rounded, 'Add loan / liability', const Color(0xFFF0668F), () => EntityEditScreen(spec: specLoan)),
      if (Perms.canWrite(tAsset)) (Icons.folder_rounded, 'Add asset / investment', const Color(0xFF6B7A90), () => EntityEditScreen(spec: specAsset)),

    ];

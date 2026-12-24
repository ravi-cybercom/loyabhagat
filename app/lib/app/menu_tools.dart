import 'package:material_ui/material_ui.dart';

import '../core/auth/permissions.dart';
import '../l10n/generated/app_localizations.dart';

/// A tool from the Menu tab, listed directly in the side menu on wide
/// screens. test/app/wide_layout_test.dart checks that this list and the Menu
/// tab offer the same tools.
class MenuTool {
  const MenuTool(this.path, this.icon, this.label, this.anyOf);

  final String path;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;
  final List<String> anyOf;
}

final List<MenuTool> _allTools = [
  MenuTool(
    '/menu/registrations',
    Icons.how_to_reg_outlined,
    (l) => l.reviewRegistrationsTitle,
    const [Permission.registrationReview],
  ),
  MenuTool(
    '/menu/change-requests',
    Icons.rate_review_outlined,
    (l) => l.reviewChangesTitle,
    const [Permission.changeRequestReview],
  ),
  MenuTool('/menu/import', Icons.upload_file, (l) => l.impMenu, const [
    Permission.importRun,
  ]),
  MenuTool(
    '/menu/users',
    Icons.manage_accounts_outlined,
    (l) => l.usersTitle,
    const [Permission.userManage],
  ),
  MenuTool(
    '/menu/roles',
    Icons.admin_panel_settings_outlined,
    (l) => l.rolesTitle,
    const [Permission.roleManage],
  ),
  MenuTool('/menu/geography', Icons.public, (l) => l.geoTitle, const [
    Permission.geographyManage,
  ]),
  MenuTool(
    '/menu/branches',
    Icons.account_tree_outlined,
    (l) => l.branchesTitle,
    const [Permission.branchManage],
  ),
  MenuTool(
    '/menu/categories',
    Icons.label_outline,
    (l) => l.categoriesTitle,
    const [Permission.categoryRead, Permission.categoryManage],
  ),
  MenuTool('/menu/sants', Icons.self_improvement, (l) => l.santsTitle, const [
    Permission.santManage,
  ]),
  MenuTool(
    '/menu/seva',
    Icons.volunteer_activism_outlined,
    (l) => l.sevaTypesTitle,
    const [Permission.sevaManage],
  ),
  MenuTool(
    '/menu/relationships',
    Icons.diversity_3_outlined,
    (l) => l.relationshipTypesTitle,
    const [Permission.relationshipTypeManage],
  ),
  MenuTool('/menu/activity', Icons.history, (l) => l.auditTitle, const [
    Permission.auditRead,
  ]),
  MenuTool('/menu/settings', Icons.settings_outlined, (l) => l.setTitle, const [
    Permission.settingsManage,
  ]),
  MenuTool(
    '/menu/deletion-requests',
    Icons.person_remove_outlined,
    (l) => l.delQueueTitle,
    const [Permission.devoteeErase],
  ),
];

/// The tools this user may open.
List<MenuTool> menuToolsFor(PermissionSet permissions) => [
  for (final t in _allTools)
    if (permissions.hasAny(t.anyOf)) t,
];

import 'package:material_ui/material_ui.dart';

import '../core/auth/permissions.dart';
import '../l10n/generated/app_localizations.dart';

/// The parts of the menu, in order.
enum ToolGroup {
  review,
  lists,
  admin;

  String label(AppLocalizations l) => switch (this) {
    review => l.menuGroupReview,
    lists => l.menuGroupLists,
    admin => l.menuGroupAdmin,
  };
}

/// A tool from the Menu tab, listed directly in the side menu on wide
/// screens. test/app/wide_layout_test.dart checks that this list and the Menu
/// tab offer the same tools.
class MenuTool {
  const MenuTool(this.group, this.path, this.icon, this.label, this.anyOf);

  final ToolGroup group;

  final String path;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;
  final List<String> anyOf;
}

final List<MenuTool> _allTools = [
  MenuTool(
    ToolGroup.review,
    '/menu/registrations',
    Icons.how_to_reg_outlined,
    (l) => l.reviewRegistrationsTitle,
    const [Permission.registrationReview],
  ),
  MenuTool(
    ToolGroup.review,
    '/menu/change-requests',
    Icons.rate_review_outlined,
    (l) => l.reviewChangesTitle,
    const [Permission.changeRequestReview],
  ),
  MenuTool(
    ToolGroup.admin,
    '/menu/import',
    Icons.upload_file,
    (l) => l.impMenu,
    const [Permission.importRun],
  ),
  MenuTool(
    ToolGroup.admin,
    '/menu/users',
    Icons.manage_accounts_outlined,
    (l) => l.usersTitle,
    const [Permission.userManage],
  ),
  MenuTool(
    ToolGroup.admin,
    '/menu/roles',
    Icons.admin_panel_settings_outlined,
    (l) => l.rolesTitle,
    const [Permission.roleManage],
  ),
  MenuTool(
    ToolGroup.lists,
    '/menu/geography',
    Icons.public,
    (l) => l.geoTitle,
    const [Permission.geographyManage],
  ),
  MenuTool(
    ToolGroup.lists,
    '/menu/branches',
    Icons.account_tree_outlined,
    (l) => l.branchesTitle,
    const [Permission.branchManage],
  ),
  MenuTool(
    ToolGroup.lists,
    '/menu/categories',
    Icons.label_outline,
    (l) => l.categoriesTitle,
    const [Permission.categoryRead, Permission.categoryManage],
  ),
  MenuTool(
    ToolGroup.lists,
    '/menu/sants',
    Icons.self_improvement,
    (l) => l.santsTitle,
    const [Permission.santManage],
  ),
  MenuTool(
    ToolGroup.lists,
    '/menu/seva',
    Icons.volunteer_activism_outlined,
    (l) => l.sevaTypesTitle,
    const [Permission.sevaManage],
  ),
  MenuTool(
    ToolGroup.lists,
    '/menu/relationships',
    Icons.diversity_3_outlined,
    (l) => l.relationshipTypesTitle,
    const [Permission.relationshipTypeManage],
  ),
  MenuTool(
    ToolGroup.admin,
    '/menu/activity',
    Icons.history,
    (l) => l.auditTitle,
    const [Permission.auditRead],
  ),
  MenuTool(
    ToolGroup.admin,
    '/menu/settings',
    Icons.settings_outlined,
    (l) => l.setTitle,
    const [Permission.settingsManage],
  ),
  MenuTool(
    ToolGroup.review,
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

/// Whether [path] is a page the side menu opens directly.
bool isToolPath(String path) =>
    path == '/menu' || _allTools.any((t) => t.path == path);

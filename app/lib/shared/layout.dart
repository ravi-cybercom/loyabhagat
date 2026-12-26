import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/menu_tools.dart';
import '../app/theme.dart';

/// From this width the app is laid out for a computer: a side menu instead
/// of bottom tabs, and pages in columns.
const wideLayoutWidth = 960.0;

bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= wideLayoutWidth;

/// How wide a page's content may grow on a computer screen.
abstract final class PageSize {
  /// Lists, the dashboard and records.
  static const wide = 1360.0;

  /// Forms and pages of text.
  static const form = 1080.0;

  /// One short form, such as a password.
  static const narrow = 560.0;
}

/// The main thing to do on a page: a floating button on a phone, a button
/// beside the title on a computer.
class PageAction {
  const PageAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.key,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
}

/// A page with a title. On a phone it is a plain [Scaffold]; on a computer
/// the title is large, the actions sit beside it, and the content keeps to
/// [maxWidth].
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.title,
    required this.body,
    this.actions = const [],
    this.action,
    this.bottomBar,
    this.maxWidth = PageSize.wide,
    this.flush = false,
    super.key,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final PageAction? action;
  final Widget? bottomBar;
  final double maxWidth;

  /// The body reaches the edges of the window, as a map does.
  final bool flush;

  /// Extra room at the sides on a computer. Content already keeps 16 from
  /// the edge, which makes 32.
  static const _side = 16.0;

  /// Whether the page is reached from the side menu, so it needs no way
  /// back.
  static bool _isTopLevel(BuildContext context) {
    if (ModalRoute.of(context)?.settings is! Page) return false;
    final path = GoRouterState.of(context).matchedLocation;
    return isToolPath(path);
  }

  @override
  Widget build(BuildContext context) {
    final a = action;
    if (!isWide(context)) {
      return Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        floatingActionButton: a == null
            ? null
            : FloatingActionButton.extended(
                key: a.key,
                onPressed: a.onPressed,
                icon: Icon(a.icon),
                label: Text(a.label),
              ),
        bottomNavigationBar: bottomBar,
        body: body,
      );
    }
    final back = Navigator.of(context).canPop() && !_isTopLevel(context);
    Widget fit(Widget child, {double side = _side}) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: child,
        ),
      ),
    );
    final bar = bottomBar;
    return Scaffold(
      bottomNavigationBar: bar == null
          ? null
          : Material(
              color: AppColors.of(context).card,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [const Divider(), fit(bar)],
              ),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fit(
            side: 32,
            Padding(
              padding: EdgeInsets.only(top: 24, bottom: flush ? 16 : 12),
              child: Row(
                children: [
                  if (back) ...[
                    BackButton(
                      style: IconButton.styleFrom(
                        side: BorderSide(
                          color: AppColors.of(context).hairlineStrong,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                  ),
                  for (final w in actions) ...[const SizedBox(width: 8), w],
                  if (a != null) ...[
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      key: a.key,
                      onPressed: a.onPressed,
                      icon: Icon(a.icon, size: 20),
                      label: Text(a.label),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(child: flush ? body : fit(body)),
        ],
      ),
    );
  }
}

/// A surface that answers the mouse: it lifts and its edge takes the accent.
/// It changes only its paint, so nothing around it moves.
class HoverCard extends StatefulWidget {
  const HoverCard({
    required this.child,
    this.onTap,
    this.reacts = false,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// Answers the mouse without [onTap], for a [child] with its own tap.
  final bool reacts;

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final radius = BorderRadius.circular(AppRadius.card);
    final lit = _over && (widget.reacts || widget.onTap != null);
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: radius,
          border: Border.all(
            color: lit ? c.accent.withValues(alpha: 0.55) : c.hairline,
          ),
          boxShadow: [
            BoxShadow(
              color: c.shadow.withValues(alpha: lit ? 0.12 : 0),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: widget.onTap, child: widget.child),
        ),
      ),
    );
  }
}

/// A list of tiles: one under the other on a phone, a grid of cards on a
/// computer.
class TileList extends StatelessWidget {
  const TileList({
    required this.children,
    this.minTileWidth = 320,
    this.top = 8,
    super.key,
  });

  final List<Widget> children;
  final double minTileWidth;
  final double top;

  static const _gap = 16.0;

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) {
      return ListView(
        padding: EdgeInsets.only(top: top, bottom: 96),
        children: children,
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - AppSpace.page * 2;
        final columns = math.max(
          1,
          ((width + _gap) / (minTileWidth + _gap)).floor(),
        );
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            4,
            AppSpace.page,
            32,
          ),
          itemCount: (children.length / columns).ceil(),
          itemBuilder: (context, row) => Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: _EqualRow(
              columns: columns,
              gap: _gap,
              children: [
                for (
                  var i = row * columns;
                  i < math.min((row + 1) * columns, children.length);
                  i++
                )
                  HoverCard(
                    reacts: true,
                    child: UnconstrainedBox(
                      // A Column in a tile would stretch to a set height.
                      constrainedAxis: Axis.horizontal,
                      child: children[i],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Children side by side in [columns] equal columns, all as tall as the
/// tallest. IntrinsicHeight would do this, but a ListTile reports too
/// little when its text wraps, and gets cut off.
class _EqualRow extends MultiChildRenderObjectWidget {
  const _EqualRow({
    required this.columns,
    required this.gap,
    required super.children,
  });

  final int columns;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderEqualRow(columns, gap);

  @override
  void updateRenderObject(BuildContext context, _RenderEqualRow row) => row
    ..columns = columns
    ..gap = gap;
}

class _EqualRowSlot extends ContainerBoxParentData<RenderBox> {}

class _RenderEqualRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _EqualRowSlot>,
        RenderBoxContainerDefaultsMixin<RenderBox, _EqualRowSlot> {
  _RenderEqualRow(this._columns, this._gap);

  int _columns;
  set columns(int v) {
    if (v == _columns) return;
    _columns = v;
    markNeedsLayout();
  }

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _EqualRowSlot) child.parentData = _EqualRowSlot();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final one = (width - _gap * (_columns - 1)) / _columns;
    var height = 0.0;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      c.layout(BoxConstraints.tightFor(width: one), parentUsesSize: true);
      height = math.max(height, c.size.height);
    }
    var x = 0.0;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      c.layout(BoxConstraints.tight(Size(one, height)));
      (c.parentData! as _EqualRowSlot).offset = Offset(x, 0);
      x += one + _gap;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The parts of a record: one long page on a phone, two columns on a
/// computer. [aside] says which parts go in the narrow column.
class SectionColumns extends StatelessWidget {
  const SectionColumns({
    required this.children,
    this.aside = const {},
    this.header,
    this.bottom = 32,
    super.key,
  });

  final Widget? header;
  final List<Widget> children;
  final Set<int> aside;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final padding = EdgeInsets.only(bottom: bottom);
    if (!isWide(context)) {
      return ListView(padding: padding, children: [?header, ...children]);
    }
    Widget column(bool narrow) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in children.indexed)
          if (aside.contains(i) == narrow) w,
      ],
    );
    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          if (aside.isEmpty)
            column(false)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: column(false)),
                Expanded(flex: 2, child: column(true)),
              ],
            ),
        ],
      ),
    );
  }
}

/// A titled group of a form's fields.
class FormGroup {
  const FormGroup(this.title, this.children, {this.titleKey});

  final String? title;
  final Key? titleKey;
  final List<Widget> children;
}

/// A field that takes a whole row of its group on a computer.
class FullWidth extends StatelessWidget {
  const FullWidth({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A form's fields by group: under each other on a phone; on a computer each
/// group is a card with its title at the side and its fields in columns.
///
/// Every field is built even when out of sight, so none loses its state.
class FormGroups extends StatelessWidget {
  const FormGroups({required this.groups, super.key});

  final List<FormGroup> groups;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    Widget title(FormGroup g, {required bool first}) => Padding(
      // The column adds a field gap on each side; this makes the gap above a
      // new group twice the gap between its fields.
      padding: EdgeInsets.only(
        top: wide
            ? AppSpace.lg
            : first
            ? 0
            : AppSpace.section - AppSpace.field,
      ),
      child: Semantics(
        header: true,
        child: Text(
          g.title!,
          key: g.titleKey,
          style: AppTheme.sectionStyle(context),
        ),
      ),
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.field,
        children: [
          for (final (i, g) in groups.indexed) ...[
            if (g.title != null) title(g, first: i == 0),
            ...g.children,
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.page,
      children: [
        for (final g in groups)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (g.title != null)
                    SizedBox(width: 176, child: title(g, first: false)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.lg,
                      ),
                      child: _FieldGrid(g.children),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _FieldGrid extends StatelessWidget {
  const _FieldGrid(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = AppSpace.field;
      final columns = box.maxWidth >= 680
          ? 3
          : box.maxWidth >= 440
          ? 2
          : 1;
      final one = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final w in children)
            SizedBox(
              // The field's own key, so it keeps its state when another
              // comes or goes before it.
              key: w.key == null ? null : ValueKey(w.key),
              // A hair less than the full share, so rounding never pushes
              // the last field of a row to the next line.
              width: w is FullWidth ? box.maxWidth : one - 0.01,
              child: w,
            ),
        ],
      );
    },
  );
}

/// A bottom sheet on a phone, a panel at the right side on a computer.
Future<T?> showSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double width = 440,
}) => isWide(context)
    ? showSidePanel<T>(
        context,
        width: width,
        builder: (context) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: builder(context),
              ),
              const Positioned(top: 0, right: 12, child: CloseButton()),
            ],
          ),
        ),
      )
    : showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: builder,
      );

/// Slides a panel in from the right. What is inside is laid out as on a
/// phone.
Future<T?> showSidePanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double width = 440,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black38,
  transitionDuration: const Duration(milliseconds: 220),
  transitionBuilder: (context, animation, _, child) => SlideTransition(
    position: Tween(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
    child: child,
  ),
  pageBuilder: (context, _, _) => Align(
    alignment: Alignment.centerRight,
    child: SizedBox(
      width: width,
      height: double.infinity,
      child: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(size: Size(width, MediaQuery.sizeOf(context).height)),
        child: Material(
          key: const Key('side-panel'),
          color: AppColors.of(context).card,
          elevation: 8,
          borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(AppRadius.panel),
          ),
          clipBehavior: Clip.antiAlias,
          child: builder(context),
        ),
      ),
    ),
  ),
);

/// Puts a long list on one surface on a computer; a phone shows it as it is.
class ListPanel extends StatelessWidget {
  const ListPanel({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => isWide(context)
      ? Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            4,
            AppSpace.page,
            AppSpace.lg,
          ),
          child: Card(clipBehavior: Clip.antiAlias, child: child),
        )
      : child;
}

import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/family/family_tree.dart';
import '../../core/family/tree_layout.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/ui.dart';
import '../geography/geo_widgets.dart' show languageOf;

/// How the person is related to the root, in words. Null for the root.
String? treeRelationText(
  AppLocalizations l10n,
  FamilyTree tree,
  String id,
  String lang,
) {
  final relation = tree.relationTo(id);
  if (relation.isEmpty) return null;
  return relation
      .map((r) => r.label(lang))
      .indexed
      // "Father's brother": every word after the first is in lower case.
      .map((e) => e.$1 == 0 || lang != 'en' ? e.$2 : e.$2.toLowerCase())
      .reduce(l10n.treeRelationOf);
}

/// The family drawn as a tree that can be dragged and zoomed.
class FamilyTreeView extends StatefulWidget {
  const FamilyTreeView({
    required this.tree,
    required this.rootLabel,
    required this.onPerson,
    required this.onMissingParent,
    super.key,
  });

  final FamilyTree tree;

  /// Shown on the root's card in place of a relationship.
  final String rootLabel;
  final void Function(TreePerson person) onPerson;

  /// Adds the root's 'father' or 'mother'; null when the user may not.
  final void Function(String code)? onMissingParent;

  @override
  State<FamilyTreeView> createState() => _FamilyTreeViewState();
}

class _FamilyTreeViewState extends State<FamilyTreeView>
    with SingleTickerProviderStateMixin {
  static const _minScale = 0.15;
  static const _maxScale = 2.0;

  final _view = TransformationController();
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  )..addListener(_onMove);
  Matrix4Tween? _tween;
  TreeLayout? _layout;
  Size? _card;
  Size _viewport = Size.zero;

  @override
  void didUpdateWidget(FamilyTreeView old) {
    super.didUpdateWidget(old);
    if (!identical(old.tree, widget.tree)) {
      _layout = null;
      // The same family with a change keeps its place on the screen.
      if (old.tree.rootId != widget.tree.rootId) _viewport = Size.zero;
    }
  }

  @override
  void dispose() {
    _move.dispose();
    _view.dispose();
    super.dispose();
  }

  void _onMove() {
    final tween = _tween;
    if (tween == null) return;
    _view.value = tween.transform(Curves.easeOutCubic.transform(_move.value));
  }

  void _show(double scale, Offset center, {bool animate = true}) {
    final to = Matrix4.identity()
      ..translateByDouble(
        _viewport.width / 2 - center.dx * scale,
        _viewport.height / 2 - center.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, scale, 1);
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      _tween = Matrix4Tween(begin: _view.value, end: to);
      _move.forward(from: 0);
    } else {
      _move.stop();
      _view.value = to;
    }
  }

  double get _fitScale => math.min(
    _viewport.width / _layout!.size.width,
    _viewport.height / _layout!.size.height,
  );

  void _fit() =>
      _show(_fitScale.clamp(_minScale, 1.0), _layout!.size.center(Offset.zero));

  void _toRoot({bool animate = true}) =>
      _show(1, _layout!.cards[widget.tree.rootId]!.center, animate: animate);

  /// At first everyone, when they fit at a size that can be read; otherwise
  /// the devotee in the middle.
  void _start() {
    final fit = _fitScale;
    if (fit >= 0.7) {
      _show(
        math.min(fit, 1),
        _layout!.size.center(Offset.zero),
        animate: false,
      );
    } else {
      final root = _layout!.cards[widget.tree.rootId]!.center;
      _show(0.8, root, animate: false);
    }
  }

  void _zoom(double by) {
    final now = _view.value.getMaxScaleOnAxis();
    final centre = _view.toScene(_viewport.center(Offset.zero));
    _show((now * by).clamp(_minScale, _maxScale), centre);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final lang = languageOf(context);
    final tree = widget.tree;
    // Larger text needs larger cards.
    final grow = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      2.0,
    );
    final card = Size(188 * math.min(grow, 1.4), 96 * grow);
    if (_layout == null || _card != card) {
      _layout = layoutFamilyTree(tree, card: card);
      _card = card;
    }
    final layout = _layout!;

    return LayoutBuilder(
      builder: (context, box) {
        if (_viewport != box.biggest) {
          final first = _viewport == Size.zero;
          _viewport = box.biggest;
          if (first && !_viewport.isEmpty) {
            SchedulerBinding.instance.addPostFrameCallback((_) {
              if (mounted) _start();
            });
          }
        }
        return Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                key: const Key('tree-view'),
                transformationController: _view,
                constrained: false,
                minScale: _minScale,
                maxScale: _maxScale,
                boundaryMargin: EdgeInsets.symmetric(
                  horizontal: _viewport.width,
                  vertical: _viewport.height,
                ),
                onInteractionStart: (_) => _move.stop(),
                child: SizedBox.fromSize(
                  size: layout.size,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _LinePainter(
                            layout.lines,
                            Color.alphaBlend(
                              c.muted.withValues(alpha: 0.6),
                              c.page,
                            ),
                          ),
                        ),
                      ),
                      for (final MapEntry(key: id, value: rect)
                          in layout.cards.entries)
                        Positioned.fromRect(
                          rect: rect,
                          child: switch (tree[id]) {
                            final person? => _PersonCard(
                              key: Key('tree-person-$id'),
                              person: person,
                              isRoot: id == tree.rootId,
                              relation:
                                  treeRelationText(l10n, tree, id, lang) ??
                                  (id == tree.rootId ? widget.rootLabel : ''),
                              onTap: () => widget.onPerson(person),
                            ),
                            null => _MissingCard(
                              key: Key('tree-$id'),
                              label: tree
                                  .relation(id.split(':').last)
                                  ?.label(lang),
                              onTap: widget.onMissingParent == null
                                  ? null
                                  : () => widget.onMissingParent!(
                                      id.split(':').last,
                                    ),
                            ),
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: AppSpace.page,
              bottom: AppSpace.page,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const Key('tree-zoom-in'),
                      tooltip: l10n.treeZoomIn,
                      icon: const Icon(Icons.add),
                      onPressed: () => _zoom(1.3),
                    ),
                    IconButton(
                      key: const Key('tree-zoom-out'),
                      tooltip: l10n.treeZoomOut,
                      icon: const Icon(Icons.remove),
                      onPressed: () => _zoom(1 / 1.3),
                    ),
                    IconButton(
                      key: const Key('tree-fit'),
                      tooltip: l10n.treeFit,
                      icon: const Icon(Icons.fit_screen_outlined),
                      onPressed: _fit,
                    ),
                    IconButton(
                      key: const Key('tree-center'),
                      tooltip: l10n.treeCenter(tree.root.person.name(lang)),
                      icon: const Icon(Icons.my_location),
                      onPressed: _toRoot,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.person,
    required this.isRoot,
    required this.relation,
    required this.onTap,
    super.key,
  });

  final TreePerson person;
  final bool isRoot;
  final String relation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final lang = languageOf(context);
    final p = person.person;
    final missing = person.missingDetails.length;
    return Semantics(
      button: true,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: isRoot
              ? BorderSide(color: c.accent, width: 2)
              : BorderSide(color: c.hairlineStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                PersonAvatar(
                  name: p.name(lang),
                  deceased: p.isDeceased,
                  radius: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: Text(
                          p.name(lang),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall!.copyWith(
                            height: 18 / 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        relation,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall!.copyWith(
                          color: isRoot ? c.accentText : c.text2,
                        ),
                      ),
                      if (missing > 0)
                        Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 14,
                              color: c.warning,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                l10n.treeMissingCount(missing),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall!.copyWith(
                                  color: c.warning,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The place of a parent who is not recorded.
class _MissingCard extends StatelessWidget {
  const _MissingCard({required this.label, required this.onTap, super.key});

  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      child: CustomPaint(
        foregroundPainter: _DashedBorder(c.warning),
        child: Material(
          color: c.page,
          borderRadius: BorderRadius.circular(AppRadius.control),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    onTap == null
                        ? Icons.person_off_outlined
                        : Icons.person_add_alt,
                    color: c.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          l10n.treeNotAdded,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall!.copyWith(color: c.warning),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _dash(Canvas canvas, Path path, Paint paint) {
  for (final m in path.computeMetrics()) {
    for (var at = 0.0; at < m.length; at += 9) {
      canvas.drawPath(m.extractPath(at, math.min(at + 5, m.length)), paint);
    }
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.lines, this.color);

  final List<TreeLine> lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final line in lines) {
      final path = Path()..addPolygon(line.points, false);
      if (line.loose) {
        _dash(canvas, path, paint);
      } else {
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      !identical(old.lines, lines) || old.color != color;
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => _dash(
    canvas,
    Path()..addRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(0.75),
        const Radius.circular(AppRadius.control),
      ),
    ),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5,
  );

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

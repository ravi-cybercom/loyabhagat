// Places a family tree on a canvas: one row for each generation, couples side
// by side, children under their parents. Plain geometry, no widgets.

import 'dart:math' as math;
import 'dart:ui';

import 'family_tree.dart';

/// Id of the empty place for a parent of the root who is not recorded.
/// [code] is 'father' or 'mother'.
String missingParentId(String code) => 'missing:$code';

/// A line of the tree through these points. [loose] lines are drawn dashed:
/// how the two people meet is not recorded exactly.
class TreeLine {
  const TreeLine(this.points, {this.loose = false});

  final List<Offset> points;
  final bool loose;
}

class TreeLayout {
  const TreeLayout({
    required this.size,
    required this.cards,
    required this.lines,
  });

  final Size size;

  /// Where each person's card goes, and each missing parent's place.
  final Map<String, Rect> cards;
  final List<TreeLine> lines;
}

/// How many generations below the other person each kind of relative is.
const _down = {
  'parent': -1,
  'child': 1,
  'grandparent': -2,
  'grandchild': 2,
  'parent_in_law': -1,
  'child_in_law': 1,
};

/// People drawn next to each other: a couple, or one person alone.
class _Unit {
  _Unit(this.members, this.row);

  final List<String> members;
  final int row;
  double x = 0;
  double width = 0;

  /// Families in which a member is a child, and in which members are parents.
  final up = <(_Family, int)>[];
  final families = <_Family>[];

  /// Units linked in a way that is neither parent, child nor couple.
  final loose = <_Unit>[];
}

/// Children who hang from one line, under their parents if those are known.
class _Family {
  _Family(this.unit, this.parents);

  final _Unit unit;
  final List<String> parents;
  final children = <String>[];

  /// Children tied to this family only through a brother or sister.
  final looseChildren = <String>{};
}

const _coupleGap = 28.0;
const _unitGap = 32.0;
const _rowGap = 76.0;
const _margin = 32.0;

TreeLayout layoutFamilyTree(
  FamilyTree tree, {
  Size card = const Size(188, 96),
}) {
  final rootId = tree.rootId;
  final ids = [for (final p in tree.people) p.id];
  final gender = {for (final p in tree.people) p.id: p.person.gender};

  final parents = {for (final id in ids) id: <String>[]};
  final spouses = {for (final id in ids) id: <String>{}};
  final siblings = {for (final id in ids) id: <String>{}};
  final others = <TreeLink>[];
  for (final l in tree.links) {
    if (!gender.containsKey(l.from) || !gender.containsKey(l.to)) continue;
    switch (l.type.kind) {
      case 'parent':
        if (!parents[l.to]!.contains(l.from)) parents[l.to]!.add(l.from);
      case 'child':
        if (!parents[l.from]!.contains(l.to)) parents[l.from]!.add(l.to);
      case 'spouse':
        spouses[l.from]!.add(l.to);
        spouses[l.to]!.add(l.from);
      case 'sibling':
        siblings[l.from]!.add(l.to);
        siblings[l.to]!.add(l.from);
      default:
        others.add(l);
    }
  }

  // Places for the root's parents who are not recorded.
  final ghosts = <String>{};
  for (final code in tree.rootMissingParents) {
    final id = missingParentId(code);
    ghosts.add(id);
    ids.add(id);
    gender[id] = code == 'father' ? 'male' : 'female';
    parents[id] = [];
    spouses[id] = {};
    siblings[id] = {};
    parents[rootId]!.add(id);
  }

  final row = _rows(rootId, ids, parents, spouses, siblings, others);

  // Couples, and two parents of the same child, stand together.
  final units = <_Unit>[];
  final unitOf = <String, _Unit>{};
  final partners = {
    for (final id in ids)
      id: [
        for (final s in spouses[id]!)
          if (row[s] == row[id]) s,
      ],
  };
  for (final list in parents.values) {
    if (list.length < 2) continue;
    final a = list[0], b = list[1];
    if (row[a] == row[b] &&
        !partners[a]!.contains(b) &&
        partners[a]!.length < 2 &&
        partners[b]!.length < 2) {
      partners[a]!.add(b);
      partners[b]!.add(a);
    }
  }
  for (final id in ids) {
    if (unitOf.containsKey(id)) continue;
    // From one end of the chain, so neighbours are partners.
    var start = id, before = <String>{};
    for (;;) {
      before.add(start);
      final next = partners[start]!.where((p) => !before.contains(p));
      if (next.isEmpty) break;
      start = next.first;
    }
    before = {};
    final chain = <String>[];
    String? at = start;
    while (at != null) {
      chain.add(at);
      before.add(at);
      at = partners[at]!
          .where((p) => !before.contains(p) && !unitOf.containsKey(p))
          .firstOrNull;
    }
    // Husband on the left.
    if (gender[chain.first] == 'female' && gender[chain.last] == 'male') {
      chain.setAll(0, chain.reversed.toList());
    }
    final unit = _Unit(chain, row[id]!)
      ..width = chain.length * card.width + (chain.length - 1) * _coupleGap;
    units.add(unit);
    for (final m in chain) {
      unitOf[m] = unit;
    }
  }

  // Families: children by their recorded parents.
  final families = <_Family>[];
  final familyOf = <String, _Family>{};
  void addChild(_Family f, String child) {
    f.children.add(child);
    familyOf[child] = f;
    unitOf[child]!.up.add((f, unitOf[child]!.members.indexOf(child)));
  }

  for (final id in ids) {
    if (parents[id]!.isEmpty) continue;
    final unit = unitOf[parents[id]!.first]!;
    final own = [
      for (final m in unit.members)
        if (parents[id]!.contains(m)) m,
    ];
    final real = own.where((m) => !ghosts.contains(m)).toSet();
    var f = unit.families
        .where(
          (f) =>
              f.parents.where((m) => !ghosts.contains(m)).toSet().length ==
                  real.length &&
              f.parents.toSet().containsAll(real),
        )
        .firstOrNull;
    if (f == null) {
      f = _Family(unit, own);
      unit.families.add(f);
      families.add(f);
    } else if (own.length > f.parents.length) {
      f.parents
        ..clear()
        ..addAll(own);
    }
    addChild(f, id);
  }

  // Brothers and sisters without parents: under a sibling's parents if those
  // are known, else on a line of their own.
  final seen = <String>{};
  for (final id in ids) {
    if (familyOf.containsKey(id) || siblings[id]!.isEmpty || !seen.add(id)) {
      continue;
    }
    final group = [id];
    _Family? f;
    for (var i = 0; i < group.length; i++) {
      for (final s in siblings[group[i]]!) {
        if (row[s] != row[id]) continue;
        if (familyOf[s] case final known?) {
          f ??= known;
        } else if (seen.add(s)) {
          group.add(s);
        }
      }
    }
    if (f == null) {
      if (group.length < 2) continue;
      final top = _Unit(const [], row[id]! - 1);
      f = _Family(top, const []);
      top.families.add(f);
      units.add(top);
      families.add(f);
    } else {
      f.looseChildren.addAll(group);
    }
    for (final child in group) {
      addChild(f, child);
    }
  }

  // Other links are shown only between people the tree does not join yet.
  final joined = <_Unit, _Unit>{};
  _Unit top(_Unit u) {
    var at = u;
    while (joined[at] != null) {
      at = joined[at]!;
    }
    return at;
  }

  void join(_Unit a, _Unit b) {
    final x = top(a), y = top(b);
    if (!identical(x, y)) joined[x] = y;
  }

  for (final f in families) {
    for (final c in f.children) {
      join(f.unit, unitOf[c]!);
    }
  }
  final extra = <(String, String)>[];
  void addLoose(String a, String b) {
    final u = unitOf[a]!, v = unitOf[b]!;
    if (identical(top(u), top(v))) return;
    join(u, v);
    u.loose.add(v);
    v.loose.add(u);
    extra.add((a, b));
  }

  // A second set of parents, a couple in different rows or a half brother can
  // be left over from the steps above.
  for (final id in ids) {
    for (final p in [...parents[id]!, ...spouses[id]!, ...siblings[id]!]) {
      addLoose(id, p);
    }
  }
  for (final l in others) {
    addLoose(l.from, l.to);
  }

  final rows = _place(rootId, units, unitOf, families, card.width);

  // Coordinates.
  double left = double.infinity;
  var firstRow = 1 << 20;
  for (final r in rows.entries) {
    for (final u in r.value) {
      if (u.members.isEmpty) continue;
      left = math.min(left, u.x);
      firstRow = math.min(firstRow, r.key);
    }
  }
  double rowTop(int r) => _margin + (r - firstRow) * (card.height + _rowGap);
  final cards = <String, Rect>{};
  for (final u in units) {
    u.x += _margin - left;
    for (var i = 0; i < u.members.length; i++) {
      cards[u.members[i]] =
          Offset(u.x + i * (card.width + _coupleGap), rowTop(u.row)) & card;
    }
  }

  final lines = <TreeLine>[];
  for (final u in units) {
    for (var i = 0; i + 1 < u.members.length; i++) {
      final a = cards[u.members[i]]!, b = cards[u.members[i + 1]]!;
      lines.add(TreeLine([a.centerRight, b.centerLeft]));
    }
  }

  // Families whose lines would run over each other get their own height.
  final byRow = <int, List<_Family>>{};
  for (final f in families) {
    byRow.putIfAbsent(f.unit.row, () => []).add(f);
  }
  var bottom = 0.0;
  for (final MapEntry(key: r, value: list) in byRow.entries) {
    double from(_Family f) => _anchor(f, card.width);
    (double, double) span(_Family f) {
      final xs = [
        if (f.parents.isNotEmpty) from(f),
        for (final c in f.children) cards[c]!.center.dx,
      ];
      return (xs.reduce(math.min), xs.reduce(math.max));
    }

    list.sort((a, b) => span(a).$1.compareTo(span(b).$1));
    final laneEnds = <double>[];
    final lane = <_Family, int>{};
    for (final f in list) {
      final (start, end) = span(f);
      var i = laneEnds.indexWhere((e) => e + 12 < start);
      if (i < 0) {
        i = laneEnds.length;
        laneEnds.add(end);
      }
      laneEnds[i] = end;
      lane[f] = i;
    }
    final step = math.min(12.0, (_rowGap - 32) / laneEnds.length);
    final base = rowTop(r) + card.height;
    for (final f in list) {
      final y =
          base +
          _rowGap / 2 -
          (laneEnds.length - 1) * step / 2 +
          lane[f]! * step;
      if (f.parents.isNotEmpty) {
        final x = from(f);
        // Between a couple the line starts at the one joining them.
        final gap = f.parents.length == 2 && _areNeighbours(f);
        final y0 = gap ? base - card.height / 2 : base;
        lines.add(TreeLine([Offset(x, y0), Offset(x, y)]));
      }
      final firm = [
        if (f.parents.isNotEmpty) from(f),
        for (final c in f.children)
          if (!f.looseChildren.contains(c)) cards[c]!.center.dx,
      ];
      if (firm.length > 1) {
        lines.add(
          TreeLine([
            Offset(firm.reduce(math.min), y),
            Offset(firm.reduce(math.max), y),
          ]),
        );
      }
      for (final c in f.children) {
        final x = cards[c]!.center.dx;
        final loose = f.looseChildren.contains(c);
        final near = firm.isEmpty
            ? x
            : x.clamp(firm.reduce(math.min), firm.reduce(math.max));
        lines.add(
          TreeLine([
            if (near != x) Offset(near.toDouble(), y),
            Offset(x, y),
            Offset(x, cards[c]!.top),
          ], loose: loose),
        );
      }
    }
  }
  for (final (a, b) in extra) {
    final p = cards[a]!, q = cards[b]!;
    final (upper, lower) = p.top <= q.top ? (p, q) : (q, p);
    lines.add(
      TreeLine(
        upper.top == lower.top
            ? [
                upper.bottomCenter,
                upper.bottomCenter + const Offset(0, 14),
                lower.bottomCenter + const Offset(0, 14),
                lower.bottomCenter,
              ]
            : [
                upper.bottomCenter,
                upper.bottomCenter + const Offset(0, 14),
                Offset(lower.center.dx, upper.bottom + 14),
                lower.topCenter,
              ],
        loose: true,
      ),
    );
  }

  var right = 0.0;
  for (final r in cards.values) {
    right = math.max(right, r.right);
    bottom = math.max(bottom, r.bottom);
  }
  return TreeLayout(
    size: Size(right + _margin, bottom + _margin),
    cards: cards,
    lines: lines,
  );
}

bool _areNeighbours(_Family f) {
  final m = f.unit.members;
  return (m.indexOf(f.parents[0]) - m.indexOf(f.parents[1])).abs() == 1;
}

/// The generation of everyone, the root in 0 and parents above it. Follows
/// parents, children, couples and siblings before any other link.
Map<String, int> _rows(
  String rootId,
  List<String> ids,
  Map<String, List<String>> parents,
  Map<String, Set<String>> spouses,
  Map<String, Set<String>> siblings,
  List<TreeLink> others,
) {
  final near = {for (final id in ids) id: <(String, int)>[]};
  for (final id in ids) {
    for (final p in parents[id]!) {
      near[id]!.add((p, -1));
      near[p]!.add((id, 1));
    }
  }
  for (final id in ids) {
    near[id]!.addAll([
      for (final s in spouses[id]!) (s, 0),
      for (final s in siblings[id]!) (s, 0),
    ]);
  }
  final row = {rootId: 0};
  final queue = [rootId];
  var i = 0;
  for (;;) {
    for (; i < queue.length; i++) {
      for (final (id, step) in near[queue[i]]!) {
        if (row.containsKey(id)) continue;
        row[id] = row[queue[i]]! + step;
        queue.add(id);
      }
    }
    final l = others
        .where((l) => row.containsKey(l.to) && !row.containsKey(l.from))
        .firstOrNull;
    if (l == null) break;
    row[l.from] = row[l.to]! + (_down[l.type.kind] ?? 0);
    queue.add(l.from);
  }
  for (final id in ids) {
    row.putIfAbsent(id, () => 0);
  }
  return row;
}

double _memberCentre(_Unit u, int i, double cardWidth) =>
    u.x + i * (cardWidth + _coupleGap) + cardWidth / 2;

/// Where the line to the children leaves the parents.
double _anchor(_Family f, double cardWidth) {
  final u = f.unit;
  if (f.parents.isEmpty) return u.x;
  var sum = 0.0;
  for (final p in f.parents) {
    sum += _memberCentre(u, u.members.indexOf(p), cardWidth);
  }
  return sum / f.parents.length;
}

/// Orders the units of each row so lines cross as little as possible, and
/// sets their x so parents stand over their children.
Map<int, List<_Unit>> _place(
  String rootId,
  List<_Unit> units,
  Map<String, _Unit> unitOf,
  List<_Family> families,
  double cardWidth,
) {
  // Walk outwards from the root, the husband's family before the wife's:
  // that order is close to the best one already.
  final order = <_Unit, int>{};
  final seen = <_Unit>{};
  void visit(_Unit u) {
    if (!seen.add(u)) return;
    final ups = [...u.up]..sort((a, b) => a.$2.compareTo(b.$2));
    void family(_Family f) {
      visit(f.unit);
      for (final c in f.children) {
        visit(unitOf[c]!);
      }
    }

    // The older brothers and sisters stay on the left, and so does the
    // husband's side of a couple.
    for (final (f, i) in ups) {
      if (i > 0) continue;
      visit(f.unit);
      final older = f.children.indexOf(u.members[i]);
      for (final c in f.children.take(older)) {
        visit(unitOf[c]!);
      }
    }
    order[u] = order.length;
    for (final up in ups) {
      family(up.$1);
    }
    for (final f in u.families) {
      family(f);
    }
    u.loose.forEach(visit);
  }

  visit(unitOf[rootId]!);
  units.forEach(visit);

  final rows = <int, List<_Unit>>{};
  for (final u in units) {
    rows.putIfAbsent(u.row, () => []).add(u);
  }
  final keys = rows.keys.toList()..sort();
  for (final r in keys) {
    rows[r]!.sort((a, b) => order[a]!.compareTo(order[b]!));
    var x = 0.0;
    for (final u in rows[r]!) {
      u.x = x;
      x += u.width + _unitGap;
    }
  }

  /// Where [u] would like to be, and how strongly.
  (double, double) wish(_Unit u) {
    var sum = 0.0, weight = 0.0;
    for (final (f, i) in u.up) {
      sum += _anchor(f, cardWidth) - (_memberCentre(u, i, cardWidth) - u.x);
      weight++;
    }
    for (final f in u.families) {
      var low = double.infinity, high = double.negativeInfinity;
      for (final c in f.children) {
        final v = unitOf[c]!;
        final x = _memberCentre(v, v.members.indexOf(c), cardWidth);
        low = math.min(low, x);
        high = math.max(high, x);
      }
      sum += (low + high) / 2 - (_anchor(f, cardWidth) - u.x);
      weight++;
    }
    for (final v in u.loose) {
      sum += (v.x + v.width / 2 - u.width / 2) * 0.5;
      weight += 0.5;
    }
    return weight == 0 ? (u.x, 0.01) : (sum / weight, weight);
  }

  void settle(int sweeps) {
    for (var i = 0; i < sweeps; i++) {
      for (final r in i.isEven ? keys : keys.reversed) {
        _pack(rows[r]!, [for (final u in rows[r]!) wish(u)]);
      }
    }
  }

  double cost() {
    var crossings = 0, length = 0.0;
    final byRow = <int, List<(double, double)>>{};
    for (final f in families) {
      final a = _anchor(f, cardWidth);
      for (final c in f.children) {
        final v = unitOf[c]!;
        final x = _memberCentre(v, v.members.indexOf(c), cardWidth);
        length += (x - a).abs();
        byRow.putIfAbsent(f.unit.row, () => []).add((a, x));
      }
    }
    for (final list in byRow.values) {
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          final (a, x) = list[i];
          final (b, y) = list[j];
          if ((a - b) * (x - y) < 0) crossings++;
        }
      }
    }
    return crossings * 4 * cardWidth + length;
  }

  settle(24);
  var best = cost();
  var bestRows = {for (final r in keys) r: List.of(rows[r]!)};
  for (var round = 0; round < 8; round++) {
    for (final r in round.isEven ? keys : keys.reversed) {
      final want = {for (final u in rows[r]!) u: wish(u).$1 + u.width / 2};
      final at = {for (final (i, u) in rows[r]!.indexed) u: i};
      rows[r]!.sort((a, b) {
        final d = want[a]!.compareTo(want[b]!);
        return d != 0 ? d : at[a]!.compareTo(at[b]!);
      });
      _pack(rows[r]!, [for (final u in rows[r]!) wish(u)]);
    }
    settle(12);
    final c = cost();
    if (c < best - 0.5) {
      best = c;
      bestRows = {for (final r in keys) r: List.of(rows[r]!)};
    }
  }
  rows.addAll(bestRows);
  // An odd number, so it ends going down: children exactly under parents.
  settle(241);
  // Then those with no parents of their own move right over their children.
  for (final r in keys) {
    _pack(rows[r]!, [
      for (final u in rows[r]!)
        u.up.isEmpty && u.families.isNotEmpty ? wish(u) : (u.x, 1000),
    ]);
  }
  return rows;
}

/// Gives the units of a row the x nearest to what each wants, keeping their
/// order and the gap between them (weighted isotonic regression).
void _pack(List<_Unit> row, List<(double, double)> wishes) {
  final offsets = <double>[];
  var offset = 0.0;
  for (final u in row) {
    offsets.add(offset);
    offset += u.width + _unitGap;
  }
  final blocks = <(double sum, double weight, int count)>[];
  for (var i = 0; i < row.length; i++) {
    final (x, w) = wishes[i];
    var block = ((x - offsets[i]) * w, w, 1);
    while (blocks.isNotEmpty &&
        blocks.last.$1 / blocks.last.$2 >= block.$1 / block.$2) {
      final last = blocks.removeLast();
      block = (last.$1 + block.$1, last.$2 + block.$2, last.$3 + block.$3);
    }
    blocks.add(block);
  }
  var i = 0;
  for (final (sum, weight, count) in blocks) {
    for (var n = 0; n < count; n++, i++) {
      row[i].x = sum / weight + offsets[i];
    }
  }
}

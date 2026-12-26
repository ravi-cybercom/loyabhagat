import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/layout.dart';

/// Pieces of the dashboard for computer screens. The phone keeps its lists.

String formatCount(BuildContext context, num n) =>
    NumberFormat.decimalPattern(Localizations.localeOf(context).toString())
        .format(n);

/// One count the dashboard shows. [onTap] opens what is behind it.
class DashStat {
  const DashStat(this.key, this.label, this.value, this.onTap, {this.icon});

  final String key;
  final String label;
  final int value;
  final VoidCallback? onTap;
  final IconData? icon;
}

/// A number that counts up to its value, or just shows it when the device
/// asks for less motion.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {this.style, super.key});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? value.toDouble() : 0, end: value.toDouble()),
      duration: still ? Duration.zero : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        formatCount(context, v.round()),
        semanticsLabel: formatCount(context, value),
        style: style?.copyWith(fontFeatures: AppType.figures),
      ),
    );
  }
}

/// Cards of equal width and height, as many in a row as fit.
class CardGrid extends StatelessWidget {
  const CardGrid({
    required this.children,
    required this.minWidth,
    this.maxColumns = 3,
    super.key,
  });

  final List<Widget> children;
  final double minWidth;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = AppSpace.page;
      final columns = ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(
        1,
        math.max<int>(1, math.min<int>(maxColumns, children.length)),
      );
      return Column(
        spacing: gap,
        children: [
          for (var r = 0; r < children.length; r += columns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  for (var i = r; i < r + columns; i++)
                    Expanded(
                      child: i < children.length
                          ? children[i]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// One count on its own card.
class StatCard extends StatelessWidget {
  const StatCard(this.stat, {super.key});

  final DashStat stat;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return HoverCard(
      key: Key('stat-${stat.key}'),
      onTap: stat.onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c.accentContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(stat.icon, size: 18, color: c.onAccentContainer),
                ),
                const Spacer(),
                if (stat.onTap != null)
                  Icon(Icons.arrow_outward, size: 16, color: c.muted),
              ],
            ),
            const SizedBox(height: 12),
            CountUp(
              stat.value,
              key: Key('stat-${stat.key}-value'),
              style: text.headlineMedium,
            ),
            Text(stat.label, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// The total, with men and women as a ring beside it.
class TotalCard extends StatefulWidget {
  const TotalCard({
    required this.total,
    required this.male,
    required this.female,
    super.key,
  });

  final DashStat total;
  final DashStat male;
  final DashStat female;

  @override
  State<TotalCard> createState() => _TotalCardState();
}

class _TotalCardState extends State<TotalCard> {
  /// The part the mouse is on: 0 for men, 1 for women.
  int? _over;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final parts = [widget.male, widget.female];
    final sum = parts.fold<int>(0, (n, p) => n + p.value);
    final colours = [c.series1, c.series2];
    String share(int n) => sum == 0
        ? '0%'
        : NumberFormat.percentPattern(
            Localizations.localeOf(context).toString(),
          ).format(n / sum);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  InkWell(
                    key: Key('stat-${widget.total.key}'),
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    onTap: widget.total.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.total.label, style: text.titleSmall),
                          CountUp(
                            widget.total.value,
                            key: Key('stat-${widget.total.key}-value'),
                            style: text.displayLarge!.copyWith(
                              fontSize: 52,
                              height: 60 / 52,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final (i, p) in parts.indexed)
                    MouseRegion(
                      onEnter: (_) => setState(() => _over = i),
                      onExit: (_) => setState(() => _over = null),
                      child: InkWell(
                        key: Key('stat-${p.key}'),
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        onTap: p.onTap,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: colours[i],
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  p.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium,
                                ),
                              ),
                              Text(
                                formatCount(context, p.value),
                                key: Key('stat-${p.key}-value'),
                                style: text.titleSmall!.copyWith(
                                  fontFeatures: AppType.figures,
                                ),
                              ),
                              SizedBox(
                                width: 48,
                                child: Text(
                                  share(p.value),
                                  textAlign: TextAlign.end,
                                  style: text.bodySmall!.copyWith(
                                    fontFeatures: AppType.figures,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.lg),
            ExcludeSemantics(
              child: TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
                  end: 1,
                ),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => CustomPaint(
                  size: const Size.square(148),
                  painter: _Ring(
                    values: [for (final p in parts) p.value],
                    colours: colours,
                    empty: c.raised,
                    shown: t,
                    over: _over,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring({
    required this.values,
    required this.colours,
    required this.empty,
    required this.shown,
    required this.over,
  });

  final List<int> values;
  final List<Color> colours;
  final Color empty;

  /// How much of the ring is drawn, from 0 to 1.
  final double shown;
  final int? over;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 18.0;
    final rect = (Offset.zero & size).deflate(width / 2 + 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final sum = values.fold(0, (a, b) => a + b);
    if (sum == 0) {
      canvas.drawOval(rect, paint..color = empty);
      return;
    }
    // A gap of the card's colour between two parts.
    final gap = values.where((v) => v > 0).length > 1
        ? 3 / (rect.width / 2)
        : 0.0;
    var from = -math.pi / 2;
    for (final (i, v) in values.indexed) {
      final sweep = 2 * math.pi * v / sum * shown;
      if (sweep > gap) {
        canvas.drawArc(
          rect,
          from + gap / 2,
          sweep - gap,
          false,
          paint
            ..color = colours[i].withValues(
              alpha: over == null || over == i ? 1 : 0.3,
            )
            ..strokeWidth = over == i ? width + 4 : width,
        );
      }
      from += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.shown != shown ||
      old.over != over ||
      old.empty != empty ||
      old.values.join() != values.join();
}

/// A titled card of counts, each with its share of the largest as a bar.
class StatListCard extends StatelessWidget {
  const StatListCard(this.title, this.stats, {super.key});

  final String title;
  final List<DashStat> stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final top = stats.fold(1, (m, s) => math.max(m, s.value));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(title, style: text.titleMedium),
            ),
            for (final s in stats)
              InkWell(
                key: Key('stat-${s.key}'),
                borderRadius: BorderRadius.circular(AppRadius.small),
                onTap: s.onTap,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(s.label, style: text.bodyMedium),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ShareBar(s.value / top, color: c.series1),
                      ),
                      SizedBox(
                        width: 56,
                        child: Text(
                          formatCount(context, s.value),
                          key: Key('stat-${s.key}-value'),
                          textAlign: TextAlign.end,
                          style: text.titleSmall!.copyWith(
                            fontFeatures: AppType.figures,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A thin bar that grows to [value], from 0 to 1.
class ShareBar extends StatelessWidget {
  const ShareBar(this.value, {required this.color, super.key});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(
        begin: MediaQuery.disableAnimationsOf(context) ? value : 0,
        end: value,
      ),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: v,
          minHeight: 8,
          color: color,
          backgroundColor: AppColors.of(context).raised,
        ),
      ),
    ),
  );
}

/// One column of a [ColumnChart].
class ChartColumn {
  const ChartColumn({
    required this.key,
    required this.label,
    required this.name,
    required this.value,
    this.onTap,
  });

  final Key key;

  /// The short name under the column.
  final String label;

  /// The full name, in the tooltip.
  final String name;
  final int value;
  final VoidCallback? onTap;
}

/// Upright columns on a common scale. Pointing at one shows its number and
/// quiets the others.
class ColumnChart extends StatefulWidget {
  const ColumnChart({required this.columns, this.height = 220, super.key});

  final List<ChartColumn> columns;
  final double height;

  /// The first round number at or above [top]: 1, 2 or 5 and zeros, in
  /// steps that split into four whole parts where it can.
  static int scaleTop(int top) {
    if (top <= 4) return 4;
    final size = math.pow(10, (math.log(top) / math.ln10).floor()).toInt();
    for (final m in [1, 2, if (size >= 10) 2.5, 4, 5, 8]) {
      if (size * m >= top) return (size * m).round();
    }
    return size * 10;
  }

  @override
  State<ColumnChart> createState() => _ColumnChartState();
}

class _ColumnChartState extends State<ColumnChart> {
  int? _over;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final columns = widget.columns;
    final largest = columns.fold(0, (m, b) => math.max(m, b.value));
    final top = ColumnChart.scaleTop(largest);
    // The column that carries its number while the mouse is elsewhere.
    final peak = columns.indexWhere((b) => b.value == largest);
    final steps = top % 4 == 0 ? 4 : 5;
    const labels = 34.0;
    const head = 22.0;
    final plot = widget.height - labels - head;
    final axis = text.labelSmall!.copyWith(
      color: c.muted,
      fontFeatures: AppType.figures,
    );

    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          for (var i = 0; i <= steps; i++)
            Positioned(
              left: 0,
              right: 0,
              top: head + plot * (1 - i / steps) - 8,
              height: 16,
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    SizedBox(
                      width: 36,
                      child: Text(
                        NumberFormat.compact(
                          locale: Localizations.localeOf(context).toString(),
                        ).format(top * i / steps),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        style: axis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 1,
                        color: i == 0 ? c.hairlineStrong : c.hairline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned.fill(
            left: 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, b) in columns.indexed)
                  Expanded(
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _over = i),
                      onExit: (_) => setState(() {
                        if (_over == i) _over = null;
                      }),
                      child: Tooltip(
                        message: '${b.name}: ${formatCount(context, b.value)}',
                        waitDuration: Duration.zero,
                        verticalOffset: 12,
                        child: InkWell(
                          key: b.key,
                          borderRadius: BorderRadius.circular(AppRadius.small),
                          onTap: b.onTap,
                          child: Column(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: _bar(context, b, i, peak, top, plot),
                                ),
                              ),
                              SizedBox(
                                height: labels,
                                child: Center(
                                  child: Text(
                                    b.label,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: axis.copyWith(
                                      color: _over == i ? c.text : c.text2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(
    BuildContext context,
    ChartColumn b,
    int i,
    int peak,
    int top,
    double plot,
  ) {
    final c = AppColors.of(context);
    final quiet = _over != null && _over != i;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (b.value > 0 && (_over ?? peak) == i)
          Text(
            formatCount(context, b.value),
            maxLines: 1,
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(fontFeatures: AppType.figures),
          ),
        TweenAnimationBuilder<double>(
          tween: Tween(
            begin: MediaQuery.disableAnimationsOf(context) ? b.value / top : 0,
            end: b.value / top,
          ),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            constraints: const BoxConstraints(maxWidth: 40),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: double.infinity,
            // A count of one still shows on a tall scale.
            height: b.value == 0 ? 0 : math.max(2, plot * v),
            decoration: BoxDecoration(
              color: c.series1.withValues(alpha: quiet ? 0.35 : 1),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

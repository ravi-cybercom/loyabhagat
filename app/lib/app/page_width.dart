import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// From this width the app shows its side menu instead of bottom tabs.
const wideLayoutWidth = 900.0;

/// Keeps a page at a readable width on a computer screen. On a phone it
/// changes nothing.
class PageWidth extends StatelessWidget {
  const PageWidth({required this.child, this.maxWidth = 960, super.key});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    ),
  );
}

extension PageWidthRoutes on List<RouteBase> {
  /// The same routes with every page inside [PageWidth], except [fullWidth]
  /// paths. Wrapping the page, not the shell, lets sheets and their backdrop
  /// still cover the whole area.
  List<RouteBase> withPageWidth({Set<String> fullWidth = const {}}) => [
    for (final r in this)
      switch (r) {
        GoRoute(:final builder?) => GoRoute(
          path: r.path,
          builder: fullWidth.contains(r.path)
              ? builder
              : (context, state) => PageWidth(child: builder(context, state)),
          routes: r.routes.withPageWidth(fullWidth: fullWidth),
        ),
        ShellRoute(:final builder?) => ShellRoute(
          builder: builder,
          routes: r.routes.withPageWidth(fullWidth: fullWidth),
        ),
        _ => r,
      },
  ];
}

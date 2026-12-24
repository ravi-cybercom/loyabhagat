import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// A devotee's register number (LB-000123), set like the number in the
/// sansthan's register: tabular figures in a small hairline tag. It stands
/// beside a devotee's name wherever one is named, and nowhere else.
class RegisterNumber extends StatelessWidget {
  const RegisterNumber(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: c.hairlineStrong),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.small)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          code,
          softWrap: false,
          style: Theme.of(context).textTheme.labelMedium!.copyWith(
            color: c.text2,
            fontFeatures: AppType.figures,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}

/// A register number followed by plain details on the same line.
class RegisterLine extends StatelessWidget {
  const RegisterLine({required this.code, this.details = '', super.key});

  final String code;
  final String details;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          // The text scale already applies to the whole span.
          child: MediaQuery.withNoTextScaling(child: RegisterNumber(code)),
        ),
        if (details.isNotEmpty) TextSpan(text: '  $details'),
      ],
    ),
  );
}

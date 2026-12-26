import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'layout.dart';
import '../l10n/generated/app_localizations.dart';

/// Dates follow the app's language: "3 Apr 1980" or its Gujarati form.
DateFormat dateFormatOf(BuildContext context) =>
    DateFormat.yMMMd(Localizations.localeOf(context).languageCode);

/// A titled group: the heading on the page, its rows in one card below,
/// separated by hairlines. Every record page and settings page is built
/// from these, so a long record reads as parts instead of one run of text.
class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.children,
    this.title,
    this.hint,
    this.action,
    this.dividers = true,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final String? title;

  /// A quiet line under the title.
  final String? hint;

  /// Usually a text button, set at the end of the heading.
  final Widget? action;
  final List<Widget> children;

  /// Hairlines between the rows.
  final bool dividers;

  /// Inside the card, around the rows. Lists of tiles need none.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      for (final (i, child) in children.indexed) ...[
        if (dividers && i > 0)
          const Divider(indent: AppSpace.page, endIndent: AppSpace.page),
        child,
      ],
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.lg,
        AppSpace.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || action != null)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.only(left: AppSpace.xs),
                child: OverflowBar(
                  alignment: title == null
                      ? MainAxisAlignment.end
                      : MainAxisAlignment.spaceBetween,
                  spacing: AppSpace.sm,
                  children: [
                    if (title != null)
                      Semantics(
                        header: true,
                        child: Text(
                          title ?? '',
                          style: AppTheme.sectionStyle(context),
                        ),
                      ),
                    ?action,
                  ],
                ),
              ),
            ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xs,
                0,
                AppSpace.xs,
                AppSpace.sm,
              ),
              child: Text(hint!, style: Theme.of(context).textTheme.bodySmall),
            ),
          if (rows.isNotEmpty)
            Card(
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: rows,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A row that says a group is empty, in the quiet text colour.
class EmptyRow extends StatelessWidget {
  const EmptyRow(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpace.page),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium!
          .copyWith(color: AppColors.of(context).text2),
    ),
  );
}

/// An empty list or search: a mark, one sentence and what to do next. It
/// scrolls, so pull to refresh still works around it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.text,
    this.action,
    super.key,
  });

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Center(
      child: SingleChildScrollView(
        // Inside a list, the list takes the drag.
        physics: Scrollable.maybeOf(context) == null
            ? const AlwaysScrollableScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconDisc(icon, size: 72),
            const SizedBox(height: AppSpace.field),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge!
                    .copyWith(color: c.text2),
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: AppSpace.field),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// An icon on a round saffron tint; [size] is the disc's width.
class IconDisc extends StatelessWidget {
  const IconDisc(this.icon, {this.size = 40, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.accentContainer,
      ),
      child: Icon(icon, size: size * 0.5, color: c.onAccentContainer),
    );
  }
}

/// What went wrong with a form, in one box above its buttons.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: c.errorContainer,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, size: 20, color: c.onErrorContainer),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium!
                    .copyWith(color: c.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum PillTone { neutral, accent, success, warning, error }

/// A short status word in a small tinted pill (Deceased, Archived, Off).
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    this.tone = PillTone.neutral,
    this.icon,
    super.key,
  });

  final String label;
  final PillTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (background, foreground) = switch (tone) {
      PillTone.neutral => (c.raised, c.text2),
      PillTone.accent => (c.accentContainer, c.onAccentContainer),
      PillTone.success => (c.success.withValues(alpha: 0.12), c.success),
      PillTone.warning => (c.warning.withValues(alpha: 0.12), c.warning),
      PillTone.error => (c.errorContainer, c.onErrorContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.panel),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: AppSpace.xs),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall!
                  .copyWith(color: foreground, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pills under a row's text, wrapping when they run out of width.
class PillRow extends StatelessWidget {
  const PillRow(this.pills, {super.key});

  final List<Widget> pills;

  @override
  Widget build(BuildContext context) => pills.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(spacing: 6, runSpacing: 6, children: pills),
        );
}

/// A choice made somewhere else (a date, a place, a person), drawn as a form
/// field so it lines up with the text fields around it.
class PickerField extends StatelessWidget {
  const PickerField({
    required this.label,
    required this.value,
    required this.onTap,
    this.emptyText,
    this.icon = Icons.chevron_right,
    this.prefixIcon,
    this.helperText,
    this.errorText,
    this.onClear,
    this.clearKey,
    super.key,
  });

  final String label;

  /// Null when nothing is chosen; then [emptyText] shows, or the label alone.
  final String? value;
  final String? emptyText;
  final IconData icon;
  final IconData? prefixIcon;
  final String? helperText;
  final String? errorText;
  final VoidCallback? onTap;

  /// Shown as a clear button while there is a value.
  final VoidCallback? onClear;
  final Key? clearKey;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final style = Theme.of(context).textTheme.bodyLarge!;
    final text = value ?? emptyText;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: InputDecorator(
          isEmpty: text == null,
          decoration: InputDecoration(
            labelText: label,
            helperText: helperText,
            errorText: errorText,
            enabled: onTap != null,
            prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
            suffixIcon: value != null && onClear != null && onTap != null
                ? IconButton(
                    key: clearKey,
                    icon: const Icon(Icons.close),
                    tooltip: AppLocalizations.of(context).clear,
                    onPressed: onClear,
                  )
                : Icon(icon),
          ),
          child: text == null
              ? null
              : Text(
                  text,
                  style: value == null ? style.copyWith(color: c.muted) : style,
                ),
        ),
      ),
    );
  }
}

/// The main action of a long form, kept in reach at the bottom of the screen
/// with any error right above it.
class FormActionBar extends StatelessWidget {
  const FormActionBar({
    required this.label,
    required this.onPressed,
    this.buttonKey,
    this.busy = false,
    this.error,
    this.errorKey,
    this.secondary = const [],
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final Key? buttonKey;
  final bool busy;
  final String? error;
  final Key? errorKey;

  /// Lesser actions, side by side under the main one.
  final List<Widget> secondary;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (isWide(context)) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.page,
          vertical: AppSpace.md,
        ),
        child: Row(
          spacing: AppSpace.md,
          children: [
            Expanded(
              child: error == null
                  ? const SizedBox.shrink()
                  : FormError(error!, key: errorKey),
            ),
            ...secondary,
            FilledButton(
              key: buttonKey,
              onPressed: busy ? null : onPressed,
              child: busy ? const ButtonSpinner() : Text(label),
            ),
          ],
        ),
      );
    }
    return Material(
      color: c.card,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.hairline)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.symmetric(vertical: AppSpace.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ...[
                  FormError(error!, key: errorKey),
                  const SizedBox(height: AppSpace.md),
                ],
                FilledButton(
                  key: buttonKey,
                  onPressed: busy ? null : onPressed,
                  child: busy ? const ButtonSpinner() : Text(label),
                ),
                if (secondary.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  if (largeText(context))
                    for (final (i, w) in secondary.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpace.sm),
                      w,
                    ]
                  else
                    Row(
                      children: [
                        for (final (i, w) in secondary.indexed) ...[
                          if (i > 0) const SizedBox(width: AppSpace.sm),
                          Expanded(child: w),
                        ],
                      ],
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The spinner a button shows while its action runs.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 20,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// Asks before a form with unsaved changes is left, by the back button, the
/// back gesture or another tab.
class UnsavedGuard extends StatefulWidget {
  const UnsavedGuard({required this.unsaved, required this.child, super.key});

  final bool unsaved;
  final Widget child;

  static final _open = <_UnsavedGuardState>{};

  /// True when no form on screen has unsaved changes, or the user agrees to
  /// lose them. The bottom navigation asks this before it changes tab.
  static Future<bool> mayLeave(BuildContext context) async =>
      !_open.any((g) => g.widget.unsaved) || await _confirm(context);

  static Future<bool> _confirm(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return AlertDialog(
            title: Text(l10n.unsavedTitle),
            content: Text(l10n.unsavedBody),
            actions: [
              TextButton(
                key: const Key('unsaved-leave'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.unsavedLeave),
              ),
              FilledButton(
                key: const Key('unsaved-stay'),
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.unsavedStay),
              ),
            ],
          );
        },
      ) ??
      false;

  @override
  State<UnsavedGuard> createState() => _UnsavedGuardState();
}

class _UnsavedGuardState extends State<UnsavedGuard> {
  @override
  void initState() {
    super.initState();
    UnsavedGuard._open.add(this);
  }

  @override
  void dispose() {
    UnsavedGuard._open.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !widget.unsaved,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final leave = await UnsavedGuard._confirm(context);
      if (leave && context.mounted) Navigator.pop(context);
    },
    child: widget.child,
  );
}

/// A part of a page that loads on its own. While it loads it takes no room;
/// when it fails it says so with a Retry, instead of silently missing.
class SectionLoader<T> extends StatelessWidget {
  const SectionLoader({
    required this.value,
    required this.title,
    required this.onRetry,
    required this.builder,
    super.key,
  });

  final AsyncValue<T> value;
  final String title;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    if (value.hasValue) return builder(value.value as T);
    if (!value.hasError) return const SizedBox.shrink();
    return SectionCard(
      title: title,
      children: [ErrorRow('${value.error}', onRetry: onRetry)],
    );
  }
}

/// One failed part of a page, with a way to try it again.
class ErrorRow extends StatelessWidget {
  const ErrorRow(this.message, {required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(Icons.error_outline, color: AppColors.of(context).error),
    title: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    trailing: TextButton(
      onPressed: onRetry,
      child: Text(AppLocalizations.of(context).retry),
    ),
  );
}

/// One fact of a record: its label, then the value people came for. With
/// large text the value moves under the label.
class FactRow extends StatelessWidget {
  const FactRow({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final name = Text(label, style: t.bodySmall!.copyWith(height: 24 / 14));
    final text = Text(value, style: t.bodyLarge);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.page,
        vertical: AppSpace.md - 2,
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, text],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: name),
                const SizedBox(width: AppSpace.md),
                Expanded(flex: 3, child: text),
              ],
            ),
    );
  }
}

/// A person without a photo: their initial on the saffron tint, or a quiet
/// flower for someone who has passed away.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    required this.name,
    this.deceased = false,
    this.radius = 20,
    super.key,
  });

  final String name;
  final bool deceased;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return CircleAvatar(
      radius: radius,
      backgroundColor: deceased ? c.raised : c.accentContainer,
      foregroundColor: deceased ? c.text2 : c.onAccentContainer,
      child: deceased
          ? Icon(Icons.local_florist_outlined, size: radius)
          : Text(
              name.isEmpty ? '?' : name.characters.first,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: radius * 0.8,
                fontWeight: FontWeight.w600,
                color: c.onAccentContainer,
              ),
            ),
    );
  }
}

/// A date field that opens a date picker; [value] null reads [emptyText].
class DateField extends StatelessWidget {
  const DateField({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.emptyText,
    this.firstDate,
    this.lastDate,
    this.initialDate,
    this.canClear = true,
    this.errorText,
    this.fieldKey,
    super.key,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String emptyText;
  final DateTime? firstDate;

  /// Defaults to today.
  final DateTime? lastDate;

  /// Where the calendar opens while there is no value; defaults to the end.
  final DateTime? initialDate;
  final bool canClear;
  final String? errorText;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) => PickerField(
    key: fieldKey,
    label: label,
    value: value == null ? null : dateFormatOf(context).format(value!),
    emptyText: emptyText,
    icon: Icons.calendar_today_outlined,
    errorText: errorText,
    onClear: canClear ? () => onChanged(null) : null,
    onTap: () async {
      final last = lastDate ?? DateUtils.dateOnly(DateTime.now());
      final first = firstDate ?? DateTime(1900);
      final start = value ?? initialDate ?? last;
      final picked = await showDatePicker(
        context: context,
        initialDate: start.isBefore(first)
            ? first
            : start.isAfter(last)
            ? last
            : start,
        firstDate: first.isAfter(last) ? last : first,
        lastDate: last,
      );
      if (picked != null) onChanged(picked);
    },
  );
}

/// Scrolls to the first field a form's check turned down.
void showFirstInvalid(Set<FormFieldState<Object?>> invalid) {
  if (invalid.isNotEmpty) showField(invalid.first.context);
}

/// Scrolls a form to one of its fields.
void showField(BuildContext field) {
  Scrollable.ensureVisible(
    field,
    alignment: 0.2,
    duration: const Duration(milliseconds: 200),
  );
}

/// The inside of a search dialog: the search box, then either a message
/// (what to type, nothing found, what went wrong) or the results.
class PickerBody extends StatelessWidget {
  const PickerBody({
    required this.field,
    required this.children,
    this.loading = false,
    this.message,
    super.key,
  });

  final Widget field;
  final bool loading;
  final String? message;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 420,
    height: 380,
    child: Column(
      children: [
        field,
        SizedBox(
          height: AppSpace.sm,
          child: loading
              ? const Center(child: LinearProgressIndicator(minHeight: 2))
              : null,
        ),
        Expanded(
          child: message == null
              // The rows' ink is drawn on this Material, so it stays inside
              // the list when it scrolls.
              ? Material(
                  type: MaterialType.transparency,
                  clipBehavior: Clip.hardEdge,
                  child: ListView(padding: EdgeInsets.zero, children: children),
                )
              : Center(
                  child: SingleChildScrollView(
                    child: Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium!
                          .copyWith(color: AppColors.of(context).text2),
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}

/// A list's search box, with a button to clear it once something is typed.
class SearchField extends StatelessWidget {
  const SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search),
      hintText: hint,
      suffixIcon: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => controller.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                icon: const Icon(Icons.close),
                tooltip: AppLocalizations.of(context).clear,
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
              ),
      ),
    ),
    onChanged: onChanged,
  );
}

/// How many records a list holds, above its first row.
class ListCount extends StatelessWidget {
  const ListCount(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.page, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// The end of a list that has more to load.
class LoadMoreButton extends StatelessWidget {
  const LoadMoreButton({required this.onPressed, this.busy = false, super.key});

  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpace.page),
    child: Center(
      child: OutlinedButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? const ButtonSpinner()
            : Text(AppLocalizations.of(context).loadMore),
      ),
    ),
  );
}

/// Text set so large that things side by side no longer fit.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 12;

/// A row with a worded button at its end. With large text the button moves
/// under the row, so it never squeezes the words beside it.
class ActionTile extends StatelessWidget {
  const ActionTile({
    required this.title,
    this.leading,
    this.subtitle,
    this.action,
    super.key,
  });

  final Widget title;
  final Widget? leading;
  final Widget? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final below = action != null && largeText(context);
    final tile = ListTile(
      leading: leading,
      title: title,
      subtitle: subtitle,
      trailing: below ? null : action,
    );
    if (!below) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.sm, 0, AppSpace.sm, 8),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: action,
          ),
        ),
      ],
    );
  }
}

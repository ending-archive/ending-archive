import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/reader_settings.dart';
import 'settings_controller.dart';

class ReaderSettingsSheet extends ConsumerWidget {
  const ReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(readerSettingsProvider);
    final c = ref.read(readerSettingsProvider.notifier);
    final palette = s.theme.palette;
    double step(double v, double d, double lo, double hi) =>
        ((v + d).clamp(lo, hi) * 100).roundToDouble() / 100;

    return Theme(
      data: palette.chromeTheme(),
      child: Material(
        color: palette.bg,
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.muted.withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(40),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reading settings',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontFamily: 'serif',
                                  fontWeight: FontWeight.w600,
                                  color: palette.ink,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Make this page yours',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reset to default',
                      onPressed: c.reset,
                      icon: const Icon(Icons.restart_alt),
                    ),
                    IconButton(
                      tooltip: 'Close settings',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const _Label('Color theme'),
                Row(
                  children: ReaderTheme.values
                      .map(
                        (theme) => Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _ThemeOption(
                              theme: theme,
                              selected: s.theme == theme,
                              onTap: () => c.update(s.copyWith(theme: theme)),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const _Label('Typography'),
                _Panel(
                  child: _EqualChoiceControl<ReaderFont>(
                    options: const [
                      (value: ReaderFont.sans, label: 'Sans', icon: null),
                      (value: ReaderFont.serif, label: 'Serif', icon: null),
                      (value: ReaderFont.mono, label: 'Mono', icon: null),
                    ],
                    selected: s.font,
                    fontFamilyForValue: (font) => font.family,
                    onSelected: (font) => c.update(s.copyWith(font: font)),
                  ),
                ),
                const _Label('Alignment'),
                _Panel(
                  child: _EqualChoiceControl<ReaderAlign>(
                    options: const [
                      (
                        value: ReaderAlign.left,
                        label: 'Left',
                        icon: Icons.format_align_left,
                      ),
                      (
                        value: ReaderAlign.justified,
                        label: 'Justified',
                        icon: Icons.format_align_justify,
                      ),
                    ],
                    selected: s.align,
                    onSelected: (align) => c.update(s.copyWith(align: align)),
                  ),
                ),
                const _Label('Reading layout'),
                _Panel(
                  child: Column(
                    children: [
                      _Stepper(
                        'Font size',
                        s.fontSize.toStringAsFixed(0),
                        () => c.update(
                            s.copyWith(fontSize: step(s.fontSize, -1, 12, 34))),
                        () => c.update(
                            s.copyWith(fontSize: step(s.fontSize, 1, 12, 34))),
                      ),
                      Divider(
                          height: 1, color: palette.ink.withValues(alpha: .1)),
                      _Stepper(
                        'Line height',
                        s.lineHeight.toStringAsFixed(1),
                        () => c.update(s.copyWith(
                            lineHeight: step(s.lineHeight, -.1, 1.1, 2.4))),
                        () => c.update(s.copyWith(
                            lineHeight: step(s.lineHeight, .1, 1.1, 2.4))),
                      ),
                      Divider(
                          height: 1, color: palette.ink.withValues(alpha: .1)),
                      _Stepper(
                        'Horizontal padding',
                        s.hPad.toStringAsFixed(0),
                        () =>
                            c.update(s.copyWith(hPad: step(s.hPad, -4, 4, 56))),
                        () =>
                            c.update(s.copyWith(hPad: step(s.hPad, 4, 4, 56))),
                      ),
                      Divider(
                          height: 1, color: palette.ink.withValues(alpha: .1)),
                      _Stepper(
                        'Vertical padding',
                        s.vPad.toStringAsFixed(0),
                        () =>
                            c.update(s.copyWith(vPad: step(s.vPad, -2, 0, 40))),
                        () =>
                            c.update(s.copyWith(vPad: step(s.vPad, 2, 0, 40))),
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

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: .62),
                )),
      );
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final ReaderTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = theme.palette;
    final colors = Theme.of(context).colorScheme;
    final label = switch (theme) {
      ReaderTheme.paper => 'Paper',
      ReaderTheme.sepia => 'Sepia',
      ReaderTheme.dark => 'Dark',
    };

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected
                ? colors.primary.withValues(alpha: .1)
                : colors.surfaceContainerHighest.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: .1),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 48,
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.ink.withValues(alpha: .12)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 3,
                        decoration: BoxDecoration(
                          color: palette.accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        width: 44,
                        height: 3,
                        decoration: BoxDecoration(
                          color: palette.ink.withValues(alpha: .65),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 34,
                        height: 3,
                        decoration: BoxDecoration(
                          color: palette.ink.withValues(alpha: .35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle, size: 15, color: colors.primary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: .55),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: .1)),
        ),
        child: child,
      );
}

class _EqualChoiceControl<T extends Object> extends StatelessWidget {
  const _EqualChoiceControl({
    required this.options,
    required this.selected,
    required this.onSelected,
    this.fontFamilyForValue,
  });

  final List<({T value, String label, IconData? icon})> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String? Function(T value)? fontFamilyForValue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: options
            .map(
              (option) => Expanded(
                child: _EqualChoiceOption<T>(
                  label: option.label,
                  icon: option.icon,
                  fontFamily: fontFamilyForValue?.call(option.value),
                  selected: option.value == selected,
                  onTap: () => onSelected(option.value),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _EqualChoiceOption<T extends Object> extends StatelessWidget {
  const _EqualChoiceOption({
    required this.label,
    required this.icon,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final String? fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              constraints:
                  BoxConstraints(minHeight: fontFamily == null ? 44 : 64),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary.withValues(alpha: .14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
              ),
              child: fontFamily == null
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 18),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Aa',
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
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

class _Stepper extends StatelessWidget {
  const _Stepper(this.label, this.value, this.onMinus, this.onPlus);
  final String label, value;
  final VoidCallback onMinus, onPlus;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: Row(
          children: [
            Expanded(child: Text(label)),
            IconButton(
              tooltip: 'Decrease $label',
              visualDensity: VisualDensity.compact,
              onPressed: onMinus,
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 42,
              child: Center(
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Increase $label',
              visualDensity: VisualDensity.compact,
              onPressed: onPlus,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      );
}

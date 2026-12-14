import 'package:flutter/material.dart';

class MessageAction {
  final String label;
  final bool primary;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final String? variantsLabel;
  final ValueChanged<bool>? onVariant;
  const MessageAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.tooltip,
    this.variantsLabel,
    this.onVariant,
  });
}

class MessageActions extends StatelessWidget {
  final List<MessageAction> actions;
  const MessageActions({super.key, required this.actions});

  bool get menuEnabled =>
      actions.any((action) => !action.primary && action.onPressed != null);

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final action in actions.where((action) => action.primary))
        _PrimaryAction(action: action),
      if (actions.any((action) => !action.primary))
        PopupMenuButton<({MessageAction action, bool quoted})>(
          tooltip: 'Действия письма',
          enabled: menuEnabled,
          onSelected: (choice) {
            if (choice.quoted) {
              choice.action.onPressed?.call();
            } else {
              choice.action.onVariant?.call(false);
            }
          },
          itemBuilder: (_) => [
            for (final action in actions.where(
              (action) => !action.primary,
            )) ...[
              PopupMenuItem(
                value: (action: action, quoted: true),
                enabled: action.onPressed != null,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(action.icon),
                  title: Text(action.label),
                ),
              ),
              if (action.variantsLabel != null)
                PopupMenuItem(
                  value: (action: action, quoted: false),
                  enabled: action.onVariant != null,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(action.icon),
                    title: Text('${action.label} — без цитаты'),
                  ),
                ),
            ],
          ],
          child: Opacity(
            opacity: menuEnabled ? 1 : .38,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.more_horiz),
                  SizedBox(width: 8),
                  Flexible(child: Text('Действия письма')),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _PrimaryAction extends StatelessWidget {
  final MessageAction action;
  const _PrimaryAction({required this.action});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tooltip(
          message: action.tooltip ?? action.label,
          excludeFromSemantics: true,
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: action.onPressed,
            icon: Icon(action.icon),
            label: Text(action.label),
          ),
        ),
        if (action.variantsLabel != null)
          PopupMenuButton<bool>(
            tooltip: action.variantsLabel,
            enabled: action.onVariant != null,
            onSelected: action.onVariant,
            itemBuilder: (_) => const [
              PopupMenuItem(value: true, child: Text('С цитатой')),
              PopupMenuItem(value: false, child: Text('Без цитаты')),
            ],
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Opacity(
                opacity: action.onVariant == null ? .38 : 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text(action.variantsLabel!)),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class ReaderNavigation extends StatelessWidget {
  final VoidCallback? previous, next;
  final String nextTooltip;
  const ReaderNavigation({
    super.key,
    this.previous,
    this.next,
    required this.nextTooltip,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'Предыдущее',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final vertical = (painter.width + 64) * 2 > constraints.maxWidth;
      painter.dispose();
      final buttons = [
        TextButton.icon(
          onPressed: previous,
          icon: const Icon(Icons.chevron_left),
          label: const Text('Предыдущее'),
        ),
        Tooltip(
          message: nextTooltip,
          excludeFromSemantics: true,
          child: TextButton.icon(
            onPressed: next,
            icon: const Icon(Icons.chevron_right),
            label: const Text('Следующее'),
          ),
        ),
      ];
      return vertical
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: buttons,
            )
          : Row(
              children: [for (final button in buttons) Expanded(child: button)],
            );
    },
  );
}

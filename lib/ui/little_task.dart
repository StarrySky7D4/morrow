part of '../main.dart';

class LittleTask extends StatelessWidget {
  const LittleTask({
    super.key,
    required this.title,
    required this.done,
    required this.onChanged,
    this.canChange,
  });
  final String title;
  final bool done;
  final ValueChanged<bool> onChanged;
  final bool Function()? canChange;
  @override
  Widget build(BuildContext context) => ComponentContextMenu(
    actions: () => [
      ComponentMenuAction(
        label: done
            ? L10n.of(context).mainTaskMarkIncomplete
            : L10n.of(context).mainTaskMarkComplete,
        icon: done ? Icons.circle_outlined : Icons.check_circle_outline,
        isEnabled: canChange,
        onSelected: () => onChanged(!done),
      ),
    ],
    child: taskBody(context),
  );

  Widget taskBody(BuildContext context) => InkWell(
    borderRadius: AppearanceScope.of(context).borderRadius(7),
    onTap: (canChange?.call() ?? true) ? () => onChanged(!done) : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          NeumorphicSurface(
            palette: AppearanceScope.of(context),
            depth: done ? -0.7 : 0.45,
            borderRadius: BorderRadius.circular(8),
            child: SoftSwap(
              child: Icon(
                done ? Icons.check_circle_rounded : Icons.circle_outlined,
                key: ValueKey(done),
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: done ? .9 : .4),
                size: 16,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).textTheme.bodySmall?.color,
                decoration: done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

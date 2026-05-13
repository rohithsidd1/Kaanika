import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'categories_repository.dart';
import 'category_model.dart';
import 'manage_categories_sheet.dart';

/// Horizontal scroll of filter chips: "All" + one chip per category for the
/// given scope + an "+ Add" affordance + a "⋯" overflow that opens the
/// manage-categories sheet (rename / delete).
///
/// The currently-selected category id is reported via [onSelected].
/// `null` means "All".
class CategoryChipsRow extends ConsumerWidget {
  const CategoryChipsRow({
    super.key,
    required this.scope,
    required this.selectedId,
    required this.onSelected,
  });

  final CategoryScope scope;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(categoriesStreamProvider(scope));
    final categories = async.valueOrNull ?? const <Category>[];

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        children: [
          _Chip(
            label: 'All',
            count: null,
            selected: selectedId == null,
            onTap: () => onSelected(null),
          ),
          const SizedBox(width: 8),
          for (final c in categories) ...[
            _Chip(
              label: c.name,
              count: null,
              accent: _parseHex(c.color) ?? scheme.primary,
              selected: selectedId == c.id,
              onTap: () => onSelected(c.id),
            ),
            const SizedBox(width: 8),
          ],
          _ActionChip(
            icon: Icons.add_rounded,
            label: 'New',
            onTap: () => _openManage(context, ref, focusNew: true),
          ),
          const SizedBox(width: 4),
          if (categories.isNotEmpty)
            _ActionChip(
              icon: Icons.tune_rounded,
              label: 'Manage',
              onTap: () => _openManage(context, ref),
            ),
        ],
      ),
    );
  }

  void _openManage(BuildContext context, WidgetRef ref,
      {bool focusNew = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ManageCategoriesSheet(scope: scope, focusNew: focusNew),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.accent,
  });
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeColor = accent ?? scheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? activeColor : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? activeColor
                : scheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? scheme.onPrimary : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: scheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color? _parseHex(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final clean = hex.replaceAll('#', '');
  if (clean.length != 6 && clean.length != 8) return null;
  final intVal = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  if (intVal == null) return null;
  return Color(intVal);
}

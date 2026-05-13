import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'categories_repository.dart';
import 'category_model.dart';

/// Bottom-sheet picker used in entity create/edit flows.
/// Returns the chosen category id (or `''` for "no category") or `null` if
/// the user cancelled.
Future<String?> showCategoryPickerSheet({
  required BuildContext context,
  required CategoryScope scope,
  String? selectedId,
}) {
  return showModalBottomSheet<String?>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) =>
        _CategoryPickerSheet(scope: scope, selectedId: selectedId),
  );
}

class _CategoryPickerSheet extends ConsumerStatefulWidget {
  const _CategoryPickerSheet({required this.scope, required this.selectedId});
  final CategoryScope scope;
  final String? selectedId;

  @override
  ConsumerState<_CategoryPickerSheet> createState() =>
      _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends ConsumerState<_CategoryPickerSheet> {
  final _newCategory = TextEditingController();
  bool _creating = false;

  @override
  void dispose() {
    _newCategory.dispose();
    super.dispose();
  }

  Future<void> _createInline() async {
    final name = _newCategory.text.trim();
    if (name.isEmpty || _creating) return;
    setState(() => _creating = true);
    try {
      final cat = await ref
          .read(categoriesRepoProvider)
          .create(scope: widget.scope, name: name);
      if (mounted) Navigator.of(context).pop(cat.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(categoriesStreamProvider(widget.scope));
    final categories = async.valueOrNull ?? const <Category>[];

    return SafeArea(
      top: false,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  Icon(Icons.label_outline_rounded, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text('Choose category',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(Icons.do_not_disturb_alt_outlined),
                    title: const Text('No category'),
                    trailing: widget.selectedId == null
                        ? Icon(Icons.check_rounded, color: scheme.primary)
                        : null,
                    onTap: () => Navigator.of(context).pop(''),
                  ),
                  const Divider(height: 1),
                  for (final c in categories)
                    ListTile(
                      leading: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: (_parseHex(c.color) ?? scheme.primary)
                              .withValues(alpha: 0.2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          c.name.isEmpty ? '·' : c.name[0].toUpperCase(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _parseHex(c.color) ?? scheme.primary,
                          ),
                        ),
                      ),
                      title: Text(c.name),
                      trailing: widget.selectedId == c.id
                          ? Icon(Icons.check_rounded, color: scheme.primary)
                          : null,
                      onTap: () => Navigator.of(context).pop(c.id),
                    ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _newCategory,
                            onSubmitted: (_) => _createInline(),
                            decoration: const InputDecoration(
                              hintText: '+ New category',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _creating ? null : _createInline,
                          child: _creating
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Text('Add'),
                        ),
                      ],
                    ),
                  ),
                ],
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

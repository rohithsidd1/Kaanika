import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';
import '../categories/categories_repository.dart';
import '../categories/category_chips_row.dart';
import '../categories/category_model.dart';
import '../categories/category_picker_sheet.dart';
import '../files/file_attachments_widget.dart';
import '../files/files_repository.dart';

class CatalogItem {
  CatalogItem({
    required this.id,
    required this.ownerType,
    required this.name,
    this.category,
    this.categoryId,
    this.description,
    this.price,
    this.unit,
  });
  final String id;
  final String ownerType;
  final String name;
  final String? category; // legacy free-text
  final String? categoryId; // new FK
  final String? description;
  final num? price;
  final String? unit;

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
        id: j['id'] as String,
        ownerType: j['owner_type'] as String,
        name: j['name'] as String,
        category: j['category'] as String?,
        categoryId: j['category_id'] as String?,
        description: j['description'] as String?,
        price: j['price'] == null ? null : (j['price'] as num),
        unit: j['unit'] as String?,
      );
}

final _catalogProvider = FutureProvider.autoDispose
    .family<List<CatalogItem>, String>((ref, ownerType) async {
  final rows = await SupabaseService.client
      .from('catalog_items')
      .select()
      .eq('owner_type', ownerType)
      .order('category');
  return rows.map((r) => CatalogItem.fromJson(r)).toList();
});

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  String _ownerType = 'ours';
  String? _categoryId; // null = "All"

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_catalogProvider(_ownerType));
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0.5,
        title: const Text('Catalogs',
            style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                        value: 'ours',
                        label: Text('Our catalog'),
                        icon: Icon(Icons.inventory_2_outlined, size: 16)),
                    ButtonSegment(
                        value: 'supplier',
                        label: Text('Raw materials'),
                        icon: Icon(Icons.precision_manufacturing_outlined,
                            size: 16)),
                  ],
                  selected: {_ownerType},
                  onSelectionChanged: (s) => setState(() {
                    _ownerType = s.first;
                    _categoryId = null;
                  }),
                ),
              ),
              CategoryChipsRow(
                scope: CategoryScope.catalog,
                selectedId: _categoryId,
                onSelected: (id) => setState(() => _categoryId = id),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showItemSheet(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add item'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(_catalogProvider(_ownerType))),
        data: (allItems) {
          final items = _categoryId == null
              ? allItems
              : allItems.where((it) => it.categoryId == _categoryId).toList();
          if (items.isEmpty) {
            return EmptyView(
              title: allItems.isEmpty
                  ? (_ownerType == 'ours'
                      ? 'No catalog items yet'
                      : 'No raw materials yet')
                  : 'No matches',
              subtitle: allItems.isEmpty
                  ? 'Add your first item — attach PDFs or images later.'
                  : 'No items in this category yet.',
              action: FilledButton.icon(
                onPressed: () => _showItemSheet(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add item'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(_catalogProvider(_ownerType)),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _CatalogCard(
                item: items[i],
                onTap: () => _showItemSheet(existing: items[i]),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showItemSheet({CatalogItem? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CatalogItemSheet(
        ownerType: _ownerType,
        existing: existing,
      ),
    );
    if (saved == true) ref.invalidate(_catalogProvider(_ownerType));
  }
}

// ────────────────────────────────────────────────────────────
// List card
// ────────────────────────────────────────────────────────────

class _CatalogCard extends ConsumerWidget {
  const _CatalogCard({required this.item, required this.onTap});
  final CatalogItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final countKey = (entityType: 'catalog_item', entityId: item.id);
    final countAsync = ref.watch(attachmentCountProvider(countKey));

    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  if (item.price != null)
                    Text(
                      '${formatINR(item.price)}${item.unit == null ? '' : ' / ${item.unit}'}',
                      style: TextStyle(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: scheme.onSurface,
                      ),
                    ),
                ],
              ),
              if ((item.description?.isNotEmpty ?? false)) ...[
                const SizedBox(height: 4),
                Text(
                  item.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
              if (item.categoryId != null) ...[
                const SizedBox(height: 6),
                Consumer(builder: (context, ref, _) {
                  final cat = ref.watch(categoryByIdProvider(item.categoryId!));
                  if (cat == null) return const SizedBox.shrink();
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      cat.name,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  );
                }),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  countAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (n) => _AttachmentBadge(count: n),
                  ),
                  const Spacer(),
                  Icon(Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachmentBadge extends StatelessWidget {
  const _AttachmentBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasFiles = count > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: hasFiles
            ? scheme.primaryContainer.withValues(alpha: 0.6)
            : scheme.surfaceContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasFiles
                ? Icons.attach_file_rounded
                : Icons.attach_file_outlined,
            size: 12,
            color: hasFiles ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            hasFiles ? '$count file${count == 1 ? '' : 's'}' : 'No files',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: hasFiles ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────
// Item sheet (create + edit, with attachments)
// ────────────────────────────────────────────────────────────

class _CatalogItemSheet extends ConsumerStatefulWidget {
  const _CatalogItemSheet({required this.ownerType, this.existing});
  final String ownerType;
  final CatalogItem? existing;

  @override
  ConsumerState<_CatalogItemSheet> createState() => _CatalogItemSheetState();
}

class _CatalogItemSheetState extends ConsumerState<_CatalogItemSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _unit;
  String? _categoryId;
  bool _saving = false;
  bool _deleting = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _description = TextEditingController(text: e?.description ?? '');
    _price = TextEditingController(
      text: e?.price == null
          ? ''
          : e!.price!
              .toStringAsFixed(e.price! % 1 == 0 ? 0 : 2),
    );
    _unit = TextEditingController(text: e?.unit ?? '');
    _categoryId = e?.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final picked = await showCategoryPickerSheet(
      context: context,
      scope: CategoryScope.catalog,
      selectedId: _categoryId,
    );
    if (picked != null) {
      setState(() => _categoryId = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final payload = {
        'owner_type': widget.ownerType,
        'name': _name.text.trim(),
        'category_id': _categoryId,
        'description': _description.text.trim().isEmpty
            ? null
            : _description.text.trim(),
        'price': num.tryParse(_price.text.trim().replaceAll(',', '')),
        'unit': _unit.text.trim().isEmpty ? null : _unit.text.trim(),
      };
      if (_isEdit) {
        await SupabaseService.client
            .from('catalog_items')
            .update(payload)
            .eq('id', widget.existing!.id);
      } else {
        await SupabaseService.client.from('catalog_items').insert(payload);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Delete this item?'),
          content: const Text(
              'The item and all its attached files will be removed. This cannot be undone.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: errorColor),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    setState(() => _deleting = true);
    try {
      // Remove attached files first.
      final attachments = await ref.read(filesRepoProvider).listFor(
            entityType: 'catalog_item',
            entityId: widget.existing!.id,
          );
      for (final a in attachments) {
        await ref.read(filesRepoProvider).delete(a);
      }
      await SupabaseService.client
          .from('catalog_items')
          .delete()
          .eq('id', widget.existing!.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final kindLabel =
        widget.ownerType == 'ours' ? 'Catalog item' : 'Raw material';

    return DraggableScrollableSheet(
      initialChildSize: _isEdit ? 0.92 : 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, controller) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _isEdit ? kindLabel : 'New $kindLabel',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                ),
                          ),
                          if (_isEdit) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.existing!.name,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_isEdit)
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: _deleting ? null : _delete,
                        icon: _deleting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(Icons.delete_outline_rounded,
                                color: scheme.error),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    TextField(
                      controller: _name,
                      autofocus: !_isEdit,
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _CategoryPickerTile(
                      categoryId: _categoryId,
                      onTap: _pickCategory,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _description,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _price,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Price',
                              prefixText: '₹  ',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _unit,
                            decoration: const InputDecoration(
                              labelText: 'Unit',
                              hintText: 'kg, pc…',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_isEdit) ...[
                      const SizedBox(height: 24),
                      FileAttachmentsSection(
                        entityType: 'catalog_item',
                        entityId: widget.existing!.id,
                      ),
                    ] else ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color:
                                  scheme.outlineVariant.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 16, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Save the item to start attaching PDFs, images and other files.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(
                            _isEdit ? 'Save changes' : 'Create item',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable tile that opens the category picker and shows the current pick.
/// Lives here because catalog + gift screens both use the same shape.
class _CategoryPickerTile extends ConsumerWidget {
  const _CategoryPickerTile({required this.categoryId, required this.onTap});
  final String? categoryId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final name = categoryId == null
        ? null
        : ref.watch(categoryByIdProvider(categoryId!))?.name;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(Icons.label_outline_rounded,
                size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name ?? 'Choose a category',
                style: TextStyle(
                  color: name == null
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                  fontWeight: name == null ? FontWeight.w400 : FontWeight.w600,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

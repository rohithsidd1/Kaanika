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

class Gift {
  Gift({
    required this.id,
    required this.name,
    this.category,
    this.categoryId,
    this.description,
    this.notes,
    this.price,
    this.occasion,
  });
  final String id;
  final String name;
  final String? category; // legacy free-text
  final String? categoryId; // new FK
  final String? description;
  final String? notes;
  final num? price;
  final String? occasion;

  factory Gift.fromJson(Map<String, dynamic> j) => Gift(
        id: j['id'] as String,
        name: j['name'] as String,
        category: j['category'] as String?,
        categoryId: j['category_id'] as String?,
        description: j['description'] as String?,
        notes: j['notes'] as String?,
        price: j['price'] == null ? null : (j['price'] as num),
        occasion: j['occasion'] as String?,
      );
}

final _giftsProvider = FutureProvider.autoDispose<List<Gift>>((ref) async {
  final rows = await SupabaseService.client
      .from('gifts')
      .select()
      .order('name');
  return rows.map((r) => Gift.fromJson(r)).toList();
});

class GiftsScreen extends ConsumerStatefulWidget {
  const GiftsScreen({super.key});
  @override
  ConsumerState<GiftsScreen> createState() => _GiftsScreenState();
}

class _GiftsScreenState extends ConsumerState<GiftsScreen> {
  String? _categoryId; // null = "All"

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(_giftsProvider);
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('Gifts',
            style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0.5,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: CategoryChipsRow(
            scope: CategoryScope.gift,
            selectedId: _categoryId,
            onSelected: (id) => setState(() => _categoryId = id),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showGiftSheet(),
        icon: const Icon(Icons.card_giftcard),
        label: const Text('Add gift'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (all) {
          final gifts = _categoryId == null
              ? all
              : all.where((g) => g.categoryId == _categoryId).toList();
          if (gifts.isEmpty) {
            return EmptyView(
              title: all.isEmpty ? 'No gifts in inventory' : 'No matches',
              subtitle: all.isEmpty
                  ? 'Add gift types by category, attach PDFs and notes.'
                  : 'No gifts in this category yet.',
              action: FilledButton.icon(
                onPressed: _showGiftSheet,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add gift'),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            itemCount: gifts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _GiftCard(
              gift: gifts[i],
              onTap: () => _showGiftSheet(existing: gifts[i]),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showGiftSheet({Gift? existing}) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _GiftSheet(
        existing: existing,
        initialCategoryId: _categoryId,
      ),
    );
    if (changed == true) ref.invalidate(_giftsProvider);
  }
}

// ────────────────────────────────────────────────────────────
// Gift card
// ────────────────────────────────────────────────────────────
class _GiftCard extends ConsumerWidget {
  const _GiftCard({required this.gift, required this.onTap});
  final Gift gift;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final countKey = (entityType: 'gift', entityId: gift.id);
    final countAsync = ref.watch(attachmentCountProvider(countKey));
    final category = gift.categoryId == null
        ? null
        : ref.watch(categoryByIdProvider(gift.categoryId!));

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
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.card_giftcard_rounded,
                        size: 18, color: scheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      gift.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  if (gift.price != null)
                    Text(
                      formatINR(gift.price),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              if ((gift.description?.isNotEmpty ?? false) ||
                  (gift.occasion?.isNotEmpty ?? false)) ...[
                const SizedBox(height: 6),
                Text(
                  [gift.occasion, gift.description]
                      .whereType<String>()
                      .where((s) => s.isNotEmpty)
                      .join('  ·  '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  if (category != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        category.name,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  countAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (n) => n > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.attach_file_rounded,
                                    size: 12, color: scheme.onSurfaceVariant),
                                const SizedBox(width: 3),
                                Text('$n',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: scheme.onSurfaceVariant)),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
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

// ────────────────────────────────────────────────────────────
// Gift create / edit sheet (with attachments + notes)
// ────────────────────────────────────────────────────────────
class _GiftSheet extends ConsumerStatefulWidget {
  const _GiftSheet({this.existing, this.initialCategoryId});
  final Gift? existing;
  final String? initialCategoryId;

  @override
  ConsumerState<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends ConsumerState<_GiftSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _notes;
  late final TextEditingController _price;
  late final TextEditingController _occasion;
  String? _categoryId;
  bool _saving = false;
  bool _deleting = false;
  String? _entityId; // assigned after save (or from existing) for attachments

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _description = TextEditingController(text: e?.description ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _price = TextEditingController(
      text: e?.price == null
          ? ''
          : e!.price!.toStringAsFixed(e.price! % 1 == 0 ? 0 : 2),
    );
    _occasion = TextEditingController(text: e?.occasion ?? '');
    _categoryId = e?.categoryId ?? widget.initialCategoryId;
    _entityId = e?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _notes.dispose();
    _price.dispose();
    _occasion.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final picked = await showCategoryPickerSheet(
      context: context,
      scope: CategoryScope.gift,
      selectedId: _categoryId,
    );
    if (picked != null) {
      setState(() => _categoryId = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final payload = {
        'name': _name.text.trim(),
        'category_id': _categoryId,
        'description': _description.text.trim().isEmpty
            ? null
            : _description.text.trim(),
        'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        'occasion': _occasion.text.trim().isEmpty
            ? null
            : _occasion.text.trim(),
        'price': num.tryParse(_price.text.trim().replaceAll(',', '')),
      };
      if (_isEdit) {
        await SupabaseService.client
            .from('gifts')
            .update(payload)
            .eq('id', widget.existing!.id);
      } else {
        final row = await SupabaseService.client
            .from('gifts')
            .insert(payload)
            .select('id')
            .single();
        // Capture the new id so file attachments can be uploaded right away.
        setState(() => _entityId = row['id'] as String);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (_entityId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Delete this gift?'),
          content: const Text(
              'The gift and its attached files will be removed. This cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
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
      await SupabaseService.client.from('gifts').delete().eq('id', _entityId!);
      if (mounted) Navigator.of(context).pop(true);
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
    final categoryName = _categoryId == null
        ? null
        : ref.watch(categoryByIdProvider(_categoryId!))?.name;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.6,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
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
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                child: Row(
                  children: [
                    Icon(Icons.card_giftcard_rounded, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isEdit ? 'Edit gift' : 'New gift',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (_isEdit)
                      IconButton(
                        tooltip: 'Delete',
                        icon: _deleting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(Icons.delete_outline_rounded,
                                color: scheme.error),
                        onPressed: _deleting ? null : _delete,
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
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _pickCategory,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border:
                              Border.all(color: scheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.label_outline_rounded,
                                size: 18, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                categoryName ?? 'Choose a category',
                                style: TextStyle(
                                  color: categoryName == null
                                      ? scheme.onSurfaceVariant
                                      : scheme.onSurface,
                                  fontWeight: categoryName == null
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded,
                                color: scheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _price,
                            keyboardType:
                                const TextInputType.numberWithOptions(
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
                          flex: 3,
                          child: TextField(
                            controller: _occasion,
                            decoration: const InputDecoration(
                              labelText: 'Occasion',
                              hintText: 'wedding, diwali…',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _description,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Short description',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _notes,
                      minLines: 3,
                      maxLines: 8,
                      decoration: const InputDecoration(
                        labelText: 'Notes (packaging, tiers, anything)',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Attachments only appear once we have an id to attach to.
                    if (_entityId != null) ...[
                      const Text('Attachments',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8)),
                      const SizedBox(height: 8),
                      FileAttachmentsSection(
                        entityType: 'gift',
                        entityId: _entityId!,
                      ),
                    ] else
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline,
                                size: 16, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Save once, then upload images / PDFs.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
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
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(_isEdit ? 'Save changes' : 'Create gift'),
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

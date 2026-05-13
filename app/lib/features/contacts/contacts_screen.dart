import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform.dart';
import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';
import '../categories/categories_repository.dart';
import '../categories/category_chips_row.dart';
import '../categories/category_model.dart';
import '../categories/category_picker_sheet.dart';

class Contact {
  Contact({
    required this.id,
    required this.type,
    required this.name,
    this.company,
    this.phone,
    this.email,
    this.categoryId,
  });
  final String id;
  final String type;
  final String name;
  final String? company;
  final String? phone;
  final String? email;
  final String? categoryId;

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        id: j['id'] as String,
        type: j['type'] as String,
        name: j['name'] as String,
        company: j['company'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        categoryId: j['category_id'] as String?,
      );
}

final _contactsByTypeProvider =
    FutureProvider.autoDispose.family<List<Contact>, String>((ref, type) async {
  final rows = await SupabaseService.client
      .from('contacts')
      .select()
      .eq('type', type)
      .order('name');
  return rows.map((r) => Contact.fromJson(r)).toList();
});

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});
  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  String _type = 'client';
  String? _categoryId; // null = "All"

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_contactsByTypeProvider(_type));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'client', label: Text('Clients')),
                    ButtonSegment(value: 'supplier', label: Text('Suppliers')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() {
                    _type = s.first;
                    _categoryId = null;
                  }),
                ),
              ),
              CategoryChipsRow(
                scope: CategoryScope.contact,
                selectedId: _categoryId,
                onSelected: (id) => setState(() => _categoryId = id),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addContact,
        icon: const Icon(Icons.person_add),
        label: const Text('Add'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (list) {
          final filtered = _categoryId == null
              ? list
              : list.where((c) => c.categoryId == _categoryId).toList();
          if (filtered.isEmpty) {
            return EmptyView(
              title: list.isEmpty ? 'No ${_type}s yet' : 'No matches',
              subtitle: list.isEmpty
                  ? 'Add your first $_type contact.'
                  : 'No $_type in this category yet.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _ContactCard(
              contact: filtered[i],
              onEdit: () => _editContact(filtered[i]),
            ),
          );
        },
      ),
    );
  }

  Future<void> _addContact() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ContactSheet(
        type: _type,
        initialCategoryId: _categoryId,
      ),
    );
    if (saved == true) ref.invalidate(_contactsByTypeProvider(_type));
  }

  Future<void> _editContact(Contact contact) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ContactSheet(type: contact.type, existing: contact),
    );
    if (saved == true) ref.invalidate(_contactsByTypeProvider(_type));
  }
}

// ────────────────────────────────────────────────────────────
// Contact card
// ────────────────────────────────────────────────────────────
class _ContactCard extends ConsumerWidget {
  const _ContactCard({required this.contact, required this.onEdit});
  final Contact contact;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final canCall =
        isMobilePlatform && (contact.phone?.trim().isNotEmpty ?? false);
    final category = contact.categoryId == null
        ? null
        : ref.watch(categoryByIdProvider(contact.categoryId!));
    return Card(
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              CircleAvatar(child: Text(contact.name[0].toUpperCase())),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            contact.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (category != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer
                                  .withValues(alpha: 0.6),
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
                      ],
                    ),
                    if ([contact.company, contact.phone, contact.email]
                        .whereType<String>()
                        .where((s) => s.isNotEmpty)
                        .isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        [contact.company, contact.phone, contact.email]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (canCall)
                IconButton.filledTonal(
                  tooltip: 'Call ${contact.phone}',
                  onPressed: () => dialPhone(context, contact.phone!),
                  icon: const Icon(Icons.call_rounded, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────
// Add / edit contact sheet
// ────────────────────────────────────────────────────────────
class _ContactSheet extends ConsumerStatefulWidget {
  const _ContactSheet({
    required this.type,
    this.existing,
    this.initialCategoryId,
  });
  final String type;
  final Contact? existing;
  final String? initialCategoryId;

  @override
  ConsumerState<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends ConsumerState<_ContactSheet> {
  late final TextEditingController _name;
  late final TextEditingController _company;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  String? _categoryId;
  bool _saving = false;
  bool _deleting = false;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _company = TextEditingController(text: e?.company ?? '');
    _phone = TextEditingController(text: e?.phone ?? '');
    _email = TextEditingController(text: e?.email ?? '');
    _categoryId = e?.categoryId ?? widget.initialCategoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _company.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final picked = await showCategoryPickerSheet(
      context: context,
      scope: CategoryScope.contact,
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
      final body = {
        'type': widget.type,
        'name': _name.text.trim(),
        'company':
            _company.text.trim().isEmpty ? null : _company.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'category_id': _categoryId,
      };
      if (_isNew) {
        await SupabaseService.client.from('contacts').insert(body);
      } else {
        await SupabaseService.client
            .from('contacts')
            .update(body)
            .eq('id', widget.existing!.id);
      }
      if (mounted) Navigator.of(context).pop(true);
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
    if (_isNew) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Delete this contact?'),
          content: Text('"${widget.existing!.name}" will be removed. This cannot be undone.'),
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
      await SupabaseService.client
          .from('contacts')
          .delete()
          .eq('id', widget.existing!.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Delete failed: $e')));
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
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.person_outline_rounded, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _isNew ? 'New ${widget.type}' : 'Edit ${widget.type}',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (!_isNew)
                    IconButton(
                      tooltip: 'Delete',
                      icon: _deleting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.delete_outline_rounded,
                              color: scheme.error),
                      onPressed: _deleting ? null : _delete,
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    autofocus: _isNew,
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _company,
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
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
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(_isNew ? 'Save' : 'Save changes'),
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

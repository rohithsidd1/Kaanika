import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';

class CatalogItem {
  CatalogItem({
    required this.id,
    required this.ownerType,
    required this.name,
    this.category,
    this.description,
    this.price,
    this.unit,
  });
  final String id;
  final String ownerType;
  final String name;
  final String? category;
  final String? description;
  final num? price;
  final String? unit;

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
        id: j['id'] as String,
        ownerType: j['owner_type'] as String,
        name: j['name'] as String,
        category: j['category'] as String?,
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

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_catalogProvider(_ownerType));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catalogs'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ours', label: Text('Our catalog')),
                ButtonSegment(
                    value: 'supplier', label: Text('Raw materials')),
              ],
              selected: {_ownerType},
              onSelectionChanged: (s) => setState(() => _ownerType = s.first),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addItem,
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyView(
              title: 'No items yet',
              subtitle: 'Add your first catalog entry.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final it = items[i];
              return Card(
                child: ListTile(
                  title: Text(it.name),
                  subtitle: Text([it.category, it.description]
                      .whereType<String>()
                      .join(' · ')),
                  trailing: Text(
                    formatINR(it.price),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addItem() async {
    final name = TextEditingController();
    final category = TextEditingController();
    final price = TextEditingController();
    final unit = TextEditingController();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) {
        final bottom = MediaQuery.of(context).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New catalog item',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: category,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: price,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration: const InputDecoration(labelText: 'Price ₹'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: unit,
                      decoration: const InputDecoration(
                          labelText: 'Unit (kg, pc...)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Builder(builder: (innerCtx) {
                return FilledButton(
                  onPressed: () async {
                    if (name.text.trim().isEmpty) return;
                    await SupabaseService.client.from('catalog_items').insert({
                      'owner_type': _ownerType,
                      'name': name.text.trim(),
                      'category': category.text.trim().isEmpty
                          ? null
                          : category.text.trim(),
                      'price': num.tryParse(price.text.trim()),
                      'unit':
                          unit.text.trim().isEmpty ? null : unit.text.trim(),
                    });
                    if (innerCtx.mounted) Navigator.pop(innerCtx, true);
                  },
                  child: const Text('Save'),
                );
              }),
            ],
          ),
        );
      },
    );
    if (saved == true) ref.invalidate(_catalogProvider(_ownerType));
  }
}

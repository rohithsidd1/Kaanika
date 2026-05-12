import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';

class Gift {
  Gift({
    required this.id,
    required this.name,
    this.category,
    this.description,
    this.price,
    this.occasion,
  });
  final String id;
  final String name;
  final String? category;
  final String? description;
  final num? price;
  final String? occasion;

  factory Gift.fromJson(Map<String, dynamic> j) => Gift(
        id: j['id'] as String,
        name: j['name'] as String,
        category: j['category'] as String?,
        description: j['description'] as String?,
        price: j['price'] == null ? null : (j['price'] as num),
        occasion: j['occasion'] as String?,
      );
}

final _giftsProvider = FutureProvider.autoDispose<List<Gift>>((ref) async {
  final rows = await SupabaseService.client
      .from('gifts')
      .select()
      .order('category')
      .order('name');
  return rows.map((r) => Gift.fromJson(r)).toList();
});

class GiftsScreen extends ConsumerWidget {
  const GiftsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_giftsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Gifts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addGift(context, ref),
        icon: const Icon(Icons.card_giftcard),
        label: const Text('Add gift'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (gifts) {
          if (gifts.isEmpty) {
            return const EmptyView(
              title: 'No gifts in inventory',
              subtitle: 'Add gift types by category and occasion.',
            );
          }
          final grouped = <String, List<Gift>>{};
          for (final g in gifts) {
            grouped.putIfAbsent(g.category ?? 'Other', () => []).add(g);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              for (final entry in grouped.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 0, 8),
                  child: Text(
                    entry.key,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                for (final g in entry.value)
                  Card(
                    child: ListTile(
                      title: Text(g.name),
                      subtitle: Text([g.occasion, g.description]
                          .whereType<String>()
                          .join(' · ')),
                      trailing: Text(
                        formatINR(g.price),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _addGift(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final category = TextEditingController();
    final occasion = TextEditingController();
    final price = TextEditingController();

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
              Text('New gift',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: category,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        hintText: 'corporate, wedding, festival',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: occasion,
                      decoration:
                          const InputDecoration(labelText: 'Occasion'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: price,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Price ₹'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () async {
                  if (name.text.trim().isEmpty) return;
                  await SupabaseService.client.from('gifts').insert({
                    'name': name.text.trim(),
                    'category': category.text.trim().isEmpty
                        ? null
                        : category.text.trim(),
                    'occasion': occasion.text.trim().isEmpty
                        ? null
                        : occasion.text.trim(),
                    'price': num.tryParse(price.text.trim()),
                  });
                  if (context.mounted) Navigator.pop(context, true);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );
    if (saved == true) ref.invalidate(_giftsProvider);
  }
}

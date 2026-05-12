import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';

class Contact {
  Contact({
    required this.id,
    required this.type,
    required this.name,
    this.company,
    this.phone,
    this.email,
  });
  final String id;
  final String type;
  final String name;
  final String? company;
  final String? phone;
  final String? email;

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        id: j['id'] as String,
        type: j['type'] as String,
        name: j['name'] as String,
        company: j['company'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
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

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_contactsByTypeProvider(_type));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'client', label: Text('Clients')),
                ButtonSegment(value: 'supplier', label: Text('Suppliers')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addContact(),
        icon: const Icon(Icons.person_add),
        label: const Text('Add'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (list) {
          if (list.isEmpty) {
            return EmptyView(
              title: 'No ${_type}s yet',
              subtitle: 'Add your first $_type contact.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final c = list[i];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text(c.name[0].toUpperCase())),
                  title: Text(c.name),
                  subtitle: Text([c.company, c.phone, c.email]
                      .whereType<String>()
                      .join(' · ')),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addContact() async {
    final name = TextEditingController();
    final company = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(builder: (context, setState) {
        final bottom = MediaQuery.of(context).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New $_type',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: company,
                decoration: const InputDecoration(labelText: 'Company'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () async {
                  if (name.text.trim().isEmpty) return;
                  await SupabaseService.client.from('contacts').insert({
                    'type': _type,
                    'name': name.text.trim(),
                    'company':
                        company.text.trim().isEmpty ? null : company.text.trim(),
                    'phone':
                        phone.text.trim().isEmpty ? null : phone.text.trim(),
                    'email':
                        email.text.trim().isEmpty ? null : email.text.trim(),
                  });
                  if (context.mounted) Navigator.pop(context, true);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      }),
    );
    if (saved == true) ref.invalidate(_contactsByTypeProvider(_type));
  }
}

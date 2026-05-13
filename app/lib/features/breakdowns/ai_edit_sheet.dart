import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';
import '../projects/project_stats_provider.dart';

/// `smart` = ops-based edit (update / add / delete existing rows).
/// `rebuild` = wipe the breakdown and regenerate from scratch.
enum AiEditMode { smart, rebuild }

Future<void> showAiEditSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String breakdownId,
  required String projectId,
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) =>
        _AiEditSheet(breakdownId: breakdownId, projectId: projectId),
  );
}

class _AiEditSheet extends ConsumerStatefulWidget {
  const _AiEditSheet({required this.breakdownId, required this.projectId});
  final String breakdownId;
  final String projectId;

  @override
  ConsumerState<_AiEditSheet> createState() => _AiEditSheetState();
}

class _AiEditSheetState extends ConsumerState<_AiEditSheet> {
  final _prompt = TextEditingController();
  AiEditMode _mode = AiEditMode.smart;
  bool _busy = false;
  String? _error;

  static const _smartExamples = [
    'Change baskets cost to ₹70,000',
    'Rename "Cost" to "Materials"',
    'Add catering ₹30,000 to Cost',
    'Remove the Bags item',
    'Increase Pearls Belts by 15%',
    'Add 18% GST as a formula on Cost',
    'Drop the duplicate Total Revenue & Total Cost rows',
  ];

  static const _rebuildExamples = [
    'Wedding for 200 guests: catering, decoration, photography, venue',
    'Diwali corporate gifting: 100 boxes with chocolates, dryfruits, packaging',
    'Birthday event: cake, decor, DJ, venue rental',
  ];

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_prompt.text.trim().isEmpty) return;

    if (_mode == AiEditMode.rebuild) {
      final confirmed = await _confirmRebuild();
      if (confirmed != true) return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await SupabaseService.client.functions.invoke(
        'ai-generate-breakdown',
        body: {
          'breakdown_id': widget.breakdownId,
          'project_id': widget.projectId,
          'prompt': _prompt.text.trim(),
          'mode': _mode == AiEditMode.smart ? 'edit' : 'replace',
        },
      );

      final data = res.data;
      if (data is Map && data['error'] != null) {
        throw Exception(data['error']);
      }

      // Surface "no changes" feedback when the AI returned an empty op list.
      if (_mode == AiEditMode.smart &&
          data is Map &&
          data['applied'] is int &&
          data['applied'] == 0) {
        setState(() => _error =
            "AI didn't see anything to change. Try rephrasing — e.g. \"set Baskets to ₹70000\".");
        return;
      }

      // Project rollup numbers depend on breakdowns/nodes — refresh them.
      ref.invalidate(projectSummariesProvider);

      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirmRebuild() {
    // Use the dialog builder's context for the dialog's own Navigator.pop —
    // capturing State.context in the onPressed closures causes "widget
    // unmounted" crashes when realtime re-paint detaches the State briefly.
    return showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Rebuild from scratch?'),
          content: const Text(
            'Every existing row in this breakdown will be deleted and replaced with a fresh tree generated from your prompt. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: errorColor),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Rebuild'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final examples =
        _mode == AiEditMode.smart ? _smartExamples : _rebuildExamples;
    final hintText = _mode == AiEditMode.smart
        ? 'e.g. Change baskets cost to ₹70,000'
        : 'e.g. Wedding for 200 guests: catering, decor, photography';
    final subtitle = _mode == AiEditMode.smart
        ? 'Update values, rename rows, add new line items, or remove rows — describe the change in plain English. Existing data stays.'
        : 'Deletes every row in this breakdown and regenerates a fresh tree. Use only when you want to start over.';

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.auto_awesome_rounded,
                          color: scheme.primary, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Text('Edit with AI',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            )),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  children: [
                    SegmentedButton<AiEditMode>(
                      segments: const [
                        ButtonSegment(
                          value: AiEditMode.smart,
                          label: Text('Smart edit'),
                          icon: Icon(Icons.tune_rounded, size: 16),
                        ),
                        ButtonSegment(
                          value: AiEditMode.rebuild,
                          label: Text('Rebuild'),
                          icon: Icon(Icons.refresh_rounded, size: 16),
                        ),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (s) {
                        setState(() {
                          _mode = s.first;
                          _error = null;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: _mode == AiEditMode.rebuild
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                        fontWeight: _mode == AiEditMode.rebuild
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _prompt,
                      autofocus: true,
                      minLines: 2,
                      maxLines: 6,
                      decoration: InputDecoration(
                        labelText: 'What would you like to change?',
                        hintText: hintText,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'EXAMPLES',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final ex in examples)
                          ActionChip(
                            label: Text(ex),
                            onPressed: () => setState(() {
                              _prompt.text = ex;
                              _prompt.selection = TextSelection.collapsed(
                                  offset: ex.length);
                            }),
                          ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 18, color: scheme.error),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: scheme.onErrorContainer,
                                  fontSize: 13,
                                  height: 1.35,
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
              Padding(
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
                        onPressed: _busy ? null : () => Navigator.pop(context),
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
                          backgroundColor: _mode == AiEditMode.rebuild
                              ? scheme.error
                              : null,
                        ),
                        onPressed: _busy ? null : _run,
                        icon: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : Icon(
                                _mode == AiEditMode.smart
                                    ? Icons.auto_awesome_rounded
                                    : Icons.refresh_rounded,
                                size: 18,
                              ),
                        label: Text(
                          _busy
                              ? 'Working…'
                              : _mode == AiEditMode.smart
                                  ? 'Apply changes'
                                  : 'Rebuild',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

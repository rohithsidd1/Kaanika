import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'files_repository.dart';

/// Reusable section that lists attachments for an entity, lets the user
/// upload more files, preview images inline, and open PDFs / other files
/// externally. Drop it into any detail sheet.
class FileAttachmentsSection extends ConsumerWidget {
  const FileAttachmentsSection({
    super.key,
    required this.entityType,
    required this.entityId,
  });

  final String entityType;
  final String entityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (entityType: entityType, entityId: entityId);
    final async = ref.watch(attachmentsProvider(key));
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.attach_file_rounded,
                size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(
              'ATTACHMENTS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            async.maybeWhen(
              data: (list) => Text(
                list.isEmpty ? '' : '${list.length}',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant),
              ),
              orElse: () => const SizedBox.shrink(),
            ),
          ],
        ),
        const SizedBox(height: 10),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (e, _) => _ErrorTile(
            message: e.toString(),
            onRetry: () => ref.invalidate(attachmentsProvider(key)),
          ),
          data: (list) {
            if (list.isEmpty) {
              return _EmptyCard(onPick: () => _pickAndUpload(context, ref));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final a in list) ...[
                  _AttachmentTile(
                    attachment: a,
                    onOpen: () => _open(context, a),
                    onDelete: () => _confirmDelete(context, ref, a),
                  ),
                  const SizedBox(height: 8),
                ],
                _AddButton(onTap: () => _pickAndUpload(context, ref)),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _pickAndUpload(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: true,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final repo = ref.read(filesRepoProvider);
    final key = (entityType: entityType, entityId: entityId);

    // Show progress overlay.
    if (context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
    }

    try {
      for (final f in result.files) {
        if (f.bytes == null) continue;
        await repo.upload(
          entityType: entityType,
          entityId: entityId,
          filename: f.name,
          bytes: f.bytes!,
          mimeType: _guessMime(f.name),
        );
      }
      ref.invalidate(attachmentsProvider(key));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    } finally {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Attachment a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Remove this file?'),
          content: Text(a.filename),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: errorColor),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    try {
      await ref.read(filesRepoProvider).delete(a);
      ref.invalidate(attachmentsProvider(
          (entityType: entityType, entityId: entityId)));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Remove failed: $e')),
        );
      }
    }
  }

  Future<void> _open(BuildContext context, Attachment a) async {
    if (a.kind == AttachmentKind.image) {
      await showDialog(
        context: context,
        barrierColor: Colors.black87,
        builder: (_) => _ImagePreviewDialog(attachment: a),
      );
      return;
    }
    final uri = Uri.parse(a.publicUrl);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open file")),
      );
    }
  }
}

String? _guessMime(String filename) {
  final ext = filename.toLowerCase().split('.').last;
  return switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'csv' => 'text/csv',
    'xls' => 'application/vnd.ms-excel',
    'xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'doc' => 'application/msword',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'txt' => 'text/plain',
    'md' => 'text/markdown',
    'zip' => 'application/zip',
    _ => null,
  };
}

// ────────────────────────────────────────────────────────────
// Tiles
// ────────────────────────────────────────────────────────────

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({
    required this.attachment,
    required this.onOpen,
    required this.onDelete,
  });
  final Attachment attachment;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
          child: Row(
            children: [
              _Thumb(attachment: attachment),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      attachment.filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        _kindLabel(attachment.kind),
                        if (attachment.sizeBytes != null)
                          formatFileSize(attachment.sizeBytes),
                      ].where((s) => s.isNotEmpty).join('  ·  '),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Open',
                onPressed: onOpen,
                icon: Icon(
                  attachment.kind == AttachmentKind.image
                      ? Icons.zoom_out_map_rounded
                      : Icons.open_in_new_rounded,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: scheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.attachment});
  final Attachment attachment;

  IconData _icon() => switch (attachment.kind) {
        AttachmentKind.image => Icons.image_outlined,
        AttachmentKind.pdf => Icons.picture_as_pdf_rounded,
        AttachmentKind.sheet => Icons.grid_on_rounded,
        AttachmentKind.doc => Icons.description_outlined,
        AttachmentKind.archive => Icons.folder_zip_outlined,
        AttachmentKind.other => Icons.insert_drive_file_outlined,
      };

  Color _tint(ColorScheme scheme) => switch (attachment.kind) {
        AttachmentKind.image => scheme.primary,
        AttachmentKind.pdf => const Color(0xFFD93B3B),
        AttachmentKind.sheet => const Color(0xFF1B8754),
        AttachmentKind.doc => scheme.tertiary,
        AttachmentKind.archive => scheme.secondary,
        AttachmentKind.other => scheme.onSurfaceVariant,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (attachment.kind == AttachmentKind.image) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 44,
          height: 44,
          child: CachedNetworkImage(
            imageUrl: attachment.publicUrl,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(color: scheme.surfaceContainer),
            errorWidget: (_, __, ___) => Container(
              color: scheme.surfaceContainerHighest,
              child: const Icon(Icons.broken_image_outlined, size: 18),
            ),
          ),
        ),
      );
    }
    final tint = _tint(scheme);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(_icon(), size: 22, color: tint),
    );
  }
}

String _kindLabel(AttachmentKind k) => switch (k) {
      AttachmentKind.image => 'Image',
      AttachmentKind.pdf => 'PDF',
      AttachmentKind.sheet => 'Spreadsheet',
      AttachmentKind.doc => 'Document',
      AttachmentKind.archive => 'Archive',
      AttachmentKind.other => 'File',
    };

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.onPick});
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.upload_file_rounded,
                  size: 20, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Attach a file',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'PDFs, images, spreadsheets — anything.',
                    style: TextStyle(
                        fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.add_rounded, size: 18),
      label: const Text('Add another file'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _ErrorTile extends StatelessWidget {
  const _ErrorTile({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: TextStyle(fontSize: 12, color: scheme.onErrorContainer)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _ImagePreviewDialog extends StatelessWidget {
  const _ImagePreviewDialog({required this.attachment});
  final Attachment attachment;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5,
                child: CachedNetworkImage(
                  imageUrl: attachment.publicUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const CircularProgressIndicator(),
                  errorWidget: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white,
                    size: 64,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                ),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                ),
                tooltip: 'Open in browser',
                onPressed: () =>
                    launchUrl(Uri.parse(attachment.publicUrl),
                        mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new_rounded,
                    color: Colors.white),
              ),
            ),
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  attachment.filename,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

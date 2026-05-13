import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_client.dart';

/// Metadata for an uploaded attachment.
class Attachment {
  Attachment({
    required this.id,
    required this.bucket,
    required this.path,
    required this.filename,
    this.mimeType,
    this.sizeBytes,
    this.entityType,
    this.entityId,
    required this.createdAt,
  });

  final String id;
  final String bucket;
  final String path;
  final String filename;
  final String? mimeType;
  final int? sizeBytes;
  final String? entityType;
  final String? entityId;
  final DateTime createdAt;

  /// Public URL — works because the `attachments` bucket is public.
  String get publicUrl =>
      SupabaseService.client.storage.from(bucket).getPublicUrl(path);

  AttachmentKind get kind {
    final lower = filename.toLowerCase();
    final ext = lower.contains('.') ? lower.split('.').last : '';
    if (mimeType?.startsWith('image/') ?? false) return AttachmentKind.image;
    if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'heic'].contains(ext)) {
      return AttachmentKind.image;
    }
    if (mimeType == 'application/pdf' || ext == 'pdf') {
      return AttachmentKind.pdf;
    }
    if (['xls', 'xlsx', 'csv'].contains(ext)) return AttachmentKind.sheet;
    if (['doc', 'docx', 'odt', 'rtf', 'txt', 'md'].contains(ext)) {
      return AttachmentKind.doc;
    }
    if (['zip', 'rar', '7z', 'tar', 'gz'].contains(ext)) {
      return AttachmentKind.archive;
    }
    return AttachmentKind.other;
  }

  factory Attachment.fromJson(Map<String, dynamic> j) => Attachment(
        id: j['id'] as String,
        bucket: j['bucket'] as String,
        path: j['path'] as String,
        filename: j['filename'] as String,
        mimeType: j['mime_type'] as String?,
        sizeBytes: (j['size_bytes'] as num?)?.toInt(),
        entityType: j['entity_type'] as String?,
        entityId: j['entity_id'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

enum AttachmentKind { image, pdf, sheet, doc, archive, other }

class FilesRepository {
  static const _bucket = 'attachments';
  final _client = SupabaseService.client;

  Future<List<Attachment>> listFor({
    required String entityType,
    required String entityId,
  }) async {
    final rows = await _client
        .from('files')
        .select()
        .eq('entity_type', entityType)
        .eq('entity_id', entityId)
        .order('created_at', ascending: false);
    return rows.map((r) => Attachment.fromJson(r)).toList();
  }

  /// Uploads bytes to storage and writes the metadata row.
  /// Path layout: `<entityType>/<entityId>/<timestamp>_<safeFilename>`.
  Future<Attachment> upload({
    required String entityType,
    required String entityId,
    required String filename,
    required Uint8List bytes,
    String? mimeType,
  }) async {
    final safe = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final path = '$entityType/$entityId/${ts}_$safe';

    await _client.storage.from(_bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: mimeType,
            upsert: false,
          ),
        );

    final user = SupabaseService.currentUser;
    final row = await _client.from('files').insert({
      'bucket': _bucket,
      'path': path,
      'filename': filename,
      'mime_type': mimeType,
      'size_bytes': bytes.lengthInBytes,
      'entity_type': entityType,
      'entity_id': entityId,
      'uploaded_by': user?.id,
    }).select().single();

    return Attachment.fromJson(row);
  }

  Future<void> delete(Attachment a) async {
    await _client.storage.from(_bucket).remove([a.path]);
    await _client.from('files').delete().eq('id', a.id);
  }
}

final filesRepoProvider = Provider((_) => FilesRepository());

/// All attachments for a given entity (used by the attachments widget).
final attachmentsProvider = FutureProvider.autoDispose
    .family<List<Attachment>, ({String entityType, String entityId})>(
  (ref, key) => ref
      .watch(filesRepoProvider)
      .listFor(entityType: key.entityType, entityId: key.entityId),
);

/// Lightweight count for list-screen badges.
final attachmentCountProvider = FutureProvider.autoDispose
    .family<int, ({String entityType, String entityId})>((ref, key) async {
  final list = await ref.watch(attachmentsProvider(key).future);
  return list.length;
});

String formatFileSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '${bytes}B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)}GB';
}

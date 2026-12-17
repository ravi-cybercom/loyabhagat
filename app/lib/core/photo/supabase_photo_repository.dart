import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'photo_models.dart';
import 'photo_repository.dart';

class SupabasePhotoRepository implements PhotoRepository {
  SupabasePhotoRepository(this._client);

  final SupabaseClient _client;

  StorageFileApi get _bucket => _client.storage.from(photoBucket);

  @override
  Future<PhotoInfo> info(String devoteeId) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'devotee_photo',
      params: {'p_devotee_id': devoteeId},
    );
    return PhotoInfo.fromJson(json);
  });

  @override
  Future<Map<String, String>> thumbs(List<String> devoteeIds) async {
    if (devoteeIds.isEmpty) return const {};
    return _guard(() async {
      final rows = await _client.rpc<List<dynamic>>(
        'devotee_thumbs',
        params: {'p_devotee_ids': devoteeIds},
      );
      return {
        for (final r in rows.cast<Map<String, dynamic>>())
          r['devotee_id'] as String: r['thumb_path'] as String,
      };
    });
  }

  @override
  Future<Uint8List> download(String path) =>
      _guard(() => _bucket.download(path));

  @override
  Future<void> upload(String devoteeId, PreparedPhoto photo) =>
      _guard(() async {
        final id = newPhotoId();
        const options = FileOptions(contentType: 'image/jpeg', upsert: false);
        await _bucket.uploadBinary(
          thumbPath(devoteeId, id),
          photo.thumb,
          fileOptions: options,
        );
        await _bucket.uploadBinary(
          photoPath(devoteeId, id),
          photo.full,
          fileOptions: options,
        );
        await _client.rpc<String>(
          'devotee_photo_register',
          params: {'p_devotee_id': devoteeId, 'p_photo_id': id},
        );
      });

  @override
  Future<void> remove(String devoteeId, {required String reason}) => _guard(
    () => _client.rpc<void>(
      'devotee_photo_remove',
      params: {'p_devotee_id': devoteeId, 'p_reason': reason},
    ),
  );

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    } on StorageException catch (e) {
      throw AppException(e.message, code: e.statusCode);
    }
  }
}

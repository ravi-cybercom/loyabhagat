import 'dart:typed_data';

import 'photo_models.dart';

/// Devotee photos. The database and the storage policies decide who may see
/// or change a photo; this class only asks.
abstract interface class PhotoRepository {
  Future<PhotoInfo> info(String devoteeId);

  /// Thumbnail paths for the devotees whose photo the user may see.
  Future<Map<String, String>> thumbs(List<String> devoteeIds);

  /// The image file. Downloaded, not linked, so no URL can be passed on.
  Future<Uint8List> download(String path);

  /// Uploads both files and makes them the current photo.
  Future<void> upload(String devoteeId, PreparedPhoto photo);

  /// Takes the current photo off the profile; it stays in the history.
  Future<void> remove(String devoteeId, {required String reason});
}

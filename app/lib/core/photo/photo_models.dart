/// Devotee photos as returned by the M6 database functions
/// (supabase/migrations/20261217150000_m6_photos.sql).
library;

import 'dart:math';
import 'dart:typed_data';

const photoBucket = 'devotee-photos';

class DevoteePhoto {
  const DevoteePhoto({
    required this.id,
    required this.path,
    required this.thumbPath,
    this.uploadedAt,
  });

  factory DevoteePhoto.fromJson(Map<String, dynamic> j) => DevoteePhoto(
    id: j['id'] as String,
    path: j['path'] as String,
    thumbPath: j['thumb_path'] as String,
    uploadedAt: j['uploaded_at'] == null
        ? null
        : DateTime.parse(j['uploaded_at'] as String).toLocal(),
  );

  final String id;
  final String path;
  final String thumbPath;
  final DateTime? uploadedAt;
}

/// What the user may do with a devotee's photo. When [canView] is false the
/// server sends no photo at all, so the app shows a plain avatar.
class PhotoInfo {
  const PhotoInfo({this.canView = false, this.canManage = false, this.photo});

  factory PhotoInfo.fromJson(Map<String, dynamic> j) => PhotoInfo(
    canView: j['can_view'] as bool? ?? false,
    canManage: j['can_manage'] as bool? ?? false,
    photo: j['photo'] == null
        ? null
        : DevoteePhoto.fromJson(Map<String, dynamic>.from(j['photo'] as Map)),
  );

  final bool canView;
  final bool canManage;
  final DevoteePhoto? photo;
}

/// A photo ready to upload: a square JPEG and its thumbnail.
class PreparedPhoto {
  const PreparedPhoto(this.full, this.thumb);

  final Uint8List full;
  final Uint8List thumb;
}

/// A random (version 4) UUID, for the photo's file name.
String newPhotoId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

String photoPath(String devoteeId, String photoId) => '$devoteeId/$photoId.jpg';

String thumbPath(String devoteeId, String photoId) =>
    '$devoteeId/${photoId}_thumb.jpg';

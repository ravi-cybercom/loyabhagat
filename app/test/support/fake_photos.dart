import 'dart:typed_data';

import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/photo/photo_models.dart';
import 'package:loya_bhagat/core/photo/photo_providers.dart';
import 'package:loya_bhagat/core/photo/photo_repository.dart';

/// A 1x1 transparent PNG, so Image widgets have something to draw.
final tinyPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

/// In-memory PhotoRepository. [hidden] devotees behave like a female
/// devotee seen by the Restricted Admin: no photo, no rights.
class FakePhotoRepository implements PhotoRepository {
  final current = <String, DevoteePhoto>{};
  final hidden = <String>{};
  final calls = <String>[];
  final uploads = <PreparedPhoto>[];
  bool canManage = true;
  int _next = 1;

  void seed(String devoteeId) {
    final id = 'p${_next++}';
    current[devoteeId] = DevoteePhoto(
      id: id,
      path: photoPath(devoteeId, id),
      thumbPath: thumbPath(devoteeId, id),
    );
  }

  @override
  Future<PhotoInfo> info(String devoteeId) async {
    calls.add('info:$devoteeId');
    if (hidden.contains(devoteeId)) return const PhotoInfo();
    return PhotoInfo(
      canView: true,
      canManage: canManage,
      photo: current[devoteeId],
    );
  }

  @override
  Future<Map<String, String>> thumbs(List<String> devoteeIds) async {
    calls.add('thumbs:${devoteeIds.length}');
    return {
      for (final id in devoteeIds)
        if (!hidden.contains(id) && current[id] != null)
          id: current[id]!.thumbPath,
    };
  }

  @override
  Future<Uint8List> download(String path) async {
    calls.add('download:$path');
    final devotee = path.split('/').first;
    if (hidden.contains(devotee)) {
      throw const AppException('Object not found', code: '400');
    }
    return tinyPng;
  }

  @override
  Future<void> upload(String devoteeId, PreparedPhoto photo) async {
    calls.add('upload:$devoteeId');
    uploads.add(photo);
    seed(devoteeId);
  }

  @override
  Future<void> remove(String devoteeId, {required String reason}) async {
    calls.add('remove:$devoteeId:$reason');
    current.remove(devoteeId);
  }
}

class FakePhotoPicker implements PhotoPicker {
  Uint8List? result = tinyPng;
  final asked = <PhotoSourceKind>[];

  @override
  Future<Uint8List?> pick(PhotoSourceKind source) async {
    asked.add(source);
    return result;
  }
}

/// Skips the real crop and compression (tested on its own).
Future<PreparedPhoto> fakePrepare(Uint8List bytes) async =>
    PreparedPhoto(bytes, bytes);

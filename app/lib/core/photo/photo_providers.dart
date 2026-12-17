import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter/foundation.dart' show compute;

import 'photo_models.dart';
import 'photo_processing.dart';
import 'photo_repository.dart';
import 'supabase_photo_repository.dart';

final photoRepositoryProvider = Provider<PhotoRepository>(
  (ref) => SupabasePhotoRepository(Supabase.instance.client),
);

final photoInfoProvider = FutureProvider.autoDispose.family<PhotoInfo, String>(
  (ref, devoteeId) => ref.watch(photoRepositoryProvider).info(devoteeId),
);

/// The bytes of one photo file. Paths never change (a new photo gets a new
/// name), so a downloaded file stays valid while it is on screen.
final photoBytesProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, path) => ref.watch(photoRepositoryProvider).download(path),
);

/// Where a new photo comes from.
enum PhotoSourceKind { camera, gallery }

/// Picks an image; null when the user cancels. Tests swap it.
abstract interface class PhotoPicker {
  Future<Uint8List?> pick(PhotoSourceKind source);
}

class ImagePickerPhotoPicker implements PhotoPicker {
  final _picker = ImagePicker();

  @override
  Future<Uint8List?> pick(PhotoSourceKind source) async {
    final file = await _picker.pickImage(
      source: source == PhotoSourceKind.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // Let the phone shrink it first; the app crops and compresses after.
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 92,
    );
    return file?.readAsBytes();
  }
}

final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => ImagePickerPhotoPicker(),
);

/// Crops and compresses a picked image in a background isolate. Tests run it
/// directly.
final photoPreparerProvider =
    Provider<Future<PreparedPhoto> Function(Uint8List)>(
      (ref) =>
          (bytes) => compute(preparePhoto, bytes),
    );

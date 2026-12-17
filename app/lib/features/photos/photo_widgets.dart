import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/photo/photo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';

/// A round photo, or [fallback] while it loads, when it fails, or when there
/// is no photo the user may see.
class PhotoAvatar extends ConsumerWidget {
  const PhotoAvatar({
    required this.path,
    required this.fallback,
    this.radius = 20,
    super.key,
  });

  final String? path;
  final Widget fallback;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = path;
    final bytes = p == null ? null : ref.watch(photoBytesProvider(p)).value;
    return CircleAvatar(
      radius: radius,
      foregroundImage: bytes == null ? null : MemoryImage(bytes),
      child: fallback,
    );
  }
}

/// The photo at the top of a profile (DEV-05), with take, choose and remove
/// for users who may manage it. A Restricted Admin looking at a female
/// devotee gets a plain avatar: the server sends no photo.
class ProfilePhoto extends ConsumerStatefulWidget {
  const ProfilePhoto({
    required this.devoteeId,
    this.readOnly = false,
    super.key,
  });

  final String devoteeId;
  final bool readOnly;

  @override
  ConsumerState<ProfilePhoto> createState() => _ProfilePhotoState();
}

class _ProfilePhotoState extends ConsumerState<ProfilePhoto> {
  bool _busy = false;

  Future<void> _new(PhotoSourceKind source) async {
    final l10n = AppLocalizations.of(context);
    final picked = await ref.read(photoPickerProvider).pick(source);
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final prepared = await ref.read(photoPreparerProvider)(picked);
      await ref
          .read(photoRepositoryProvider)
          .upload(widget.devoteeId, prepared);
      if (!mounted) return;
      ref.invalidate(photoInfoProvider(widget.devoteeId));
      showMessage(context, l10n.photoSaved);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: l10n.photoRemoveTitle,
        message: l10n.photoRemoveMessage,
        action: l10n.photoRemove,
      ),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(photoRepositoryProvider)
          .remove(widget.devoteeId, reason: reason);
      if (!mounted) return;
      ref.invalidate(photoInfoProvider(widget.devoteeId));
      showMessage(context, l10n.photoRemoved);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final info = ref.watch(photoInfoProvider(widget.devoteeId)).value;
    final photo = info?.photo;
    final canManage = (info?.canManage ?? false) && !widget.readOnly;

    final avatar = Stack(
      alignment: Alignment.center,
      children: [
        PhotoAvatar(
          key: Key(
            photo == null ? 'profile-photo-none' : 'profile-photo-${photo.id}',
          ),
          path: photo?.path,
          radius: 48,
          fallback: const Icon(Icons.person, size: 48),
        ),
        if (_busy) const CircularProgressIndicator(),
      ],
    );

    if (!canManage) return Center(child: avatar);
    return Center(
      child: PopupMenuButton<String>(
        key: const Key('profile-photo-menu'),
        enabled: !_busy,
        tooltip: l10n.photoChange,
        onSelected: (v) => switch (v) {
          'camera' => _new(PhotoSourceKind.camera),
          'gallery' => _new(PhotoSourceKind.gallery),
          _ => _remove(),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            key: const Key('photo-camera'),
            value: 'camera',
            child: ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(l10n.photoTake),
            ),
          ),
          PopupMenuItem(
            key: const Key('photo-gallery'),
            value: 'gallery',
            child: ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l10n.photoChoose),
            ),
          ),
          if (photo != null)
            PopupMenuItem(
              key: const Key('photo-remove'),
              value: 'remove',
              child: ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: Text(l10n.photoRemove),
              ),
            ),
        ],
        child: Stack(
          children: [
            avatar,
            Positioned(
              right: 0,
              bottom: 0,
              child: CircleAvatar(
                radius: 14,
                child: Icon(
                  photo == null ? Icons.add_a_photo_outlined : Icons.edit,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../config/design_tokens.dart';
import '../providers/session_provider.dart';
import '../utils/error_messages.dart';

/// A circular profile avatar that displays the signed avatar image when set,
/// falling back to the user's initials. Tapping it lets the user pick/take a
/// new photo, which is uploaded and saved to their profile.
///
/// Used on the member, rider, and admin profile headers.
class EditableProfileAvatar extends ConsumerStatefulWidget {
  const EditableProfileAvatar({
    required this.fullName,
    this.radius = 40,
    super.key,
  });

  final String fullName;
  final double radius;

  @override
  ConsumerState<EditableProfileAvatar> createState() =>
      _EditableProfileAvatarState();
}

class _EditableProfileAvatarState extends ConsumerState<EditableProfileAvatar> {
  String? _avatarUrl;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _loadAvatar();
  }

  Future<void> _loadAvatar() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    try {
      final profile = await ref.read(backendRepositoryProvider).me(token);
      if (mounted) {
        setState(() => _avatarUrl = profile.avatarUrl);
      }
    } catch (_) {
      // Avatar is non-critical; keep showing initials on failure.
    }
  }

  Future<void> _changePhoto() async {
    if (_uploading) {
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) {
      return;
    }

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked == null) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _uploading = true);
    try {
      final objectPath = await ref.read(uploadServiceProvider).uploadImage(
            accessToken: token,
            bucket: 'avatars',
            file: picked,
          );
      final response = await ref
          .read(backendRepositoryProvider)
          .updateMyProfile(token, avatarPath: objectPath);
      if (!mounted) {
        return;
      }
      setState(() => _avatarUrl = response['avatarUrl'] as String?);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated.')),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(describeError(ref, error)),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _avatarUrl;
    final hasImage = url != null && url.isNotEmpty;
    // Scale the badge and initials with the circle. At a fixed size the camera
    // badge covered the initials on the smaller avatars.
    final badgeIconSize = (widget.radius * 0.42).clamp(11.0, 16.0);
    final badgePadding = (widget.radius * 0.13).clamp(3.5, 5.0);
    final initialsSize = widget.radius * 0.62;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: GestureDetector(
        onTap: _changePhoto,
        child: Stack(
          children: [
            CircleAvatar(
              radius: widget.radius,
              backgroundColor: AppColors.primaryTint,
              backgroundImage: hasImage ? NetworkImage(url) : null,
              child: hasImage
                  ? null
                  : Text(
                      _initials(widget.fullName),
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: initialsSize,
                          ),
                    ),
            ),
            if (_uploading)
              Positioned.fill(
                child: CircleAvatar(
                  radius: widget.radius,
                  backgroundColor: Colors.black.withValues(alpha: 0.35),
                  child: const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.all(badgePadding),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: Icon(
                  Icons.photo_camera_rounded,
                  size: badgeIconSize,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _initials(String fullName) {
    final parts = fullName
        .split(' ')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

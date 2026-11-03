import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../config/design_tokens.dart';
import '../providers/session_provider.dart';
import '../utils/error_messages.dart';
import 'app_ui.dart';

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
              leading: const Icon(LucideIcons.camera),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.images),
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
      final objectPath = await ref
          .read(uploadServiceProvider)
          .uploadImage(accessToken: token, bucket: 'avatars', file: picked);
      final response = await ref
          .read(backendRepositoryProvider)
          .updateMyProfile(token, avatarPath: objectPath);
      if (!mounted) {
        return;
      }
      setState(() => _avatarUrl = response['avatarUrl'] as String?);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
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
    // The badge scales with the circle, and its centre is pinned to the
    // circle's outer edge at 45°. That puts its *inner* edge a full
    // badgeDiameter/2 inside the rim — at radius - badgeDiameter/2 from the
    // centre — which clears the initials' glyph box at every radius in use
    // (22 admin, 32 rider, 40 member, 44 account settings). Pinning it to the
    // Stack's bottom-right corner instead, as this did, drops the badge's
    // centre well inside the circle and lands it on the second initial.
    // The widget therefore occupies a square slightly larger than the circle:
    // the badge sticks out past the rim by badgeDiameter/2 along the diagonal.
    final badgeIconSize = (widget.radius * 0.42).clamp(11.0, 16.0);
    final badgePadding = (widget.radius * 0.13).clamp(3.5, 5.0);
    final initialsSize = widget.radius * 0.62;
    // +4 covers the 2px border on each side.
    final badgeDiameter = badgeIconSize + badgePadding * 2 + 4;
    final side = math.max(
      2 * widget.radius,
      math.sqrt2 * widget.radius + badgeDiameter,
    );
    // Distance from the square's edge to the badge's edge, so the badge centre
    // sits at (radius/√2, radius/√2) from the circle centre — i.e. on the rim.
    final badgeInset =
        side / 2 - widget.radius * math.sqrt1_2 - badgeDiameter / 2;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: GestureDetector(
        onTap: _changePhoto,
        child: SizedBox.square(
          dimension: side,
          child: Stack(
            children: [
              Center(
                child: CircleAvatar(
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
              ),
              if (_uploading)
                Center(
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
                right: badgeInset,
                bottom: badgeInset,
                child: Container(
                  padding: EdgeInsets.all(badgePadding),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 2),
                  ),
                  child: Icon(
                    LucideIcons.camera,
                    size: badgeIconSize,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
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

/// Read-only avatar for the home headers: the user's profile photo when one
/// is set and loads, otherwise their monogram. Fetches the profile once per
/// mount, the same way [EditableProfileAvatar] does, and treats any failure
/// (no token, request error, expired signed link) as "show the monogram".
class HomeProfileAvatar extends ConsumerStatefulWidget {
  const HomeProfileAvatar({required this.name, super.key, this.size = 44});

  final String name;
  final double size;

  @override
  ConsumerState<HomeProfileAvatar> createState() => _HomeProfileAvatarState();
}

class _HomeProfileAvatarState extends ConsumerState<HomeProfileAvatar> {
  String? _avatarUrl;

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
      // Non-critical: the monogram stays.
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _avatarUrl;
    final monogram = InitialsAvatar(name: widget.name, size: widget.size);
    if (url == null || url.isEmpty) {
      return monogram;
    }
    return ExcludeSemantics(
      child: ClipOval(
        child: Image.network(
          url,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => monogram,
          loadingBuilder: (context, child, progress) =>
              progress == null ? child : monogram,
        ),
      ),
    );
  }
}

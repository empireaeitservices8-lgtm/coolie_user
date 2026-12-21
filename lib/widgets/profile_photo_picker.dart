import 'package:cooli/utils/cooli_theme.dart';
import 'package:cooli/widgets/cooli_widgets.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

enum _PhotoSourceAction { camera, gallery, remove }

/// Opens a bottom sheet letting the user pick a profile photo from camera or
/// gallery (and optionally remove the current photo).
///
/// Returns:
/// - a non-empty local file path when a new photo was picked,
/// - an empty string `''` when the user tapped "Remove Photo",
/// - `null` if the user dismissed the sheet or cancelled picking.
Future<String?> pickProfilePhoto(
  BuildContext context, {
  bool showRemove = false,
}) async {
  final action = await showModalBottomSheet<_PhotoSourceAction>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CooliColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Profile Photo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: CooliColors.textDark,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: CooliColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: CooliColors.primary,
                  size: 22,
                ),
              ),
              title: const Text(
                'Take Photo',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Use your camera to capture a photo',
                style: TextStyle(fontSize: 12),
              ),
              onTap: () => Navigator.pop(ctx, _PhotoSourceAction.camera),
            ),
            const Divider(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.photo_library_rounded,
                  color: Color(0xFF2563EB),
                  size: 22,
                ),
              ),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Select an existing image from your device',
                style: TextStyle(fontSize: 12),
              ),
              onTap: () => Navigator.pop(ctx, _PhotoSourceAction.gallery),
            ),
            if (showRemove) ...[
              const Divider(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CooliColors.danger.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: CooliColors.danger,
                    size: 22,
                  ),
                ),
                title: const Text(
                  'Remove Photo',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: CooliColors.danger,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, _PhotoSourceAction.remove),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  if (action == null) return null;
  if (action == _PhotoSourceAction.remove) return '';

  try {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: action == _PhotoSourceAction.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    return picked?.path;
  } catch (e) {
    if (context.mounted) {
      showCooliToast(
        context,
        message: 'Could not access photo. Please check permissions.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
    }
    return null;
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/profile/view_model/profile_view_model.dart';
import 'package:cooli/features/dashboard/view_model/dashboard_view_model.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:cooli/widgets/cooli_widgets.dart';
import 'package:cooli/widgets/profile_photo_picker.dart';

class EditProfileView extends StatefulWidget {
  static const String routeName = '/edit-profile';

  const EditProfileView({super.key});

  @override
  State<EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<EditProfileView> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _addressController;

  final FocusNode _emailFocusNode = FocusNode();

  String? _selectedImagePath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<ProfileViewModel>().user;
    final initialName = (user?.fullName != null &&
            user!.fullName.trim().isNotEmpty &&
            user.fullName.trim() != 'User')
        ? user.fullName.trim()
        : '';

    _nameController = TextEditingController(text: initialName);
    _phoneController = TextEditingController(text: user?.phoneNumber ?? '');
    _emailController = TextEditingController(text: user?.email ?? '');
    _addressController = TextEditingController(text: user?.address ?? '');
    _selectedImagePath = user?.profilePhoto;

    _emailFocusNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  Future<void> _changeProfilePhoto() async {
    final hasPhoto =
        _selectedImagePath != null && _selectedImagePath!.trim().isNotEmpty;
    final result = await pickProfilePhoto(context, showRemove: hasPhoto);
    if (!mounted || result == null) return;
    setState(() {
      _selectedImagePath = result;
    });
  }

  Future<void> _handleSave() async {
    final user = context.read<ProfileViewModel>().user;
    final name = (user?.fullName.trim().isNotEmpty ?? false)
        ? user!.fullName.trim()
        : _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = user?.phoneNumber.trim() ?? _phoneController.text.trim();
    final address = user?.address?.trim() ?? _addressController.text.trim();

    if (email.isEmpty) {
      showCooliToast(
        context,
        message: 'Please enter your email address',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
      _emailFocusNode.requestFocus();
      return;
    }

    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailRegex.hasMatch(email)) {
      showCooliToast(
        context,
        message: 'Please enter a valid email address',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
      _emailFocusNode.requestFocus();
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final success = await context.read<ProfileViewModel>().updateUserProfile(
            fullName: name,
            email: email,
            phoneNumber: phone,
            address: address,
            profilePhoto: _selectedImagePath,
          );

      if (mounted) {
        try {
          context.read<DashboardViewModel>().refreshUserData();
        } catch (_) {}

        if (success) {
          showCooliToast(
            context,
            message: 'Profile updated successfully',
            icon: Icons.check_circle_rounded,
            iconColor: CooliColors.success,
          );
          Navigator.pop(context, true);
        } else {
          showCooliToast(
            context,
            message: 'Could not update profile. Please try again.',
            icon: Icons.error_outline_rounded,
            iconColor: Colors.redAccent,
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<ProfileViewModel>().user;
    final displayName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : (user?.fullName.isNotEmpty == true ? user!.fullName : 'User');

    final initials = displayName.isNotEmpty && displayName != 'User'
        ? displayName[0].toUpperCase()
        : 'C';

    return Scaffold(
      backgroundColor: CooliColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: CooliColors.textDark, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Profile',
          style: TextStyle(
            color: CooliColors.textDark,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // 1. Interactive Avatar Section
                Center(
                  child: GestureDetector(
                    onTap: _isSaving ? null : _changeProfilePhoto,
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 104,
                              height: 104,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: CooliColors.primaryGradient,
                                boxShadow: [
                                  BoxShadow(
                                    color: CooliColors.primary
                                        .withValues(alpha: 0.25),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                                border: Border.all(
                                    color: Colors.white, width: 3.5),
                              ),
                              child: ClipOval(
                                child: _buildAvatarImage(initials),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: CooliColors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: Colors.white, width: 2.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: CooliColors.primary
                                          .withValues(alpha: 0.35),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          (_selectedImagePath != null &&
                                  _selectedImagePath!.trim().isNotEmpty)
                              ? 'Change Photo'
                              : 'Add Photo',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: CooliColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Container(
                //   padding:
                //       const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                //   decoration: BoxDecoration(
                //     color: CooliColors.primarySoft,
                //     borderRadius: BorderRadius.circular(20),
                //   ),
                //   child: const Row(
                //     mainAxisSize: MainAxisSize.min,
                //     children: [
                //       Icon(Icons.info_outline_rounded,
                //           size: 14, color: CooliColors.primary),
                //       SizedBox(width: 6),
                //       Text(
                //         'Only your email address can be edited',
                //         style: TextStyle(
                //           fontSize: 12,
                //           fontWeight: FontWeight.w600,
                //           color: CooliColors.primary,
                //         ),
                //       ),
                //     ],
                //   ),
                // ),

                // const SizedBox(height: 18),

                // 2. Personal Information Card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: CooliShadows.card,
                    border: Border.all(
                      color: CooliColors.border.withValues(alpha: 0.8),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Personal Information',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: CooliColors.textDark,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Full Name (non-editable)
                      _buildFormField(
                        label: 'Full Name',
                        hintText: 'Not provided',
                        controller: _nameController,
                        prefixIcon: Icons.person_outline_rounded,
                        readOnly: true,
                      ),

                      const SizedBox(height: 16),

                      // Phone Number (non-editable, with verified badge)
                      _buildFormField(
                        label: 'Mobile Number',
                        hintText: 'Not provided',
                        controller: _phoneController,
                        prefixIcon: Icons.phone_iphone_rounded,
                        readOnly: true,
                        suffixWidget: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF10B981).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_rounded,
                                  size: 13, color: Color(0xFF10B981)),
                              SizedBox(width: 4),
                              Text(
                                'Verified',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Email Address (editable)
                      _buildFormField(
                        label: 'Email Address',
                        hintText: 'Enter your email address',
                        controller: _emailController,
                        focusNode: _emailFocusNode,
                        prefixIcon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                      ),

                      const SizedBox(height: 16),

                      // Address (non-editable)
                      // _buildFormField(
                      //   label: 'Home / Delivery Address',
                      //   hintText: 'Not provided',
                      //   controller: _addressController,
                      //   prefixIcon: Icons.location_on_outlined,
                      //   maxLines: 2,
                      //   readOnly: true,
                      // ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                // 3. Save Changes Button
                Container(
                  width: double.infinity,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: CooliColors.primaryGradient,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: CooliColors.primary.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _isSaving ? null : _handleSave,
                      child: Center(
                        child: _isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white),
                                ),
                              )
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_rounded,
                                      color: Colors.white, size: 20),
                                  SizedBox(width: 8),
                                  Text(
                                    'Save Changes',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarImage(String initials) {
    final photo = _selectedImagePath?.trim();
    if (photo != null && photo.isNotEmpty) {
      if (File(photo).existsSync()) {
        return Image.file(
          File(photo),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackAssetAvatar(),
        );
      }
      if (photo.startsWith('http')) {
        return Image.network(
          photo,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackAssetAvatar(),
        );
      }
    }
    return _buildFallbackAssetAvatar();
  }

  Widget _buildFallbackAssetAvatar() {
    return Image.asset(
      'assets/images/propic.jpg',
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
    );
  }

  Widget _buildFormField({
    required String label,
    required String hintText,
    required TextEditingController controller,
    required IconData prefixIcon,
    FocusNode? focusNode,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    int maxLines = 1,
    bool readOnly = false,
    Widget? suffixWidget,
  }) {
    final isFocused = !readOnly && (focusNode?.hasFocus ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
            if (readOnly) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.lock_outline_rounded,
                size: 13,
                color: Color(0xFF94A3B8),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: readOnly ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isFocused
                  ? CooliColors.primary
                  : (readOnly
                      ? const Color(0xFFE2E8F0)
                      : CooliColors.primary.withValues(alpha: 0.35)),
              width: isFocused ? 1.8 : 1.2,
            ),
            boxShadow: isFocused
                ? [
                    BoxShadow(
                      color: CooliColors.primary.withValues(alpha: 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [],
          ),
          padding: EdgeInsets.symmetric(
              horizontal: 14, vertical: maxLines > 1 ? 10 : 4),
          child: Row(
            crossAxisAlignment: maxLines > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Padding(
                padding: EdgeInsets.only(top: maxLines > 1 ? 6 : 0),
                child: Icon(
                  prefixIcon,
                  size: 20,
                  color:
                      isFocused ? CooliColors.primary : const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: !readOnly,
                  readOnly: readOnly,
                  keyboardType: keyboardType,
                  textCapitalization: textCapitalization,
                  maxLines: maxLines,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: readOnly
                        ? const Color(0xFF64748B)
                        : CooliColors.textDark,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              if (suffixWidget != null) ...[
                const SizedBox(width: 8),
                suffixWidget,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

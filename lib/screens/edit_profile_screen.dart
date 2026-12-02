import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'package:hisaabmitra/config/database_config.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const _background = Color(0xFFFAFAF3);
  static const _accent = Color(0xFFFDDC35);
  static const _inputFill = Color(0xFFFAF9F3);

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  DatabaseReference? _profile;
  String? _photoPath;
  bool _isPickingPhoto = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _nameController.text = user?.displayName ?? '';
    _emailController.text = user?.email ?? '';
    if (user != null) {
      _profile = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: realtimeDatabaseUrl,
      ).ref('users/${user.uid}');
      _loadProfile();
    }
  }

  Future<void> _loadProfile() async {
    try {
      final snapshot = await _profile!.get();
      if (!mounted) return;
      if (snapshot.value is Map) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        final name = data['name']?.toString();
        final email = data['email']?.toString();
        final photoPath = data['photoPath']?.toString();
        setState(() {
          if (name != null && name.trim().isNotEmpty) {
            _nameController.text = name;
          }
          if (email != null && email.trim().isNotEmpty) {
            _emailController.text = email;
          }
          // Keep this field blank when this account has no saved phone number.
          _phoneController.text = data['phoneNumber']?.toString() ?? '';
          if (photoPath != null && File(photoPath).existsSync()) {
            _photoPath = photoPath;
          }
        });
      }
    } catch (error, stackTrace) {
      debugPrint('Could not load the profile from Realtime Database: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    final localPhoto = await _findLocalProfilePhoto();
    if (mounted && _photoPath == null && localPhoto != null) {
      setState(() => _photoPath = localPhoto);
    }
  }

  Future<String?> _findLocalProfilePhoto() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    try {
      final appDirectory = await getApplicationDocumentsDirectory();
      final photoDirectory = Directory(
        '${appDirectory.path}${Platform.pathSeparator}profile_photos',
      );
      if (!await photoDirectory.exists()) return null;
      final photos = await photoDirectory
          .list()
          .where(
            (entity) =>
                entity is File &&
                entity.uri.pathSegments.last.startsWith('${user.uid}_profile.'),
          )
          .cast<File>()
          .toList();
      if (photos.isEmpty) return null;
      photos.sort(
        (first, second) =>
            second.lastModifiedSync().compareTo(first.lastModifiedSync()),
      );
      return photos.first.path;
    } catch (error, stackTrace) {
      debugPrint('Could not find the locally saved profile photo: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  Future<void> _pickProfilePhoto() async {
    if (_isPickingPhoto) return;
    setState(() => _isPickingPhoto = true);
    try {
      final selectedImage = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (selectedImage == null || !mounted) return;

      final imageBytes = await selectedImage.readAsBytes();
      if (imageBytes.length > 5 * 1024 * 1024) {
        _showMessage('Choose an image smaller than 5 MB.');
        return;
      }

      final user = FirebaseAuth.instance.currentUser;
      if (user == null || _profile == null) {
        _showMessage('Please sign in again to save your profile photo.');
        return;
      }

      final appDirectory = await getApplicationDocumentsDirectory();
      final photoDirectory = Directory(
        '${appDirectory.path}${Platform.pathSeparator}profile_photos',
      );
      await photoDirectory.create(recursive: true);
      final extensionStart = selectedImage.name.lastIndexOf('.');
      final extension = extensionStart >= 0
          ? selectedImage.name.substring(extensionStart).toLowerCase()
          : '.jpg';
      final savedFile = File(
        '${photoDirectory.path}${Platform.pathSeparator}${user.uid}_profile$extension',
      );
      await savedFile.writeAsBytes(imageBytes, flush: true);

      final previousPath = _photoPath;
      if (!mounted) return;
      setState(() => _photoPath = savedFile.path);
      try {
        await _profile!.update({'photoPath': savedFile.path});
      } catch (error, stackTrace) {
        debugPrint(
          'Photo was saved locally but its profile sync failed: $error',
        );
        debugPrintStack(stackTrace: stackTrace);
        _showMessage('Photo saved on this device. Profile sync failed.');
        return;
      }
      if (previousPath != null && previousPath != savedFile.path) {
        try {
          final previousFile = File(previousPath);
          if (await previousFile.exists()) await previousFile.delete();
        } catch (error, stackTrace) {
          debugPrint('Could not remove the previous profile photo: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
      _showMessage('Profile photo saved.');
    } catch (error, stackTrace) {
      debugPrint('Could not select or save the profile photo: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) _showMessage('Could not save the selected photo.');
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _saveProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    final name = _nameController.text.trim();
    if (user == null) {
      _showMessage('Please sign in again to edit your profile.');
      return;
    }
    if (name.isEmpty) {
      _showMessage('Please enter your full name.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await user.updateDisplayName(name);
      await (_profile ??
              FirebaseDatabase.instanceFor(
                app: Firebase.app(),
                databaseURL: realtimeDatabaseUrl,
              ).ref('users/${user.uid}'))
          .update({
            'name': name,
            'email': _emailController.text.trim(),
            'phoneNumber': _phoneController.text.trim(),
            if (_photoPath != null) 'photoPath': _photoPath,
          });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted)
        _showMessage('Could not save your profile. Please try again.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = _nameController.text.trim();
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        foregroundColor: const Color(0xFF151515),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        ),
        title: const Text(
          'Edit Profile',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFEDEAE1)),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SizedBox(
            height: 50,
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: const Color(0xFF494323),
                disabledBackgroundColor: _accent,
                elevation: 0,
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF494323),
                      ),
                    )
                  : const Text('Save Changes'),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            children: [
              _avatar(user, displayName),
              SizedBox(height: 12),
              TextButton.icon(
                onPressed: _isPickingPhoto ? null : _pickProfilePhoto,
                icon: const Icon(
                  Icons.camera_alt_outlined,
                  size: 15,
                  weight: 600,
                ),
                label: const Text(
                  'Change Photo',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF8078F9),
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(height: 3),
              const Text(
                'PNG, JPG up to 5 MB',
                style: TextStyle(fontSize: 14, color: Color(0xFF777777)),
              ),
              const SizedBox(height: 28),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.badge_outlined,
                          color: Color(0xFF6B5B00),
                          size: 20,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Personal Information',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    _fieldLabel('Full Name'),
                    const SizedBox(height: 5),
                    _profileField(
                      controller: _nameController,
                      icon: Icons.person_outline_rounded,
                      hint: 'Enter your full name',
                      keyboardType: TextInputType.name,
                    ),
                    const SizedBox(height: 11),
                    _fieldLabel('Email Address'),
                    const SizedBox(height: 5),
                    _profileField(
                      controller: _emailController,
                      icon: Icons.mail_outline_rounded,
                      hint: 'Email address',
                      keyboardType: TextInputType.emailAddress,
                      readOnly: true,
                    ),
                    const SizedBox(height: 11),
                    _fieldLabel('Phone Number'),
                    const SizedBox(height: 5),
                    _profileField(
                      controller: _phoneController,
                      icon: Icons.call_outlined,
                      hint: 'Enter phone number',
                      keyboardType: TextInputType.phone,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar(User? user, String name) {
    final photoPath = _photoPath;
    final ImageProvider? photo =
        photoPath != null && File(photoPath).existsSync()
        ? FileImage(File(photoPath))
        : user?.photoURL == null
        ? null
        : NetworkImage(user!.photoURL!);
    return SizedBox(
      width: 92,
      height: 92,
      child: GestureDetector(
        onTap: _isPickingPhoto ? null : _pickProfilePhoto,
        child: Stack(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: _accent,
              ),
              child: CircleAvatar(
                radius: 44,
                backgroundColor: const Color(0xFFF1EFFF),
                backgroundImage: photo,
                child: photo == null
                    ? Text(
                        name.isEmpty ? 'U' : name[0].toUpperCase(),
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF8078F9),
                        ),
                      )
                    : null,
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 33,
                height: 33,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF8078F9),
                ),
                child: _isPickingPhoto
                    ? const Padding(
                        padding: EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.camera_alt_outlined,
                        color: Colors.white,
                        size: 13,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String label) => Text(
    label,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: Color(0xFF3F3F3F),
    ),
  );

  Widget _profileField({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    required TextInputType keyboardType,
    bool readOnly = false,
  }) => SizedBox(
    height: 44,
    child: TextField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 14, color: Color(0xFF333333)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF999999)),
        prefixIcon: Icon(icon, size: 20, color: const Color(0xFF494323)),
        prefixIconConstraints: const BoxConstraints(minWidth: 30),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        filled: true,
        fillColor: _inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: Color(0xFF8078F9), width: 1),
        ),
      ),
    ),
  );
}

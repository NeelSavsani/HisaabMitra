import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:hisaabmitra/screens/welcome_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _background = Color(0xFFFAFAF3);
  static const _border = Color(0xFFE9E5D9);
  static const _muted = Color(0xFFA1A1A1);

  String _currency = '₹ INR';
  String _budgetCycle = '1st of month';
  String _language = 'English (IN)';
  bool _budgetAlert = true;
  bool _biometricLock = true;

  void _cycleValue(
    String current,
    List<String> values,
    void Function(String) set,
  ) {
    final next = (values.indexOf(current) + 1) % values.length;
    setState(() => set(values[next]));
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _logOut() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!.trim()
        : (user?.email?.split('@').first ?? 'User');
    final email = user?.email ?? '';

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _BackButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Profile',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 19),
              _profileCard(user, name, email),
              const SizedBox(height: 23),
              const _SectionLabel('PREFERENCES'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _SettingRow(
                    icon: Icons.currency_rupee_rounded,
                    title: 'Default Currency',
                    subtitle: 'Applied across hisaab entries & tabs',
                    value: _currency,
                    onTap: () => _cycleValue(_currency, const [
                      '₹ INR',
                      '\$ USD',
                      '€ EUR',
                    ], (value) => _currency = value),
                  ),
                  _SettingRow(
                    icon: Icons.calendar_month_outlined,
                    title: 'Budget Cycle',
                    subtitle: 'Monthly reset & summary date',
                    value: _budgetCycle,
                    onTap: () => _cycleValue(_budgetCycle, const [
                      '1st of month',
                      '15th of month',
                      'Last day',
                    ], (value) => _budgetCycle = value),
                  ),
                  _SettingRow(
                    icon: Icons.language_rounded,
                    title: 'App Language',
                    value: _language,
                    onTap: () => _cycleValue(_language, const [
                      'English (IN)',
                      'हिन्दी (IN)',
                    ], (value) => _language = value),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('NOTIFICATIONS & REMINDERS'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _SettingRow(
                    icon: Icons.notifications_active_outlined,
                    title: '80% Budget Threshold Alert',
                    subtitle: 'Discreet warning before you overspend',
                    isLast: true,
                    trailing: _Toggle(
                      value: _budgetAlert,
                      onChanged: (value) =>
                          setState(() => _budgetAlert = value),
                    ),
                    onTap: () => setState(() => _budgetAlert = !_budgetAlert),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('SECURITY'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _SettingRow(
                    icon: Icons.fingerprint_rounded,
                    title: 'Biometric App Lock',
                    subtitle: 'Require Face ID / Touch ID on app open',
                    isLast: true,
                    trailing: _Toggle(
                      value: _biometricLock,
                      onChanged: (value) =>
                          setState(() => _biometricLock = value),
                    ),
                    onTap: () =>
                        setState(() => _biometricLock = !_biometricLock),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('SUPPORT & SHARE'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _ActionRow(
                    icon: Icons.support_outlined,
                    label: 'Contact HisaabMitra Support',
                    onTap: () => _showMessage('Support options coming soon.'),
                  ),
                  _ActionRow(
                    icon: Icons.star_border_rounded,
                    label: 'Rate HisaabMitra',
                    onTap: () => _showMessage('Thank you for your support!'),
                  ),
                  _ActionRow(
                    icon: Icons.share_outlined,
                    label: 'Share HisaabMitra',
                    isLast: true,
                    onTap: () => _showMessage('Sharing options coming soon.'),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('PRIVACY & POLICY'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _ActionRow(
                    icon: Icons.security_rounded,
                    label: 'Privacy and Policy',
                    isLast: true,
                    onTap: () => _showMessage('Privacy policy coming soon.'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _logOut,
                  icon: const Icon(Icons.logout_rounded, size: 18, weight: 600),
                  label: const Text('Log Out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF3150),
                    side: const BorderSide(color: _border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    ),
                    backgroundColor: Colors.white,
                    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileCard(User? user, String name, String email) {
    return Container(
      height: 140,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: const Color(0xFF171614),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFDDC35),
                    shape: BoxShape.circle,
                  ),
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: const Color(0xFFF1EFFF),
                    backgroundImage: user?.photoURL == null
                        ? null
                        : NetworkImage(user!.photoURL!),
                    child: user?.photoURL == null
                        ? Text(
                            name.isEmpty ? 'U' : name[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF8078F9),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFD0CFCD),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 10,
            right: 0,
            child: OutlinedButton.icon(
              onPressed: () => _showMessage('Profile editing coming soon.'),
              icon: const Icon(Icons.edit_outlined, size: 12),
              label: const Text('Edit'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF454443)),
                backgroundColor: const Color(0xFF292826),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 0,
                ),
                minimumSize: const Size(60, 27),
                textStyle: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 38,
    height: 38,
    child: IconButton.filledTonal(
      onPressed: onPressed,
      icon: const Icon(Icons.arrow_back_rounded, size: 19),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF292929),
        side: const BorderSide(color: Color(0xFFE9E5D9)),
      ),
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: Color(0xFFA2A2A2),
      fontSize: 10,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFE9E5D9)),
      borderRadius: BorderRadius.circular(17),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: Column(children: children),
    ),
  );
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFECE8DF))),
      ),
      child: Row(
        children: [
          _IconBox(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ProfileScreenState._muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (value != null) ...[
            Text(
              value!,
              style: const TextStyle(fontSize: 11, color: Color(0xFF424242)),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: _ProfileScreenState._muted,
            ),
          ],
          if (trailing != null) trailing!,
        ],
      ),
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isLast = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      height: 55,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFECE8DF))),
      ),
      child: Row(
        children: [
          _IconBox(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: Color(0xFFA1A1A1),
          ),
        ],
      ),
    ),
  );
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: const Color(0xFFFAF9F5),
      border: Border.all(color: const Color(0xFFE9E5D9)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(icon, size: 17, color: const Color(0xFF484848)),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Switch(
    value: value,
    onChanged: onChanged,
    activeTrackColor: const Color(0xFF171614),
    activeThumbColor: Colors.white,
    inactiveTrackColor: const Color(0xFFD8D8D8),
    inactiveThumbColor: Colors.white,
    trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

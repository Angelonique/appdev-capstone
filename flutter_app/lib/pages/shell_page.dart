import 'package:flutter/material.dart';

import '../api_client.dart';
import '../theme.dart';
import 'auth_pages.dart';
import 'custodian_page.dart';
import 'equipment_page.dart';
import 'qr_page.dart';
import 'tracking_page.dart';

class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int index = 0;
  String role = 'borrower';

  @override
  void initState() {
    super.initState();
    ApiClient.prefs.then((preferences) {
      if (!mounted) return;
      setState(() => role = preferences.getString('role') ?? 'borrower');
    });
  }

  void _goToTracking() => setState(() => index = 1);

  @override
  Widget build(BuildContext context) {
    final isBorrower = role == 'borrower';
    final pages = isBorrower
        ? [
            EquipmentPage(onTrackRequested: _goToTracking),
            const ReservationHistoryPage(),
            QrPage(role: role, onTrackRequested: _goToTracking),
          ]
        : [
            const CustodianPage(),
            EquipmentPage(role: role),
            const ReservationHistoryPage(),
          ];

    final labels = isBorrower
        ? const [
            NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Equipment'),
            NavigationDestination(icon: Icon(Icons.track_changes_outlined), label: 'My Bookings'),
            NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Scan'),
          ]
        : const [
            NavigationDestination(icon: Icon(Icons.assignment_outlined), label: 'Operations'),
            NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Equipment'),
            NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          ];

    final roleLabel = role.isEmpty ? 'Borrower' : '${role[0].toUpperCase()}${role.substring(1)}';
    final safeIndex = index < pages.length ? index : 0;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/images/logo.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppTheme.softGreen,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.shield_rounded, size: 20, color: AppTheme.primaryGreen),
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text('UniEquip', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              roleLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Sign out'),
                  content: const Text('Are you sure you want to sign out of your account?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;
              final preferences = await ApiClient.prefs;
              await preferences.remove('token');
              await preferences.remove('role');
              if (context.mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (_) => false,
                );
              }
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: pages[safeIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: labels,
      ),
    );
  }
}

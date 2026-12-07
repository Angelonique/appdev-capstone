import 'package:flutter/material.dart';

import 'api_client.dart';
import 'pages/auth_pages.dart';
import 'pages/shell_page.dart';
import 'theme.dart';

void main() => runApp(const UniEquipApp());

class UniEquipApp extends StatelessWidget {
  const UniEquipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UniEquip',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool? isAuthenticated;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    final preferences = await ApiClient.prefs;
    final token = preferences.getString('token');
    if (!mounted) return;
    setState(() {
      isAuthenticated = token != null && token.isNotEmpty;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (isAuthenticated == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return isAuthenticated! ? const ShellPage() : const LoginPage();
  }
}

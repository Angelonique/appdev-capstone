import 'package:flutter/material.dart';

class AppTheme {
  static const primaryGreen = Color(0xFF166534);
  static const softGreen = Color(0xFFDCFCE7);
  static const surfaceBg = Color(0xFFF8FAFC);
  static const cardBorder = Color(0xFFE2E8F0);
  static const textMuted = Color(0xFF64748B);

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryGreen,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.white,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: cardBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryGreen, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryGreen,
          side: const BorderSide(color: Color(0xFFCBD5E1)),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: softGreen,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? primaryGreen : textMuted,
          );
        }),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    final _BadgeStyle style = switch (normalized) {
      'available' || 'returned' || 'completed' => const _BadgeStyle(
          label: null,
          bg: Color(0xFFDCFCE7),
          fg: Color(0xFF166534),
          icon: Icons.check_circle_outline,
        ),
      'pending' || 'reserved' => const _BadgeStyle(
          label: null,
          bg: Color(0xFFFEF3C7),
          fg: Color(0xFFB45309),
          icon: Icons.schedule,
        ),
      'approved' || 'issued' => const _BadgeStyle(
          label: null,
          bg: Color(0xFFDBEAFE),
          fg: Color(0xFF1D4ED8),
          icon: Icons.verified_outlined,
        ),
      'borrowed' => const _BadgeStyle(
          label: null,
          bg: Color(0xFFE0E7FF),
          fg: Color(0xFF4338CA),
          icon: Icons.inventory_outlined,
        ),
      'overdue' || 'rejected' || 'damaged' => const _BadgeStyle(
          label: null,
          bg: Color(0xFFFEE2E2),
          fg: Color(0xFFB91C1C),
          icon: Icons.warning_amber_rounded,
        ),
      'maintenance' => const _BadgeStyle(
          label: 'Maintenance',
          bg: Color(0xFFFFEDD5),
          fg: Color(0xFFC2410C),
          icon: Icons.build_outlined,
        ),
      _ => const _BadgeStyle(
          label: null,
          bg: Color(0xFFF1F5F9),
          fg: Color(0xFF475569),
          icon: Icons.circle_outlined,
        ),
    };

    final displayLabel = style.label ??
        (status.isEmpty
            ? 'Unknown'
            : '${status[0].toUpperCase()}${status.substring(1).replaceAll('_', ' ')}');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: style.fg),
          const SizedBox(width: 5),
          Text(
            displayLabel,
            style: TextStyle(
              color: style.fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeStyle {
  const _BadgeStyle({
    required this.label,
    required this.bg,
    required this.fg,
    required this.icon,
  });

  final String? label;
  final Color bg;
  final Color fg;
  final IconData icon;
}

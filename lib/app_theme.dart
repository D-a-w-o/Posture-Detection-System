import 'dart:ui';
import 'package:flutter/material.dart';
import 'storage_service.dart';

/// Global offline-persisted theme controller (Dark Mode default, Light Mode toggleable).
class ThemeController {
  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.dark);

  static bool get isDark => mode.value == ThemeMode.dark;

  static Future<void> load() async {
    final bool isLight = await StorageService.isLightThemeEnabled();
    mode.value = isLight ? ThemeMode.light : ThemeMode.dark;
  }

  static Future<void> toggle() async {
    final bool nextIsLight = mode.value == ThemeMode.dark;
    mode.value = nextIsLight ? ThemeMode.light : ThemeMode.dark;
    await StorageService.setLightThemeEnabled(nextIsLight);
  }
}

/// Foundry Expert "Industrial Fintech + iOS 18 Glass" Dual-Theme Color Palette
/// with Medical Teal signature accent (#14B8A6 Dark / #0D9488 Light).
class AppPalette {
  final bool isDark;
  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSurfaceElevated;
  final Color bgSubtle;
  final Color bgGlass;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color borderSubtle;
  final Color accentPrimary;
  final Color accentPrimaryHover;
  final Color accentSoft;
  final Color accentOnPrimary;
  final Color success;
  final Color danger;
  final Color warning;
  final Color info;
  final List<BoxShadow> shadowCard;
  final List<BoxShadow> shadowFloat;

  const AppPalette({
    required this.isDark,
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSurfaceElevated,
    required this.bgSubtle,
    required this.bgGlass,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.borderSubtle,
    required this.accentPrimary,
    required this.accentPrimaryHover,
    required this.accentSoft,
    required this.accentOnPrimary,
    required this.success,
    required this.danger,
    required this.warning,
    required this.info,
    required this.shadowCard,
    required this.shadowFloat,
  });

  static const AppPalette dark = AppPalette(
    isDark: true,
    bgCanvas: Color(0xFF0B0F19),
    bgSurface: Color(0xFF151B2B),
    bgSurfaceElevated: Color(0xFF1C2438),
    bgSubtle: Color(0xFF1E293B),
    bgGlass: Color(0xCC0B0F19),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFCBD5E1),
    textMuted: Color(0xFF94A3B8),
    borderSubtle: Color(0x14FFFFFF),
    accentPrimary: Color(0xFF14B8A6),
    accentPrimaryHover: Color(0xFF0D9488),
    accentSoft: Color(0x2414B8A6),
    accentOnPrimary: Color(0xFF0B0F19),
    success: Color(0xFF34D399),
    danger: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    info: Color(0xFF38BDF8),
    shadowCard: [
      BoxShadow(
        color: Color(0x4D000000),
        blurRadius: 16,
        offset: Offset(0, 4),
      ),
    ],
    shadowFloat: [
      BoxShadow(
        color: Color(0x80000000),
        blurRadius: 40,
        offset: Offset(0, 16),
      ),
    ],
  );

  static const AppPalette light = AppPalette(
    isDark: false,
    bgCanvas: Color(0xFFF6F7F9),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceElevated: Color(0xFFFFFFFF),
    bgSubtle: Color(0xFFEEF1F5),
    bgGlass: Color(0xD1FFFFFF),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    borderSubtle: Color(0x140F172A),
    accentPrimary: Color(0xFF0D9488),
    accentPrimaryHover: Color(0xFF0F766E),
    accentSoft: Color(0x1A0D9488),
    accentOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF059669),
    danger: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
    info: Color(0xFF0284C7),
    shadowCard: [
      BoxShadow(
        color: Color(0x0D0F172A),
        blurRadius: 10,
        offset: Offset(0, 2),
      ),
      BoxShadow(
        color: Color(0x0A0F172A),
        blurRadius: 2,
        offset: Offset(0, 1),
      ),
    ],
    shadowFloat: [
      BoxShadow(
        color: Color(0x1F0F172A),
        blurRadius: 32,
        offset: Offset(0, 12),
      ),
    ],
  );

  static AppPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

class AppTheme {
  static const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];
  static const double radiusCard = 18.0;
  static const double radiusHero = 22.0;
  static const double radiusInput = 12.0;
  static const double radiusSheet = 24.0;

  static ThemeData buildTheme(AppPalette p) {
    final colorScheme = ColorScheme(
      brightness: p.isDark ? Brightness.dark : Brightness.light,
      primary: p.accentPrimary,
      onPrimary: p.accentOnPrimary,
      secondary: p.info,
      onSecondary: Colors.white,
      error: p.danger,
      onError: Colors.white,
      surface: p.bgSurface,
      onSurface: p.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.bgCanvas,
      dividerColor: p.borderSubtle,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bgGlass,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.bgSurfaceElevated,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: TextStyle(
          color: p.textSecondary,
          fontSize: 13,
          height: 1.4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.borderSubtle),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.bgSurfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusSheet)),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: p.bgSurfaceElevated,
        dialBackgroundColor: p.bgSubtle,
        dialHandColor: p.accentPrimary,
        dialTextColor: p.textPrimary,
        hourMinuteColor: p.bgSubtle,
        hourMinuteTextColor: p.textPrimary,
        dayPeriodColor: p.bgSubtle,
        dayPeriodTextColor: p.textPrimary,
        helpTextStyle: TextStyle(
          color: p.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
        entryModeIconColor: p.accentPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Tactile press animation matching Foundry Expert `.ios-pressable` (160ms scale 0.97).
class IosPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  const IosPressable({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius,
  });

  @override
  State<IosPressable> createState() => _IosPressableState();
}

class _IosPressableState extends State<IosPressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: const Cubic(0.25, 0.46, 0.45, 0.94),
        child: AnimatedOpacity(
          opacity: _pressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 140),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Primary elevated container matching `.ios-card` (`18px` radius, hairline border, theme shadow).
class IosCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? borderColor;
  final double radius;

  const IosCard({
    super.key,
    required this.child,
    this.padding,
    this.borderColor,
    this.radius = AppTheme.radiusCard,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.borderSubtle, width: 1),
        boxShadow: p.shadowCard,
      ),
      child: child,
    );
  }
}

/// Hero summary card matching `.hero-summary-card` (`22px` radius + ambient glow).
class IosHeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? glowColor;

  const IosHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.glowColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final Color glow = glowColor ?? p.accentPrimary;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusHero),
        gradient: p.isDark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFFFFF), Color(0xFFF2FBF9)],
              ),
        border: Border.all(
          color: p.isDark
              ? Colors.white.withValues(alpha: 0.09)
              : glow.withValues(alpha: 0.20),
          width: 1,
        ),
        boxShadow: p.shadowCard,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusHero),
        child: Stack(
          children: [
            Positioned(
              top: -48,
              right: -36,
              child: IgnorePointer(
                child: Container(
                  width: 168,
                  height: 168,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        glow.withValues(alpha: p.isDark ? 0.24 : 0.12),
                        glow.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// Uniform `40x40` rounded-xl soft-tinted icon box (zero raw emojis).
class IosIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  const IosIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
    this.iconSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}

/// Uppercase tracked micro-section label (`11px`, `800` weight, muted).
class IosSectionLabel extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;

  const IosSectionLabel(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.only(left: 4, bottom: 8),
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: padding,
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: p.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}

/// Soft-tinted pill status badge matching `.pill-soft-*`.
class IosSoftPill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool tabular;

  const IosSoftPill({
    super.key,
    required this.text,
    required this.color,
    this.icon,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: p.isDark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: p.isDark ? 0.34 : 0.26), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              fontFeatures: tabular ? AppTheme.tabularFigures : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Foundry Expert `.seg-tab-track` segmented pill selector.
class IosSegmentedControl<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onChanged;

  const IosSegmentedControl({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.bgSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.borderSubtle, width: 1),
      ),
      child: Row(
        children: values.map((val) {
          final bool active = val == selected;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(val),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: const Cubic(0.22, 1, 0.36, 1),
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                decoration: BoxDecoration(
                  color: active ? p.accentPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    labelBuilder(val),
                    style: TextStyle(
                      color: active ? p.accentOnPrimary : p.textSecondary,
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Clean Sun / Moon Dual-Theme header toggle button (44x44 tap target).
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return IconButton(
      tooltip: p.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
      icon: Icon(
        p.isDark ? Icons.wb_sunny_rounded : Icons.dark_mode_rounded,
        color: p.isDark ? const Color(0xFFF59E0B) : p.accentPrimary,
        size: 22,
      ),
      onPressed: () => ThemeController.toggle(),
    );
  }
}

/// Frosted glass sticky AppBar matching `.ios-glass-bar`.
class IosGlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget title;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;
  final Widget? leading;

  const IosGlassAppBar({
    super.key,
    required this.title,
    this.actions,
    this.automaticallyImplyLeading = true,
    this.leading,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: p.bgGlass,
            border: Border(bottom: BorderSide(color: p.borderSubtle, width: 1)),
          ),
          child: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: p.textPrimary,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: automaticallyImplyLeading,
            leading: leading,
            title: title,
            actions: actions,
          ),
        ),
      ),
    );
  }
}

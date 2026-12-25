import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class EllColors {
  static const Color bg = Color(0xFF06070A);
  static const Color bgElevated = Color(0xFF0E1015);
  static const Color card = Color(0xFF13151C);
  static const Color cardSoft = Color(0xFF181A22);
  static const Color inputFill = Color(0xFF161820);
  static const Color border = Color(0xFF2B2E39);
  static const Color borderLight = Color(0xFF3E4252);

  static const Color gold = Color(0xFFFFB820);
  static const Color goldBright = Color(0xFFFFD053);
  static const Color goldDeep = Color(0xFFF59600);
  static const Color goldGlow = Color(0x66FFB820);

  static const Color textPrimary = Color(0xFFF5F6FA);
  static const Color textMuted = Color(0xFF8E95A8);
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
}

ThemeData buildEllTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: EllColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: EllColors.gold,
      secondary: EllColors.goldBright,
      surface: EllColors.card,
      error: EllColors.danger,
    ),
    useMaterial3: true,
    splashColor: EllColors.gold.withValues(alpha: 0.12),
    highlightColor: EllColors.gold.withValues(alpha: 0.06),
    dialogTheme: DialogThemeData(
      backgroundColor: EllColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: EllColors.border),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: EllColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
  );
}

/// Obsidian black background with subtle warm gold top glow matching the reference screenshots.
class EllBackground extends StatelessWidget {
  final Widget child;
  const EllBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: EllColors.bg,
                gradient: RadialGradient(
                  center: Alignment(0.0, -0.78),
                  radius: 1.05,
                  colors: [
                    Color(0x33FFB820),
                    Color(0x142A2310),
                    EllColors.bg,
                  ],
                  stops: [0.0, 0.42, 1.0],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: -90,
          top: 120,
          child: RepaintBoundary(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF1D2D5A).withValues(alpha: 0.28),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: -80,
          bottom: -60,
          child: RepaintBoundary(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    EllColors.gold.withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class EllBrandTitle extends StatelessWidget {
  final double fontSize;
  const EllBrandTitle({super.key, this.fontSize = 34});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: 1.2,
          height: 1.0,
        ),
        children: const [
          TextSpan(
            text: 'ELL ',
            style: TextStyle(color: Colors.white),
          ),
          TextSpan(
            text: 'AUTH',
            style: TextStyle(
              color: EllColors.gold,
              shadows: [
                Shadow(color: EllColors.goldGlow, blurRadius: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class EllGoldButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final double height;
  final IconData? icon;

  const EllGoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.height = 54,
    this.icon,
  });

  @override
  State<EllGoldButton> createState() => _EllGoldButtonState();
}

class _EllGoldButtonState extends State<EllGoldButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null || widget.loading;
    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
      onTapUp: disabled
          ? null
          : (_) {
              setState(() => _pressed = false);
              HapticFeedback.lightImpact();
              widget.onPressed?.call();
            },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Container(
          height: widget.height,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              colors: disabled
                  ? [Colors.grey.shade700, Colors.grey.shade800]
                  : const [Color(0xFFFF9812), Color(0xFFFFD148), Color(0xFFFFA512)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            boxShadow: disabled
                ? []
                : [
                    BoxShadow(
                      color: EllColors.gold.withValues(alpha: _pressed ? 0.25 : 0.45),
                      blurRadius: _pressed ? 10 : 22,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          alignment: Alignment.center,
          child: widget.loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, color: Colors.black, size: 19),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.label,
                      style: const TextStyle(
                        color: Color(0xFF0A0A0D),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class EllGhostButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final double height;
  final IconData? icon;

  const EllGhostButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = 52,
    this.icon,
  });

  @override
  State<EllGhostButton> createState() => _EllGhostButtonState();
}

class _EllGhostButtonState extends State<EllGhostButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        HapticFeedback.selectionClick();
        widget.onPressed?.call();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          height: widget.height,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: Colors.white.withValues(alpha: _pressed ? 0.08 : 0.04),
            border: Border.all(
              color: _pressed ? EllColors.gold.withValues(alpha: 0.7) : EllColors.borderLight,
              width: 1.2,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, color: EllColors.textPrimary, size: 18),
                const SizedBox(width: 8),
              ],
              Text(
                widget.label,
                style: const TextStyle(
                  color: EllColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EllPillInput extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure;
  final bool showGoldDot;
  final TextInputType keyboardType;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;

  const EllPillInput({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.showGoldDot = false,
    this.keyboardType = TextInputType.text,
    this.suffix,
    this.onChanged,
  });

  @override
  State<EllPillInput> createState() => _EllPillInputState();
}

class _EllPillInputState extends State<EllPillInput> {
  final FocusNode _focus = FocusNode();
  bool _focused = false;
  late bool _obscured;

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscure;
    _focus.addListener(() {
      if (mounted) setState(() => _focused = _focus.hasFocus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: EllColors.inputFill.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _focused ? EllColors.gold : EllColors.border,
          width: _focused ? 1.5 : 1.1,
        ),
        boxShadow: _focused
            ? [
                BoxShadow(
                  color: EllColors.gold.withValues(alpha: 0.18),
                  blurRadius: 16,
                  offset: const Offset(0, 2),
                ),
              ]
            : [],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Icon(
            widget.icon,
            size: 20,
            color: _focused ? EllColors.gold : EllColors.textMuted,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              obscureText: _obscured,
              keyboardType: widget.keyboardType,
              onChanged: widget.onChanged,
              style: const TextStyle(color: EllColors.textPrimary, fontSize: 15),
              cursorColor: EllColors.gold,
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: const TextStyle(color: EllColors.textMuted, fontSize: 14.5),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          if (widget.obscure)
            IconButton(
              icon: Icon(
                _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                color: EllColors.textMuted,
                size: 20,
              ),
              onPressed: () => setState(() => _obscured = !_obscured),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            )
          else if (widget.suffix != null)
            widget.suffix!
          else if (widget.showGoldDot)
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: EllColors.gold,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: EllColors.goldGlow, blurRadius: 8)],
              ),
            ),
        ],
      ),
    );
  }
}

/// Smooth, lightweight 60-120fps route transition (GPU fade + slide + slight scale).
class EllPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  final Offset beginOffset;

  EllPageRoute({
    required this.page,
    this.beginOffset = const Offset(0.06, 0.0),
  }) : super(
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 220),
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutExpo,
              reverseCurve: Curves.easeInCubic,
            );
            return RepaintBoundary(
              child: FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: beginOffset,
                    end: Offset.zero,
                  ).animate(curved),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
                    child: child,
                  ),
                ),
              ),
            );
          },
        );
}

OverlayEntry? _activeEllToast;

/// Liquid Stretch floating notice (elastic drop -> stretched glowing pill -> smooth retract).
void showEllToast(BuildContext context, String msg, {bool isError = false}) {
  _activeEllToast?.remove();
  _activeEllToast = null;

  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _LiquidStretchNotice(
      message: msg,
      isError: isError,
      onDone: () {
        if (_activeEllToast == entry) _activeEllToast = null;
        entry.remove();
      },
    ),
  );
  _activeEllToast = entry;
  overlay.insert(entry);
}

class _LiquidStretchNotice extends StatefulWidget {
  final String message;
  final bool isError;
  final VoidCallback onDone;

  const _LiquidStretchNotice({
    required this.message,
    required this.isError,
    required this.onDone,
  });

  @override
  State<_LiquidStretchNotice> createState() => _LiquidStretchNoticeState();
}

class _LiquidStretchNoticeState extends State<_LiquidStretchNotice> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _stretch;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _stretch = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.22, end: 1.04).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.04, end: 1.0).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 10,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 46),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.25).chain(CurveTween(curve: Curves.easeInBack)),
        weight: 16,
      ),
    ]).animate(_ctrl);

    _fade = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 10),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 74),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 16),
    ]).animate(_ctrl);

    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onDone();
      }
    });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.isError ? EllColors.danger : EllColors.gold;
    final topPad = MediaQuery.of(context).padding.top + 14;
    return Positioned(
      top: topPad,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: Center(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, child) {
                final sx = _stretch.value.clamp(0.18, 1.12);
                final sy = 0.85 + (0.15 * sx.clamp(0.0, 1.0));
                return Opacity(
                  opacity: _fade.value.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, (1.0 - _fade.value) * -18),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(sx, sy, 1.0),
                      child: child,
                    ),
                  ),
                );
              },
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xF5141720),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.85), width: 1.3),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                        color: accent,
                        size: 19,
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          widget.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: EllColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp dark metallic card without expensive BackdropFilter blur (60-120fps smooth scrolling).
class EllGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  const EllGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xF0191C26),
              Color(0xF0111319),
            ],
          ),
          border: Border.all(
            color: borderColor ?? EllColors.border,
            width: 1.0,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Lightweight staggered entrance animation (GPU opacity + translate).
class EllFadeSlide extends StatelessWidget {
  final Widget child;
  final int index;

  const EllFadeSlide({
    super.key,
    required this.child,
    this.index = 0,
  });

  @override
  Widget build(BuildContext context) {
    final delayMs = (index * 35).clamp(0, 210);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 260 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) {
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1.0 - v) * 14),
            child: c,
          ),
        );
      },
      child: child,
    );
  }
}

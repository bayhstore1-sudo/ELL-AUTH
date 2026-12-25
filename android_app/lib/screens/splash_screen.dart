import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../api_service.dart';
import '../theme.dart';
import 'auth_screens.dart';
import 'main_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _ringCtrl;
  late final AnimationController _progressCtrl;
  late final AnimationController _introCtrl;
  String _statusText = 'Authenticating...';

  @override
  void initState() {
    super.initState();
    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _progressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..forward();

    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();

    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await ellApi.init();
    if (mounted) {
      setState(() {
        _statusText = ellApi.serverUrl.isEmpty ? 'Initializing...' : 'Authenticating...';
      });
    }
    final hasSession = await ellApi.checkSession();
    await Future<void>.delayed(const Duration(milliseconds: 1450));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      EllPageRoute(
        page: hasSession ? const MainShell() : const LoginScreen(),
        beginOffset: const Offset(0, 0.05),
      ),
    );
  }

  @override
  void dispose() {
    _ringCtrl.dispose();
    _progressCtrl.dispose();
    _introCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _introCtrl, curve: Curves.easeOutCubic);
    final scale = Tween<double>(begin: 0.84, end: 1.0).animate(fade);

    return Scaffold(
      body: EllBackground(
        child: SafeArea(
          child: Center(
            child: FadeTransition(
              opacity: fade,
              child: ScaleTransition(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 240,
                      height: 240,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 195,
                            height: 195,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: EllColors.gold.withValues(alpha: 0.2),
                                  blurRadius: 55,
                                  spreadRadius: 8,
                                ),
                              ],
                            ),
                          ),
                          AnimatedBuilder(
                            animation: _ringCtrl,
                            builder: (context, _) {
                              return Transform.rotate(
                                angle: _ringCtrl.value * 2 * math.pi,
                                child: CustomPaint(
                                  size: const Size(224, 224),
                                  painter: _GoldRingPainter(),
                                ),
                              );
                            },
                          ),
                          Hero(
                            tag: 'ell_logo',
                            child: Image.asset(
                              'assets/images/ell_key_icon.png',
                              width: 122,
                              height: 122,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const EllBrandTitle(fontSize: 38),
                    const SizedBox(height: 10),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      child: Text(
                        _statusText,
                        key: ValueKey(_statusText),
                        style: const TextStyle(
                          color: EllColors.textMuted,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 260,
                      child: Container(
                        height: 12,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF171920),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: EllColors.border),
                        ),
                        child: AnimatedBuilder(
                          animation: _progressCtrl,
                          builder: (context, _) {
                            final t = Curves.easeOutCubic.transform(_progressCtrl.value);
                            return FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: t.clamp(0.08, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFFF9510), Color(0xFFFFD85B)],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: EllColors.gold.withValues(alpha: 0.55),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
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
    );
  }
}

class _GoldRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawCircle(center, radius, trackPaint);

    final rect = Rect.fromCircle(center: center, radius: radius);
    final glowPaint = Paint()
      ..color = EllColors.gold.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 11
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 1.18, false, glowPaint);

    final arcPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0x00FFB820),
          Color(0xFFFFB820),
          Color(0xFFFFEA8A),
        ],
        stops: [0.0, 0.55, 1.0],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5.5;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 1.18, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

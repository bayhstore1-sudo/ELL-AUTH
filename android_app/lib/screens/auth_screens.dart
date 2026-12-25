import 'package:flutter/material.dart';
import '../api_service.dart';
import '../theme.dart';
import 'main_shell.dart';

Future<void> showServerConfigSheet(BuildContext context, {VoidCallback? onSaved}) async {
  final ctrl = TextEditingController(text: ellApi.serverUrl);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EllColors.card,
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: EllColors.borderLight,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Server Netlify URL',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: EllColors.textPrimary),
            ),
            const SizedBox(height: 6),
            const Text(
              'Masukkan URL situs Netlify ELL-AUTH kamu (contoh: https://namasite.netlify.app). Kosongkan jika ingin mencoba Mode Demo lokal.',
              style: TextStyle(fontSize: 13, color: EllColors.textMuted, height: 1.4),
            ),
            const SizedBox(height: 16),
            EllPillInput(
              controller: ctrl,
              hint: 'https://YOUR-SITE.netlify.app',
              icon: Icons.cloud_outlined,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 18),
            EllGoldButton(
              label: 'SIMPAN SERVER',
              icon: Icons.check_rounded,
              onPressed: () async {
                await ellApi.setServerUrl(ctrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  showEllToast(
                    context,
                    ellApi.serverUrl.isEmpty
                        ? 'Mode Demo aktif (URL dikosongkan)'
                        : 'Server disimpan: ${ellApi.serverUrl}',
                  );
                }
                onSaved?.call();
              },
            ),
          ],
        ),
      );
    },
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  late final AnimationController _animCtrl;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _doLogin() async {
    final user = _userCtrl.text.trim();
    final pass = _passCtrl.text;
    if (user.isEmpty || pass.isEmpty) {
      showEllToast(context, 'Masukkan username dan password', isError: true);
      return;
    }
    setState(() => _loading = true);
    final res = await ellApi.login(user, pass);
    if (!mounted) return;
    setState(() => _loading = false);
    if (res['success'] == true) {
      showEllToast(context, res['message']?.toString() ?? 'Login berhasil!');
      Navigator.of(context).pushReplacement(
        EllPageRoute(page: const MainShell(), beginOffset: const Offset(0, 0.06)),
      );
    } else {
      showEllToast(context, res['message']?.toString() ?? 'Login gagal', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f1 = CurvedAnimation(parent: _animCtrl, curve: const Interval(0.0, 0.6, curve: Curves.easeOutCubic));
    final f2 = CurvedAnimation(parent: _animCtrl, curve: const Interval(0.2, 0.85, curve: Curves.easeOutCubic));
    final f3 = CurvedAnimation(parent: _animCtrl, curve: const Interval(0.4, 1.0, curve: Curves.easeOutCubic));

    return Scaffold(
      body: EllBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: 10,
                right: 12,
                child: IconButton(
                  tooltip: 'Atur URL Server Netlify',
                  icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: EllColors.card.withValues(alpha: 0.8),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ellApi.serverUrl.isEmpty ? EllColors.warning : EllColors.border,
                      ),
                    ),
                    child: Icon(
                      ellApi.serverUrl.isEmpty ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
                      color: ellApi.serverUrl.isEmpty ? EllColors.warning : EllColors.gold,
                      size: 19,
                    ),
                  ),
                  onPressed: () => showServerConfigSheet(context, onSaved: () => setState(() {})),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Hero(
                        tag: 'ell_logo',
                        child: Image.asset(
                          'assets/images/ell_key_icon.png',
                          width: 112,
                          height: 112,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FadeTransition(
                        opacity: f1,
                        child: SlideTransition(
                          position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(f1),
                          child: const Column(
                            children: [
                              EllBrandTitle(fontSize: 38),
                              SizedBox(height: 6),
                              Text(
                                'SECURE AUTHENTICATION CLIENT',
                                style: TextStyle(
                                  color: EllColors.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              SizedBox(height: 18),
                              Text(
                                'Welcome back. Sign in to continue.',
                                style: TextStyle(color: Color(0xFFB4BAC8), fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                      FadeTransition(
                        opacity: f2,
                        child: SlideTransition(
                          position: Tween<Offset>(begin: const Offset(0, 0.18), end: Offset.zero).animate(f2),
                          child: Column(
                            children: [
                              EllPillInput(
                                controller: _userCtrl,
                                hint: 'Username',
                                icon: Icons.person_outline_rounded,
                                showGoldDot: true,
                              ),
                              const SizedBox(height: 14),
                              EllPillInput(
                                controller: _passCtrl,
                                hint: 'Password',
                                icon: Icons.lock_outline_rounded,
                                obscure: true,
                              ),
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () => showServerConfigSheet(context, onSaved: () => setState(() {})),
                                  child: Text(
                                    ellApi.serverUrl.isEmpty ? 'Set Netlify Server URL' : 'Server Settings',
                                    style: const TextStyle(color: EllColors.textMuted, fontSize: 12.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FadeTransition(
                        opacity: f3,
                        child: SlideTransition(
                          position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(f3),
                          child: Column(
                            children: [
                              EllGoldButton(
                                label: 'LOGIN',
                                loading: _loading,
                                onPressed: _doLogin,
                              ),
                              const SizedBox(height: 14),
                              EllGhostButton(
                                label: 'CREATE ACCOUNT',
                                onPressed: () {
                                  Navigator.of(context).push(
                                    EllPageRoute(
                                      page: const RegisterScreen(),
                                      beginOffset: const Offset(0.14, 0),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 16),
                              if (ellApi.serverUrl.isEmpty)
                                GestureDetector(
                                  onTap: () => showServerConfigSheet(context, onSaved: () => setState(() {})),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: EllColors.warning.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: EllColors.warning.withValues(alpha: 0.4)),
                                    ),
                                    child: const Text(
                                      'Mode Demo Lokal • Ketuk ikon cloud untuk hubungkan Netlify',
                                      style: TextStyle(color: EllColors.goldBright, fontSize: 11),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with SingleTickerProviderStateMixin {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  late final AnimationController _animCtrl;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _doRegister() async {
    final user = _userCtrl.text.trim();
    final pass = _passCtrl.text;
    if (user.length < 3) {
      showEllToast(context, 'Username minimal 3 karakter', isError: true);
      return;
    }
    if (pass.length < 4) {
      showEllToast(context, 'Password minimal 4 karakter', isError: true);
      return;
    }
    setState(() => _loading = true);
    final res = await ellApi.register(user, pass);
    if (!mounted) return;
    setState(() => _loading = false);
    if (res['success'] == true) {
      showEllToast(context, res['message']?.toString() ?? 'Akun berhasil dibuat!');
      Navigator.of(context).pushAndRemoveUntil(
        EllPageRoute(page: const MainShell(), beginOffset: const Offset(0, 0.06)),
        (route) => false,
      );
    } else {
      showEllToast(context, res['message']?.toString() ?? 'Registrasi gagal', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic);
    return Scaffold(
      body: EllBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Hero(
                    tag: 'ell_logo',
                    child: Image.asset(
                      'assets/images/ell_key_icon.png',
                      width: 108,
                      height: 108,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const EllBrandTitle(fontSize: 36),
                  const SizedBox(height: 14),
                  FadeTransition(
                    opacity: fade,
                    child: SlideTransition(
                      position: Tween<Offset>(begin: const Offset(0, 0.14), end: Offset.zero).animate(fade),
                      child: Column(
                        children: [
                          RichText(
                            text: const TextSpan(
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 0.6),
                              children: [
                                TextSpan(text: 'CREATE ', style: TextStyle(color: EllColors.gold)),
                                TextSpan(text: 'ACCOUNT', style: TextStyle(color: Colors.white)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Sign up to get started',
                            style: TextStyle(color: EllColors.textMuted, fontSize: 13.5),
                          ),
                          const SizedBox(height: 28),
                          EllPillInput(
                            controller: _userCtrl,
                            hint: 'Username',
                            icon: Icons.person_outline_rounded,
                          ),
                          const SizedBox(height: 14),
                          EllPillInput(
                            controller: _passCtrl,
                            hint: 'Password',
                            icon: Icons.lock_outline_rounded,
                            obscure: true,
                          ),
                          const SizedBox(height: 46),
                          EllGoldButton(
                            label: 'CREATE ACCOUNT',
                            loading: _loading,
                            onPressed: _doRegister,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'Already have an account? ',
                                style: TextStyle(color: EllColors.textMuted, fontSize: 13.5),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.of(context).pop(),
                                child: const Text(
                                  'Sign In',
                                  style: TextStyle(color: EllColors.gold, fontSize: 13.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: 190,
                            child: EllGhostButton(
                              label: 'BACK TO LOGIN',
                              height: 44,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

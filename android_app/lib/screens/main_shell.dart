import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api_service.dart';
import '../theme.dart';
import 'auth_screens.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  int _prevTab = 0;
  bool _refreshing = false;
  String _userFilter = 'ALL'; // ALL | ACTIVE | EXPIRED
  String _credLang = 'csharp'; // csharp | cpp | python
  final _userSearchCtrl = TextEditingController();

  String _buildCredSnippet(Map<String, dynamic> app) {
    final name = (app['name'] ?? '').toString();
    final ownerid = (app['ownerid'] ?? '').toString();
    final version = (app['version'] ?? '1.0').toString();
    if (_credLang == 'cpp') {
      return 'EllAuth::api KeyAuthApp(\n'
          '    "$name",\n'
          '    "$ownerid",\n'
          '    "$version"\n'
          ');';
    }
    if (_credLang == 'python') {
      return 'keyauthapp = api(\n'
          '    name="$name",\n'
          '    ownerid="$ownerid",\n'
          '    version="$version"\n'
          ')';
    }
    return 'public static api KeyAuthApp = new api(\n'
        '    name: "$name",\n'
        '    ownerid: "$ownerid",\n'
        '    version: "$version"\n'
        '    //path: @"Your_Path_Here"\n'
        ');';
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _userSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    await ellApi.callAdmin('get_state');
    if (mounted) setState(() => _refreshing = false);
  }

  void _setTab(int index) {
    if (index == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _prevTab = _tab;
      _tab = index;
    });
  }

  List<Map<String, dynamic>> _list(String key) {
    return List<Map<String, dynamic>>.from(
      (ellApi.state[key] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
    );
  }

  String _formatDate(dynamic ts) {
    final sec = int.tryParse(ts?.toString() ?? '0') ?? 0;
    if (sec <= 0) return 'N/A';
    final d = DateTime.fromMillisecondsSinceEpoch(sec * 1000).toLocal();
    String p(int v) => v.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
  }

  Map<String, dynamic> _expiryInfo(dynamic expRaw) {
    final exp = int.tryParse(expRaw?.toString() ?? '0') ?? 0;
    if (exp == 0) {
      return {'date': 'Lifetime', 'left': 'Never', 'expired': false};
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final diff = exp - now;
    if (diff <= 0) {
      return {'date': _formatDate(exp), 'left': 'Expired', 'expired': true};
    }
    final d = diff ~/ 86400;
    final h = (diff % 86400) ~/ 3600;
    final m = (diff % 3600) ~/ 60;
    String left;
    if (d > 0) {
      left = '${d}d ${h}h left';
    } else if (h > 0) {
      left = '${h}h ${m}m left';
    } else {
      left = '${m < 1 ? 1 : m}m left';
    }
    return {'date': _formatDate(exp), 'left': left, 'expired': false};
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    showEllToast(context, '$label disalin!');
  }

  void _showSettingsSheet() {
    final username = ellApi.admin?['username']?.toString() ?? 'Admin';
    final mode = ellApi.storageMode;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: EllColors.card,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(color: EllColors.borderLight, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: EllColors.gold.withValues(alpha: 0.16),
                    child: const Icon(Icons.admin_panel_settings_rounded, color: EllColors.gold, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(username, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        Text(
                          ellApi.serverUrl.isEmpty ? 'Mode Demo Lokal' : ellApi.serverUrl,
                          style: const TextStyle(fontSize: 12, color: EllColors.textMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: EllColors.bgElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: EllColors.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      mode == 'blobs'
                          ? Icons.verified_rounded
                          : (mode == 'tmp' ? Icons.warning_amber_rounded : Icons.offline_bolt_rounded),
                      color: mode == 'blobs'
                          ? EllColors.success
                          : (mode == 'tmp' ? EllColors.warning : EllColors.textMuted),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        mode == 'blobs'
                            ? 'Netlify Blobs (Permanen)'
                            : (mode == 'tmp'
                                ? 'Temp /tmp (Bisa kereset — cek Blobs!)'
                                : 'Offline / Demo Mode'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              EllGhostButton(
                label: 'ATUR SERVER NETLIFY URL',
                icon: Icons.cloud_outlined,
                onPressed: () {
                  Navigator.pop(ctx);
                  showServerConfigSheet(context, onSaved: _refresh);
                },
              ),
              const SizedBox(height: 10),
              EllGoldButton(
                label: 'LOGOUT',
                icon: Icons.logout_rounded,
                height: 48,
                onPressed: () async {
                  Navigator.pop(ctx);
                  await ellApi.logout();
                  if (!mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    EllPageRoute(page: const LoginScreen(), beginOffset: const Offset(-0.08, 0)),
                    (route) => false,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showCreateAppSheet() {
    final nameCtrl = TextEditingController();
    final verCtrl = TextEditingController(text: '1.0');
    final descCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EllColors.card,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Create Application', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            EllPillInput(controller: nameCtrl, hint: 'Application Name', icon: Icons.apps_rounded),
            const SizedBox(height: 10),
            EllPillInput(controller: verCtrl, hint: 'Version (e.g. 1.0)', icon: Icons.tag_rounded),
            const SizedBox(height: 10),
            EllPillInput(controller: descCtrl, hint: 'Description (optional)', icon: Icons.notes_rounded),
            const SizedBox(height: 18),
            EllGoldButton(
              label: 'CREATE APPLICATION',
              onPressed: () async {
                final res = await ellApi.callAdmin('create_app', {
                  'name': nameCtrl.text.trim(),
                  'version': verCtrl.text.trim().isEmpty ? '1.0' : verCtrl.text.trim(),
                  'description': descCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (!mounted) return;
                if (res['success'] == true) {
                  if (res['app'] is Map && res['app']['id'] != null) {
                    ellApi.selectApp(res['app']['id'].toString());
                  }
                  showEllToast(context, 'Aplikasi dibuat!');
                } else {
                  showEllToast(context, res['message']?.toString() ?? 'Gagal membuat aplikasi', isError: true);
                }
                setState(() {});
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateUserSheet() {
    final app = ellApi.selectedApp;
    if (app == null) {
      showEllToast(context, 'Pilih aplikasi terlebih dahulu', isError: true);
      return;
    }
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final durationCtrl = TextEditingController(); // Dibiarkan kosong agar diisi sendiri
    String durationUnit = 'day'; // 'day' | 'hour'
    bool lockHwid = true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EllColors.card,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Create User • ${app['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                EllPillInput(controller: userCtrl, hint: 'Username', icon: Icons.person_outline_rounded),
                const SizedBox(height: 10),
                EllPillInput(controller: passCtrl, hint: 'Password', icon: Icons.lock_outline_rounded, obscure: true),
                const SizedBox(height: 14),
                const Text('Durasi Aktif', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: EllColors.textMuted)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final opt in const [('day', 'Day Only'), ('hour', 'Hour Only')])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: opt.$1 == 'day' ? 8 : 0),
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setSheet(() => durationUnit = opt.$1);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: durationUnit == opt.$1 ? EllColors.gold : EllColors.bgElevated,
                                border: Border.all(
                                  color: durationUnit == opt.$1 ? EllColors.goldBright : EllColors.border,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                opt.$2,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: durationUnit == opt.$1 ? Colors.black : EllColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                EllPillInput(
                  controller: durationCtrl,
                  hint: durationUnit == 'hour'
                      ? 'Isi jumlah jam (0 = Lifetime)'
                      : 'Isi jumlah hari (0 = Lifetime)',
                  icon: durationUnit == 'hour' ? Icons.schedule_rounded : Icons.calendar_today_rounded,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: EllColors.bgElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: lockHwid ? EllColors.gold.withValues(alpha: 0.55) : EllColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        lockHwid ? Icons.phonelink_lock_rounded : Icons.lock_open_rounded,
                        color: lockHwid ? EllColors.gold : EllColors.textMuted,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              lockHwid ? 'LOCK HWID: ON' : 'LOCK HWID: OFF',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: lockHwid ? EllColors.goldBright : EllColors.textPrimary,
                              ),
                            ),
                            Text(
                              lockHwid
                                  ? 'Hanya bisa dipakai 1 komputer (mengunci HWID)'
                                  : 'Bebas dipakai semua orang tanpa lock 1 komputer',
                              style: const TextStyle(fontSize: 11.2, color: EllColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: lockHwid,
                        activeThumbColor: Colors.black,
                        activeTrackColor: EllColors.gold,
                        inactiveThumbColor: EllColors.textMuted,
                        inactiveTrackColor: EllColors.border,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          setSheet(() => lockHwid = v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                EllGoldButton(
                  label: 'CREATE USER',
                  onPressed: () async {
                    final rawVal = durationCtrl.text.trim();
                    if (userCtrl.text.trim().isEmpty) {
                      showEllToast(context, 'Username wajib diisi', isError: true);
                      return;
                    }
                    if (rawVal.isEmpty) {
                      showEllToast(
                        context,
                        durationUnit == 'hour' ? 'Isi jumlah jam terlebih dahulu!' : 'Isi jumlah hari terlebih dahulu!',
                        isError: true,
                      );
                      return;
                    }
                    final res = await ellApi.callAdmin('create_user', {
                      'appId': app['id'],
                      'username': userCtrl.text.trim(),
                      'pass': passCtrl.text,
                      'durationUnit': durationUnit,
                      'durationValue': rawVal,
                      'lockHwid': lockHwid,
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (!mounted) return;
                    if (res['success'] == true) {
                      showEllToast(context, 'User berhasil ditambahkan!');
                    } else {
                      showEllToast(context, res['message']?.toString() ?? 'Gagal membuat user', isError: true);
                    }
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSetExpirySheet(Map<String, dynamic> user) {
    final durationCtrl = TextEditingController(); // Kosong agar user isi sendiri
    String durationUnit = (user['durationUnit'] == 'hour') ? 'hour' : 'day';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EllColors.card,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Set Expiry • ${user['username']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final opt in const [('day', 'Day Only'), ('hour', 'Hour Only')])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: opt.$1 == 'day' ? 8 : 0),
                        child: GestureDetector(
                          onTap: () => setSheet(() => durationUnit = opt.$1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: durationUnit == opt.$1 ? EllColors.gold : EllColors.bgElevated,
                              border: Border.all(
                                color: durationUnit == opt.$1 ? EllColors.goldBright : EllColors.border,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              opt.$2,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: durationUnit == opt.$1 ? Colors.black : EllColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              EllPillInput(
                controller: durationCtrl,
                hint: durationUnit == 'hour' ? 'Isi jumlah jam (0 = Lifetime)' : 'Isi jumlah hari (0 = Lifetime)',
                icon: Icons.event_available_rounded,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 16),
              EllGoldButton(
                label: 'SIMPAN EXPIRY',
                onPressed: () async {
                  final rawVal = durationCtrl.text.trim();
                  if (rawVal.isEmpty) {
                    showEllToast(context, 'Isi durasi terlebih dahulu!', isError: true);
                    return;
                  }
                  final res = await ellApi.callAdmin('set_user_expiry', {
                    'id': user['id'],
                    'durationUnit': durationUnit,
                    'durationValue': rawVal,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (!mounted) return;
                  showEllToast(
                    context,
                    res['success'] == true ? 'Expiry diperbarui!' : (res['message']?.toString() ?? 'Gagal'),
                    isError: res['success'] != true,
                  );
                  setState(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showGenLicenseSheet() {
    final app = ellApi.selectedApp;
    if (app == null) {
      showEllToast(context, 'Pilih aplikasi terlebih dahulu', isError: true);
      return;
    }
    final prefixCtrl = TextEditingController(text: 'ELL');
    final daysCtrl = TextEditingController(text: '30');
    final countCtrl = TextEditingController(text: '1');
    final levelCtrl = TextEditingController(text: '1');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EllColors.card,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Generate License • ${app['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            EllPillInput(controller: prefixCtrl, hint: 'Prefix (ELL)', icon: Icons.short_text_rounded),
            const SizedBox(height: 10),
            EllPillInput(controller: daysCtrl, hint: 'Days (0 = Lifetime)', icon: Icons.timer_outlined, keyboardType: TextInputType.number),
            const SizedBox(height: 10),
            EllPillInput(controller: countCtrl, hint: 'Count (1-50)', icon: Icons.numbers_rounded, keyboardType: TextInputType.number),
            const SizedBox(height: 10),
            EllPillInput(controller: levelCtrl, hint: 'Level', icon: Icons.military_tech_outlined, keyboardType: TextInputType.number),
            const SizedBox(height: 18),
            EllGoldButton(
              label: 'GENERATE KEY(S)',
              onPressed: () async {
                final res = await ellApi.callAdmin('create_license', {
                  'appId': app['id'],
                  'prefix': prefixCtrl.text.trim(),
                  'days': daysCtrl.text.trim(),
                  'count': countCtrl.text.trim(),
                  'level': levelCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (!mounted) return;
                showEllToast(
                  context,
                  res['success'] == true ? 'License key berhasil dibuat!' : (res['message']?.toString() ?? 'Gagal'),
                  isError: res['success'] != true,
                );
                setState(() {});
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showAddVarSheet() {
    final app = ellApi.selectedApp;
    if (app == null) {
      showEllToast(context, 'Pilih aplikasi terlebih dahulu', isError: true);
      return;
    }
    final nameCtrl = TextEditingController();
    final valCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EllColors.card,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Save Variable • ${app['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            EllPillInput(controller: nameCtrl, hint: 'Variable Name', icon: Icons.data_object_rounded),
            const SizedBox(height: 10),
            EllPillInput(controller: valCtrl, hint: 'Value', icon: Icons.edit_note_rounded),
            const SizedBox(height: 18),
            EllGoldButton(
              label: 'SIMPAN VARIABLE',
              onPressed: () async {
                final res = await ellApi.callAdmin('set_var', {
                  'appId': app['id'],
                  'name': nameCtrl.text.trim(),
                  'value': valCtrl.text,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (!mounted) return;
                showEllToast(
                  context,
                  res['success'] == true ? 'Variable disimpan!' : (res['message']?.toString() ?? 'Gagal menyimpan variable'),
                  isError: res['success'] != true,
                );
                setState(() {});
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apps = _list('apps');
    final activeApp = ellApi.selectedApp;
    final storage = ellApi.storageMode;
    final storageColor = storage == 'blobs'
        ? EllColors.success
        : (storage == 'tmp' ? EllColors.warning : EllColors.textMuted);

    return Scaffold(
      body: EllBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Top header bar
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 14, 10),
                child: Row(
                  children: [
                    Hero(
                      tag: 'ell_logo',
                      child: Image.asset('assets/images/ell_key_icon.png', width: 32, height: 32, fit: BoxFit.contain),
                    ),
                    const SizedBox(width: 8),
                    const EllBrandTitle(fontSize: 22),
                    const Spacer(),
                    GestureDetector(
                      onTap: _refresh,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: EllColors.card.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: storageColor.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(color: storageColor, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              storage == 'blobs' ? 'Blobs' : (storage == 'tmp' ? '/tmp' : 'Demo'),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: storageColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _showSettingsSheet,
                      icon: const Icon(Icons.settings_outlined, color: EllColors.textPrimary),
                    ),
                  ],
                ),
              ),

              // Active App pill selector strip
              if (apps.isNotEmpty)
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    scrollDirection: Axis.horizontal,
                    itemCount: apps.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final a = apps[i];
                      final isSel = activeApp != null && activeApp['id'] == a['id'];
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => ellApi.selectApp(a['id'].toString()));
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: isSel
                                ? const LinearGradient(colors: [Color(0xFFFF9A12), Color(0xFFFFCF4A)])
                                : null,
                            color: isSel ? null : EllColors.card,
                            border: Border.all(
                              color: isSel ? EllColors.goldBright : EllColors.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.apps_rounded,
                                size: 14,
                                color: isSel ? Colors.black : EllColors.gold,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                a['name']?.toString() ?? 'App',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: isSel ? Colors.black : EllColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

              const SizedBox(height: 8),

              // Main animated tab body
              Expanded(
                child: RefreshIndicator(
                  color: EllColors.gold,
                  backgroundColor: EllColors.card,
                  onRefresh: _refresh,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutExpo,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) {
                      final dir = _tab >= _prevTab ? 1.0 : -1.0;
                      return RepaintBoundary(
                        child: FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: Offset(0.045 * dir, 0),
                              end: Offset.zero,
                            ).animate(anim),
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.985, end: 1.0).animate(anim),
                              child: child,
                            ),
                          ),
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey(_tab),
                      child: _buildCurrentTab(activeApp),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: _tab == 3
          ? null
          : FloatingActionButton(
              backgroundColor: EllColors.gold,
              foregroundColor: Colors.black,
              elevation: 8,
              shape: const CircleBorder(),
              onPressed: () {
                HapticFeedback.lightImpact();
                if (_tab == 0) _showCreateAppSheet();
                if (_tab == 1) _showGenLicenseSheet();
                if (_tab == 2) _showCreateUserSheet();
                if (_tab == 4) _showAddVarSheet();
              },
              child: const Icon(Icons.add_rounded, size: 28),
            ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    const items = [
      (Icons.dashboard_rounded, 'Apps'),
      (Icons.vpn_key_rounded, 'Keys'),
      (Icons.people_alt_rounded, 'Users'),
      (Icons.bolt_rounded, 'Sessions'),
      (Icons.tune_rounded, 'Vars'),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xEE101218),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: EllColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(items.length, (i) {
          final active = _tab == i;
          return GestureDetector(
            onTap: () => _setTab(i),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(horizontal: active ? 14 : 10, vertical: 8),
              decoration: BoxDecoration(
                color: active ? EllColors.gold.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                border: active ? Border.all(color: EllColors.gold.withValues(alpha: 0.45)) : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    items[i].$1,
                    size: 21,
                    color: active ? EllColors.gold : EllColors.textMuted,
                  ),
                  if (active) ...[
                    const SizedBox(width: 6),
                    Text(
                      items[i].$2,
                      style: const TextStyle(
                        color: EllColors.goldBright,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCurrentTab(Map<String, dynamic>? app) {
    switch (_tab) {
      case 0:
        return _buildAppsTab(app);
      case 1:
        return _buildLicensesTab(app);
      case 2:
        return _buildUsersTab(app);
      case 3:
        return _buildSessionsTab(app);
      default:
        return _buildVarsTab(app);
    }
  }

  Widget _statCard(String label, String value, IconData icon, Color accent) {
    return EllGlassCard(
      padding: const EdgeInsets.all(14),
      borderColor: accent.withValues(alpha: 0.28),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                Text(label, style: const TextStyle(fontSize: 11, color: EllColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppsTab(Map<String, dynamic>? activeApp) {
    final apps = _list('apps');
    final users = _list('users');
    final sessions = _list('sessions');
    final activeCount = apps.where((a) => a['status'] == 'ACTIVE').length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        if (_refreshing)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(color: EllColors.gold, backgroundColor: EllColors.card),
          ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.15,
          children: [
            EllFadeSlide(index: 0, child: _statCard('Total Apps', '${apps.length}', Icons.apps_rounded, EllColors.gold)),
            EllFadeSlide(index: 1, child: _statCard('Active Apps', '$activeCount', Icons.check_circle_rounded, EllColors.success)),
            EllFadeSlide(index: 2, child: _statCard('Total Users', '${users.length}', Icons.people_alt_rounded, EllColors.goldBright)),
            EllFadeSlide(index: 3, child: _statCard('Sessions', '${sessions.length}', Icons.bolt_rounded, const Color(0xFF60A5FA))),
          ],
        ),
        if (activeApp != null) ...[
          const SizedBox(height: 16),
          EllFadeSlide(
            index: 2,
            child: EllGlassCard(
              borderColor: EllColors.gold.withValues(alpha: 0.35),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.code_rounded, color: EllColors.gold, size: 19),
                      const SizedBox(width: 8),
                      const Text('Credentials', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          final snippet = _buildCredSnippet(activeApp);
                          final label = _credLang == 'cpp' ? 'C++' : (_credLang == 'python' ? 'Python' : 'C#');
                          _copy(snippet, 'Credentials ($label)');
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16, color: EllColors.gold),
                        label: const Text('Copy', style: TextStyle(color: EllColors.gold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (final lang in const [
                        ('csharp', 'C#'),
                        ('cpp', 'C++'),
                        ('python', 'Python'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _credLang = lang.$1);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: _credLang == lang.$1 ? EllColors.gold : EllColors.bgElevated,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: _credLang == lang.$1 ? EllColors.goldBright : EllColors.border,
                                ),
                              ),
                              child: Text(
                                lang.$2,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _credLang == lang.$1 ? Colors.black : EllColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      key: ValueKey('${activeApp['id']}_$_credLang'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF090A0E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: EllColors.border),
                      ),
                      child: SelectableText(
                        _buildCredSnippet(activeApp),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.2,
                          color: EllColors.goldBright,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'SDK default: ${ellApi.serverUrl.isEmpty ? EllApiService.defaultServerUrl : ellApi.serverUrl}/api/1.2/',
                    style: const TextStyle(fontSize: 11, color: EllColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text('My Applications', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: EllColors.textMuted)),
        const SizedBox(height: 10),
        if (apps.isEmpty)
          const EllGlassCard(
            child: Center(child: Text('Belum ada aplikasi. Tekan + untuk membuat.', style: TextStyle(color: EllColors.textMuted))),
          ),
        ...apps.map((a) {
          final isAct = a['status'] == 'ACTIVE';
          final usrCount = users.where((u) => u['appId'] == a['id']).length;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: EllGlassCard(
              borderColor: (activeApp != null && activeApp['id'] == a['id'])
                  ? EllColors.gold.withValues(alpha: 0.65)
                  : EllColors.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          a['name']?.toString() ?? '-',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      _pill(isAct ? 'ACTIVE' : 'PAUSED', isAct ? EllColors.success : EllColors.warning),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'v${a['version']} • $usrCount users • ID: ${a['ownerid']}',
                    style: const TextStyle(fontSize: 12, color: EllColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _miniBtn(isAct ? 'Pause' : 'Resume', EllColors.warning, () async {
                        await ellApi.callAdmin('toggle_pause', {'id': a['id']});
                        setState(() {});
                      }),
                      const SizedBox(width: 8),
                      _miniBtn('Select', EllColors.gold, () {
                        setState(() => ellApi.selectApp(a['id'].toString()));
                        showEllToast(context, '${a['name']} dipilih');
                      }),
                      const SizedBox(width: 8),
                      _miniBtn('Delete', EllColors.danger, () async {
                        await ellApi.callAdmin('delete_app', {'id': a['id']});
                        setState(() {});
                        if (mounted) showEllToast(context, 'Aplikasi dihapus', isError: true);
                      }),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLicensesTab(Map<String, dynamic>? app) {
    final lics = app == null
        ? <Map<String, dynamic>>[]
        : _list('licenses').where((l) => l['appId'] == app['id']).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        Text(
          'Licenses • ${app?['name'] ?? '-'} (${lics.length})',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        if (lics.isEmpty)
          const EllGlassCard(
            child: Center(child: Text('Belum ada license key. Tekan + untuk generate.', style: TextStyle(color: EllColors.textMuted))),
          ),
        ...lics.map((l) {
          final banned = l['banned'] == true;
          final used = l['used'] == true;
          final daysNum = num.tryParse(l['days']?.toString() ?? '0') ?? 0;
          final dur = daysNum == 0 ? 'Lifetime' : '${daysNum}d';
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: EllGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l['key']?.toString() ?? '-',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5, fontWeight: FontWeight.w700, color: EllColors.goldBright),
                        ),
                      ),
                      _pill(
                        banned ? 'BANNED' : (used ? 'USED' : 'UNUSED'),
                        banned ? EllColors.danger : (used ? EllColors.textMuted : EllColors.success),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Duration: $dur • Level: ${l['level'] ?? 1} • Used by: ${(l['usedBy'] ?? '').toString().isEmpty ? '-' : l['usedBy']}',
                    style: const TextStyle(fontSize: 12, color: EllColors.textMuted),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _miniBtn('Copy', EllColors.gold, () => _copy(l['key'].toString(), 'License key')),
                      const SizedBox(width: 8),
                      _miniBtn(banned ? 'Unban' : 'Ban', EllColors.warning, () async {
                        await ellApi.callAdmin('ban_license', {'id': l['id']});
                        setState(() {});
                      }),
                      const SizedBox(width: 8),
                      _miniBtn('Delete', EllColors.danger, () async {
                        await ellApi.callAdmin('delete_license', {'id': l['id']});
                        setState(() {});
                      }),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildUsersTab(Map<String, dynamic>? app) {
    final q = _userSearchCtrl.text.toLowerCase();
    final allUsers = app == null
        ? <Map<String, dynamic>>[]
        : _list('users').where((u) => u['appId'] == app['id']).toList();

    final users = allUsers.where((u) {
      final exp = _expiryInfo(u['expiresAt']);
      final isBad = (u['banned'] == true) || exp['expired'] == true;
      if (_userFilter == 'ACTIVE' && isBad) return false;
      if (_userFilter == 'EXPIRED' && !isBad) return false;
      if (q.isNotEmpty && !(u['username'] ?? '').toString().toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        EllPillInput(
          controller: _userSearchCtrl,
          hint: 'Search Users...',
          icon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Row(
          children: ['ALL', 'ACTIVE', 'EXPIRED'].map((f) {
            final sel = _userFilter == f;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => _userFilter = f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: sel ? EllColors.gold : EllColors.card,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: sel ? EllColors.goldBright : EllColors.border),
                  ),
                  child: Text(
                    f,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: sel ? Colors.black : EllColors.textMuted,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        if (users.isEmpty)
          const EllGlassCard(
            child: Center(child: Text('Tidak ada user. Tekan + untuk menambah user.', style: TextStyle(color: EllColors.textMuted))),
          ),
        ...users.map((u) {
          final banned = u['banned'] == true;
          final lockHwid = u['lockHwid'] != false;
          final exp = _expiryInfo(u['expiresAt']);
          final isBad = banned || exp['expired'] == true;
          final uid = (u['id'] ?? '').toString();
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context)
                    .push(
                      EllPageRoute(
                        page: UserDetailScreen(
                          user: u,
                          expiryInfo: exp,
                          onUpdated: () => setState(() {}),
                          onSetExpiry: () => _showSetExpirySheet(u),
                        ),
                      ),
                    )
                    .then((_) {
                  if (mounted) setState(() {});
                });
              },
              child: EllGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Hero(
                          tag: 'user_avatar_$uid',
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: EllColors.gold.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                              border: Border.all(color: EllColors.gold.withValues(alpha: 0.45)),
                            ),
                            child: const Icon(Icons.person_rounded, color: EllColors.gold, size: 17),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Hero(
                            tag: 'user_name_$uid',
                            child: Material(
                              color: Colors.transparent,
                              child: Text(
                                u['username']?.toString() ?? '-',
                                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: EllColors.textPrimary),
                              ),
                            ),
                          ),
                        ),
                        Hero(
                          tag: 'user_status_$uid',
                          child: Material(
                            color: Colors.transparent,
                            child: _pill(
                              banned ? 'BANNED' : (exp['expired'] == true ? 'EXPIRED' : 'ACTIVE'),
                              isBad ? EllColors.danger : EllColors.success,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _kvRow('Expires', exp['date'].toString(), 'Time Left', exp['left'].toString(), highlightRight: !isBad),
                    const SizedBox(height: 4),
                    _kvRow('IP', (u['ip'] ?? 'N/A').toString(), 'HWID Bound', (u['hwid'] ?? '').toString().isNotEmpty ? 'Yes' : 'No'),
                    const SizedBox(height: 4),
                    _kvRow('Created', _formatDate(u['createdAt']), 'LOCK HWID', lockHwid ? 'ON' : 'OFF', highlightRight: lockHwid),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _miniBtn(lockHwid ? 'HWID: ON' : 'HWID: OFF', lockHwid ? EllColors.gold : EllColors.textMuted, () async {
                          final res = await ellApi.callAdmin('toggle_hwid_lock', {'id': u['id']});
                          setState(() {});
                          if (mounted) {
                            final nowOn = res['user']?['lockHwid'] != false;
                            showEllToast(context, 'LOCK HWID: ${nowOn ? "ON" : "OFF"}');
                          }
                        }),
                        _miniBtn('Reset HWID', EllColors.goldBright, () async {
                          final res = await ellApi.callAdmin('reset_hwid', {'id': u['id']});
                          setState(() {});
                          if (mounted) {
                            showEllToast(
                              context,
                              res['success'] == true ? 'HWID direset!' : (res['message']?.toString() ?? 'Gagal reset HWID'),
                              isError: res['success'] != true,
                            );
                          }
                        }),
                        _miniBtn('Set Expiry', const Color(0xFF60A5FA), () => _showSetExpirySheet(u)),
                        _miniBtn(banned ? 'Unban' : 'Ban', EllColors.warning, () async {
                          final res = await ellApi.callAdmin('ban_user', {'id': u['id']});
                          setState(() {});
                          if (mounted) {
                            showEllToast(
                              context,
                              res['success'] == true
                                  ? (banned ? 'User di-unban' : 'User di-ban')
                                  : (res['message']?.toString() ?? 'Gagal'),
                              isError: res['success'] != true,
                            );
                          }
                        }),
                        _miniBtn('Delete', EllColors.danger, () async {
                          final res = await ellApi.callAdmin('delete_user', {'id': u['id']});
                          setState(() {});
                          if (mounted) {
                            showEllToast(
                              context,
                              res['success'] == true ? 'User dihapus permanen!' : (res['message']?.toString() ?? 'Gagal menghapus user'),
                              isError: res['success'] != true,
                            );
                          }
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSessionsTab(Map<String, dynamic>? app) {
    final sessions = app == null
        ? <Map<String, dynamic>>[]
        : _list('sessions').where((s) => s['appId'] == app['id']).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        Text('Active Sessions • ${sessions.length}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (sessions.isEmpty)
          const EllGlassCard(
            child: Center(child: Text('Belum ada sesi client aktif.', style: TextStyle(color: EllColors.textMuted))),
          ),
        ...sessions.map((s) {
          final id = (s['id'] ?? '').toString();
          final valid = s['validated'] == true;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: EllGlassCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s['user']?.toString() ?? 'guest',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${s['ip']} • ${id.length > 10 ? '${id.substring(0, 10)}...' : id}',
                          style: const TextStyle(color: EllColors.textMuted, fontSize: 12, fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                  _pill(valid ? 'VALID' : 'GUEST', valid ? EllColors.success : EllColors.warning),
                  const SizedBox(width: 8),
                  _miniBtn('Kill', EllColors.danger, () async {
                    await ellApi.callAdmin('kill_session', {'id': s['id']});
                    setState(() {});
                  }),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildVarsTab(Map<String, dynamic>? app) {
    final vars = app == null
        ? <Map<String, dynamic>>[]
        : _list('vars').where((v) => v['appId'] == app['id']).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        Text('Remote Variables • ${vars.length}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (vars.isEmpty)
          const EllGlassCard(
            child: Center(child: Text('Belum ada variable. Tekan + untuk menambah.', style: TextStyle(color: EllColors.textMuted))),
          ),
        ...vars.map((v) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EllGlassCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v['name']?.toString() ?? '-',
                            style: const TextStyle(fontFamily: 'monospace', color: EllColors.goldBright, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(v['value']?.toString() ?? '', style: const TextStyle(color: EllColors.textPrimary, fontSize: 13)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: EllColors.danger),
                      onPressed: () async {
                        await ellApi.callAdmin('delete_var', {'id': v['id']});
                        setState(() {});
                      },
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _kvRow(String k1, String v1, String k2, String v2, {bool highlightRight = false}) {
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 12),
              children: [
                TextSpan(text: '$k1: ', style: const TextStyle(color: EllColors.textMuted)),
                TextSpan(text: v1, style: const TextStyle(color: EllColors.textPrimary, fontWeight: FontWeight.w600)),
              ],
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 12),
            children: [
              TextSpan(text: '$k2: ', style: const TextStyle(color: EllColors.textMuted)),
              TextSpan(
                text: v2,
                style: TextStyle(
                  color: highlightRight ? EllColors.goldBright : EllColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4),
      ),
    );
  }

  Widget _miniBtn(String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class UserDetailScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final Map<String, dynamic> expiryInfo;
  final VoidCallback onUpdated;
  final VoidCallback onSetExpiry;

  const UserDetailScreen({
    super.key,
    required this.user,
    required this.expiryInfo,
    required this.onUpdated,
    required this.onSetExpiry,
  });

  @override
  State<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends State<UserDetailScreen> {
  late bool _lockHwid;
  late bool _banned;
  late String _hwid;

  @override
  void initState() {
    super.initState();
    _lockHwid = widget.user['lockHwid'] != false;
    _banned = widget.user['banned'] == true;
    _hwid = (widget.user['hwid'] ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final uid = (widget.user['id'] ?? '').toString();
    final isBad = _banned || widget.expiryInfo['expired'] == true;
    final statusColor = isBad ? EllColors.danger : EllColors.success;
    final statusLabel = _banned ? 'BANNED' : (widget.expiryInfo['expired'] == true ? 'EXPIRED' : 'ACTIVE');

    return Scaffold(
      body: EllBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: EllColors.textPrimary),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Text('User Detail', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 16),
              EllGlassCard(
                borderColor: EllColors.gold.withValues(alpha: 0.4),
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Hero(
                      tag: 'user_avatar_$uid',
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: EllColors.gold.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                          border: Border.all(color: EllColors.gold, width: 1.8),
                        ),
                        child: const Icon(Icons.person_rounded, color: EllColors.gold, size: 38),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Hero(
                      tag: 'user_name_$uid',
                      child: Material(
                        color: Colors.transparent,
                        child: Text(
                          widget.user['username']?.toString() ?? '-',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: EllColors.textPrimary),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Hero(
                      tag: 'user_status_$uid',
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: statusColor.withValues(alpha: 0.55)),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(color: statusColor, fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _detailRow('Expires', widget.expiryInfo['date'].toString()),
                    _detailRow('Time Left', widget.expiryInfo['left'].toString(), highlight: !isBad),
                    _detailRow('IP Address', (widget.user['ip'] ?? 'N/A').toString()),
                    _detailRow('HWID', _hwid.isEmpty ? 'Belum terikat' : _hwid),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              EllGlassCard(
                borderColor: _lockHwid ? EllColors.gold.withValues(alpha: 0.5) : EllColors.border,
                child: Row(
                  children: [
                    Icon(
                      _lockHwid ? Icons.phonelink_lock_rounded : Icons.lock_open_rounded,
                      color: _lockHwid ? EllColors.gold : EllColors.textMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _lockHwid ? 'LOCK HWID: ON' : 'LOCK HWID: OFF',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          Text(
                            _lockHwid
                                ? 'Akun hanya bisa login dari 1 komputer'
                                : 'Akun bebas dipakai di semua komputer',
                            style: const TextStyle(color: EllColors.textMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _lockHwid,
                      activeThumbColor: Colors.black,
                      activeTrackColor: EllColors.gold,
                      onChanged: (_) async {
                        final res = await ellApi.callAdmin('toggle_hwid_lock', {'id': uid});
                        if (res['success'] == true) {
                          setState(() => _lockHwid = res['user']?['lockHwid'] != false);
                          widget.onUpdated();
                          if (context.mounted) {
                            showEllToast(context, 'LOCK HWID: ${_lockHwid ? "ON" : "OFF"}');
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              EllGoldButton(
                label: 'RESET HWID',
                icon: Icons.restart_alt_rounded,
                onPressed: () async {
                  await ellApi.callAdmin('reset_hwid', {'id': uid});
                  setState(() => _hwid = '');
                  widget.onUpdated();
                  if (context.mounted) showEllToast(context, 'HWID berhasil direset!');
                },
              ),
              const SizedBox(height: 10),
              EllGhostButton(
                label: 'SET EXPIRY (DAY / HOUR)',
                icon: Icons.schedule_rounded,
                onPressed: () {
                  Navigator.pop(context);
                  widget.onSetExpiry();
                },
              ),
              const SizedBox(height: 10),
              EllGhostButton(
                label: _banned ? 'UNBAN USER' : 'BAN USER',
                icon: Icons.block_rounded,
                onPressed: () async {
                  await ellApi.callAdmin('ban_user', {'id': uid});
                  setState(() => _banned = !_banned);
                  widget.onUpdated();
                  if (context.mounted) showEllToast(context, _banned ? 'User di-ban' : 'User di-unban');
                },
              ),
              const SizedBox(height: 10),
              EllGhostButton(
                label: 'DELETE USER',
                icon: Icons.delete_outline_rounded,
                onPressed: () async {
                  final res = await ellApi.callAdmin('delete_user', {'id': uid});
                  widget.onUpdated();
                  if (!context.mounted) return;
                  if (res['success'] == true) {
                    showEllToast(context, 'User dihapus permanen!');
                    Navigator.pop(context);
                  } else {
                    showEllToast(context, res['message']?.toString() ?? 'Gagal menghapus user', isError: true);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String k, String v, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(k, style: const TextStyle(color: EllColors.textMuted, fontSize: 13)),
          const Spacer(),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: highlight ? EllColors.goldBright : EllColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

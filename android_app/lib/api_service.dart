import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class EllApiService {
  static const defaultServerUrl = 'https://ell-auth.netlify.app';
  static const _prefUrl = 'ell_server_url';
  static const _prefToken = 'ell_admin_token';
  static const _prefAdmin = 'ell_admin_user';
  static const _prefDemoMode = 'ell_demo_mode';

  String serverUrl = defaultServerUrl;
  String? token;
  Map<String, dynamic>? admin;
  String storageMode = 'offline'; // blobs | tmp | offline
  String storageError = '';
  bool demoMode = false;

  Map<String, dynamic> state = {
    'apps': <dynamic>[],
    'licenses': <dynamic>[],
    'users': <dynamic>[],
    'sessions': <dynamic>[],
    'vars': <dynamic>[],
  };

  String? selectedAppId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefUrl);
    serverUrl = (saved == null || saved.trim().isEmpty) ? defaultServerUrl : saved.trim();
    token = prefs.getString(_prefToken);
    final admStr = prefs.getString(_prefAdmin);
    if (admStr != null && admStr.isNotEmpty) {
      try {
        admin = jsonDecode(admStr) as Map<String, dynamic>;
      } catch (_) {}
    }
    demoMode = prefs.getBool(_prefDemoMode) ?? false;
    if (serverUrl.isEmpty) {
      storageMode = 'offline';
    }
  }

  Future<void> setServerUrl(String url) async {
    final raw = url.trim().replaceAll(RegExp(r'/+$'), '');
    final clean = raw.isEmpty ? defaultServerUrl : raw;
    serverUrl = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUrl, clean);
    demoMode = false;
    await prefs.setBool(_prefDemoMode, false);
  }

  String get _endpoint => '$serverUrl/.netlify/functions/api';

  Future<void> _saveSession(String? tok, Map<String, dynamic>? adm, {bool isDemo = false}) async {
    final prefs = await SharedPreferences.getInstance();
    token = tok;
    admin = adm;
    demoMode = isDemo;
    await prefs.setBool(_prefDemoMode, isDemo);
    if (tok != null) {
      await prefs.setString(_prefToken, tok);
    } else {
      await prefs.remove(_prefToken);
    }
    if (adm != null) {
      await prefs.setString(_prefAdmin, jsonEncode(adm));
    } else {
      await prefs.remove(_prefAdmin);
    }
  }

  Map<String, dynamic>? get selectedApp {
    final apps = List<Map<String, dynamic>>.from(
      (state['apps'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
    );
    if (apps.isEmpty) return null;
    for (final a in apps) {
      if (a['id'] == selectedAppId) return a;
    }
    selectedAppId = apps.first['id']?.toString();
    return apps.first;
  }

  void selectApp(String id) {
    selectedAppId = id;
  }

  Map<String, dynamic> _demoState() {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return {
      'apps': [
        {
          'id': 'app_default_ell',
          'name': 'ELL',
          'ownerid': 'EL123',
          'secret': 'ell_default_secret',
          'version': '1.0',
          'description': 'Default ELL Auth application (Demo)',
          'status': 'ACTIVE',
          'standing': 'Good',
          'createdAt': now - 86400 * 30,
        }
      ],
      'licenses': [
        {
          'id': 'lic_demo1',
          'appId': 'app_default_ell',
          'key': 'ELL-A1B2-C3D4-E5F6',
          'days': 30,
          'level': 1,
          'used': false,
          'usedBy': '',
          'banned': false,
        }
      ],
      'users': [
        {
          'id': 'usr_demo1',
          'appId': 'app_default_ell',
          'username': 'demo_user',
          'ip': '127.0.0.1',
          'hwid': 'DEMO-HWID-01',
          'level': 1,
          'days': 30,
          'banned': false,
          'createdAt': now - 3600 * 4,
          'lastLogin': now - 600,
          'expiresAt': now + 86400 * 30,
        }
      ],
      'sessions': [],
      'vars': [
        {'id': 'var_demo1', 'appId': 'app_default_ell', 'name': 'announcement', 'value': 'Welcome to ELL AUTH!'}
      ],
    };
  }

  final Map<String, int> _recentlyDeletedUserIds = {};

  Future<Map<String, dynamic>> callAdmin(String action, [Map<String, dynamic> payload = const {}]) async {
    if (serverUrl.isEmpty) {
      return _localDemoAction(action, payload);
    }

    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final res = await http
          .post(
            Uri.parse('$_endpoint?t=$nowMs'),
            headers: {
              'Content-Type': 'application/json',
              'Cache-Control': 'no-cache, no-store',
              'Pragma': 'no-cache',
            },
            body: jsonEncode({
              'adminAction': action,
              if (token != null) 'token': token,
              ...payload,
            }),
          )
          .timeout(const Duration(seconds: 12));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['storage'] is String) {
        storageMode = body['storage'] as String;
      }
      storageError = (body['storageError'] ?? '').toString();

      if (action == 'delete_user' && body['success'] == true) {
        final delId = (body['deletedId'] ?? payload['id'] ?? '').toString();
        if (delId.isNotEmpty) {
          _recentlyDeletedUserIds[delId] = nowMs;
        }
      }

      if (body['state'] is Map) {
        final nextState = Map<String, dynamic>.from(body['state'] as Map);
        // Prune tombstones older than 60s
        _recentlyDeletedUserIds.removeWhere((_, ts) => nowMs - ts > 60000);
        if (_recentlyDeletedUserIds.isNotEmpty && nextState['users'] is List) {
          final filtered = (nextState['users'] as List)
              .where((u) => !_recentlyDeletedUserIds.containsKey((u is Map ? u['id'] : null)?.toString()))
              .toList();
          nextState['users'] = filtered;
        }
        state = nextState;
      }
      return body;
    } catch (e) {
      storageMode = 'offline';
      storageError = e.toString();
      return {
        'success': false,
        'message': 'Gagal terhubung ke server. Cek URL Netlify di Settings.',
      };
    }
  }

  Map<String, dynamic> _localDemoAction(String action, Map<String, dynamic> p) {
    storageMode = 'offline';
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if ((state['apps'] as List? ?? []).isEmpty) {
      state = _demoState();
    }
    if (action == 'admin_login' || action == 'admin_register') {
      final u = (p['username'] ?? '').toString().trim();
      final pw = (p['password'] ?? '').toString();
      if (u.length < 3 || pw.length < 4) {
        return {'success': false, 'message': 'Username min 3 & password min 4 karakter'};
      }
      final adm = {'id': 'adm_local', 'username': u, 'role': 'owner', 'createdAt': now};
      return {'success': true, 'token': 'demo_token', 'admin': adm, 'message': 'Masuk Mode Demo (atur URL Netlify di Settings)'};
    }
    if (action == 'admin_me') {
      return {'success': admin != null, 'admin': admin};
    }
    if (action == 'admin_logout') {
      return {'success': true};
    }
    if (action == 'get_state') {
      return {'success': true, 'state': state};
    }
    final apps = (state['apps'] as List);
    final users = (state['users'] as List);
    final lics = (state['licenses'] as List);
    final sess = (state['sessions'] as List);
    final vars = (state['vars'] as List);
    if (action == 'create_app') {
      final app = {
        'id': 'app_$now',
        'name': p['name'],
        'ownerid': 'ELL${now % 999999}',
        'version': p['version'] ?? '1.0',
        'description': p['description'] ?? 'ELL Auth App',
        'status': 'ACTIVE',
        'standing': 'Good',
        'createdAt': now,
      };
      apps.add(app);
      selectedAppId = app['id'].toString();
      return {'success': true, 'app': app, 'state': state};
    }
    if (action == 'toggle_pause') {
      for (final a in apps) {
        if (a['id'] == p['id']) a['status'] = a['status'] == 'ACTIVE' ? 'PAUSED' : 'ACTIVE';
      }
    } else if (action == 'delete_app') {
      apps.removeWhere((a) => a['id'] == p['id']);
      users.removeWhere((u) => u['appId'] == p['id']);
      lics.removeWhere((l) => l['appId'] == p['id']);
      vars.removeWhere((v) => v['appId'] == p['id']);
    } else if (action == 'rename_app') {
      for (final a in apps) {
        if (a['id'] == p['id']) a['name'] = p['name'];
      }
    } else if (action == 'create_user') {
      final unit = (p['durationUnit'] ?? 'day').toString() == 'hour' ? 'hour' : 'day';
      final raw = (p['durationValue'] ?? p['days'] ?? '').toString().trim();
      final val = num.tryParse(raw);
      if (val == null || val < 0) {
        return {'success': false, 'message': 'Isi jumlah ${unit == 'hour' ? 'jam' : 'hari'} terlebih dahulu'};
      }
      final lockHwid = p['lockHwid'] != false;
      final mult = unit == 'hour' ? 3600 : 86400;
      users.add({
        'id': 'usr_$now',
        'appId': p['appId'],
        'username': p['username'],
        'ip': 'N/A',
        'hwid': '',
        'lockHwid': lockHwid,
        'durationUnit': unit,
        'durationValue': val,
        'days': unit == 'day' ? val : (val / 24),
        'banned': false,
        'createdAt': now,
        'lastLogin': 0,
        'expiresAt': val == 0 ? 0 : (now + val * mult).toInt(),
      });
    } else if (action == 'reset_hwid') {
      for (final u in users) {
        if (u['id'] == p['id']) u['hwid'] = '';
      }
    } else if (action == 'toggle_hwid_lock') {
      for (final u in users) {
        if (u['id'] == p['id']) u['lockHwid'] = u['lockHwid'] == false ? true : false;
      }
    } else if (action == 'ban_user') {
      for (final u in users) {
        if (u['id'] == p['id']) u['banned'] = !(u['banned'] == true);
      }
    } else if (action == 'extend_user') {
      final days = num.tryParse((p['days'] ?? '30').toString()) ?? 30;
      for (final u in users) {
        if (u['id'] == p['id'] && u['expiresAt'] != 0) {
          final base = (u['expiresAt'] as int) > now ? (u['expiresAt'] as int) : now;
          u['expiresAt'] = (base + days * 86400).toInt();
        }
      }
    } else if (action == 'set_user_expiry') {
      final unit = (p['durationUnit'] ?? 'day').toString() == 'hour' ? 'hour' : 'day';
      final raw = (p['durationValue'] ?? p['days'] ?? '').toString().trim();
      final val = num.tryParse(raw);
      if (val == null || val < 0) {
        return {'success': false, 'message': 'Isi jumlah ${unit == 'hour' ? 'jam' : 'hari'} terlebih dahulu'};
      }
      final mult = unit == 'hour' ? 3600 : 86400;
      for (final u in users) {
        if (u['id'] == p['id']) {
          u['durationUnit'] = unit;
          u['durationValue'] = val;
          u['days'] = unit == 'day' ? val : (val / 24);
          u['expiresAt'] = val == 0 ? 0 : (now + val * mult).toInt();
        }
      }
    } else if (action == 'delete_user') {
      users.removeWhere((u) => u['id'] == p['id']);
    } else if (action == 'create_license') {
      final cnt = (int.tryParse((p['count'] ?? '1').toString()) ?? 1).clamp(1, 50);
      final days = num.tryParse((p['days'] ?? '30').toString()) ?? 30;
      final pfx = (p['prefix'] ?? 'ELL').toString().toUpperCase();
      for (int i = 0; i < cnt; i++) {
        lics.add({
          'id': 'lic_${now}_$i',
          'appId': p['appId'],
          'key': '$pfx-${(now + i * 17).toRadixString(16).toUpperCase().padLeft(4, '0').substring(0, 4)}-${((now + i * 31) % 65535).toRadixString(16).toUpperCase().padLeft(4, '0')}',
          'days': days,
          'level': int.tryParse((p['level'] ?? '1').toString()) ?? 1,
          'used': false,
          'usedBy': '',
          'banned': false,
        });
      }
    } else if (action == 'ban_license') {
      for (final l in lics) {
        if (l['id'] == p['id']) l['banned'] = !(l['banned'] == true);
      }
    } else if (action == 'delete_license') {
      lics.removeWhere((l) => l['id'] == p['id']);
    } else if (action == 'kill_session') {
      sess.removeWhere((s) => s['id'] == p['id']);
    } else if (action == 'set_var') {
      final existing = vars.where((v) => v['appId'] == p['appId'] && v['name'] == p['name']).toList();
      if (existing.isNotEmpty) {
        existing.first['value'] = p['value'];
      } else {
        vars.add({'id': 'var_$now', 'appId': p['appId'], 'name': p['name'], 'value': p['value']});
      }
    } else if (action == 'delete_var') {
      vars.removeWhere((v) => v['id'] == p['id']);
    }
    return {'success': true, 'state': state};
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    final res = await callAdmin('admin_login', {'username': username, 'password': password});
    if (res['success'] == true) {
      await _saveSession(
        res['token']?.toString(),
        res['admin'] != null ? Map<String, dynamic>.from(res['admin'] as Map) : {'username': username},
        isDemo: serverUrl.isEmpty,
      );
      await callAdmin('get_state');
    }
    return res;
  }

  Future<Map<String, dynamic>> register(String username, String password) async {
    final res = await callAdmin('admin_register', {'username': username, 'password': password});
    if (res['success'] == true) {
      await _saveSession(
        res['token']?.toString(),
        res['admin'] != null ? Map<String, dynamic>.from(res['admin'] as Map) : {'username': username},
        isDemo: serverUrl.isEmpty,
      );
      await callAdmin('get_state');
    }
    return res;
  }

  Future<void> logout() async {
    if (serverUrl.isNotEmpty && token != null) {
      await callAdmin('admin_logout');
    }
    await _saveSession(null, null, isDemo: false);
  }

  Future<bool> checkSession() async {
    if (token == null || token!.isEmpty) return false;
    if (serverUrl.isEmpty) {
      if (demoMode && admin != null) {
        state = _demoState();
        return true;
      }
      return false;
    }
    final res = await callAdmin('admin_me');
    if (res['success'] == true) {
      await callAdmin('get_state');
      return true;
    }
    await _saveSession(null, null, isDemo: false);
    return false;
  }
}

final ellApi = EllApiService();

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

const apiKey = String.fromEnvironment('API_KEY');
const project = String.fromEnvironment('PROJECT_ID');
const native = MethodChannel('guard');
late SharedPreferences p;

bool get isWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

String get role => p.getString('role') ?? '';
int get until => p.getInt('until') ?? 0;
int get now => DateTime.now().millisecondsSinceEpoch;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  p = await SharedPreferences.getInstance();
  if (isWindows) await windowManager.ensureInitialized();
  await p.setString('key', apiKey);
  await p.setString('project', project);
  if (kIsWeb) await p.setString('role', 'parent');
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF5B4BDB), scaffoldBackgroundColor: const Color(0xFFFFF8E7)),
    builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
    home: const Home(),
  ));
}

// ---------- Firebase (REST) ----------
Future<String?> token() async {
  final r = p.getString('refresh') ?? '';
  if (r.isEmpty) return null;
  final res = await http.post(Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
      body: {'grant_type': 'refresh_token', 'refresh_token': r});
  if (res.statusCode != 200) throw 'auth';
  return jsonDecode(res.body)['id_token'];
}

Uri docUri([Iterable<String> mask = const []]) => Uri.parse(
    'https://firestore.googleapis.com/v1/projects/$project/databases/(default)/documents/users/${p.getString('uid')}'
    '${mask.isEmpty ? '' : '?${mask.map((k) => 'updateMask.fieldPaths=$k').join('&')}'}');

Future<void> pull() async {
  final t = await token();
  if (t == null) return;
  final res = await http.get(docUri(), headers: {'Authorization': 'Bearer $t'});
  if (res.statusCode != 200) return;
  final Map f = jsonDecode(res.body)['fields'] ?? {};
  if (f['until'] != null) await p.setInt('until', int.parse(f['until']['integerValue']));
  for (final k in ['mode', 'apps', 'installed']) {
    if (f[k] != null) await p.setString(k, f[k]['stringValue']);
  }
}

Future<void> save(Map<String, Object> data) async {
  for (final e in data.entries) {
    e.value is int ? await p.setInt(e.key, e.value as int) : await p.setString(e.key, e.value as String);
  }
  final t = await token();
  if (t == null) return;
  final res = await http.patch(docUri(data.keys),
      headers: {'Authorization': 'Bearer $t'},
      body: jsonEncode({'fields': data.map((k, v) => MapEntry(k, v is int ? {'integerValue': '$v'} : {'stringValue': v}))}));
  if (res.statusCode != 200) throw 'save';
}

Future<String?> ask(BuildContext c, String title, {bool secret = true}) {
  final input = TextEditingController();
  return showDialog<String>(
      context: c,
      builder: (c) => AlertDialog(
            title: Text(title),
            content: TextField(controller: input, obscureText: secret, autofocus: true),
            actions: [FilledButton(onPressed: () => Navigator.pop(c, input.text), child: const Text('تمام'))],
          ));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Timer? timer;
  bool parentOpen = false;
  bool? wasLocked;
  int ticks = 0;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> tick() async {
    if (ticks++ % 10 == 0) {
      try {
        await pull();
      } catch (_) {}
    }
    if (isWindows && role == 'child') {
      final locked = now >= until && !parentOpen;
      if (locked != wasLocked) {
        wasLocked = locked;
        await windowManager.setPreventClose(locked);
        await windowManager.setFullScreen(locked);
        await windowManager.setAlwaysOnTop(locked);
        locked ? await windowManager.focus() : await windowManager.minimize();
      }
    }
    if (mounted) setState(() {});
  }

  void snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> run(Map<String, Object> d) async {
    try {
      await save(d);
    } catch (_) {
      snack('اتحفظ على الجهاز ده بس، راجع النت والحساب');
    }
    if (mounted) setState(() {});
  }

  Future<void> login() async {
    final mail = await ask(context, 'البريد الإلكتروني', secret: false);
    if (mail == null || !mounted) return;
    final pass = await ask(context, 'كلمة السر (6 حروف على الأقل)');
    if (pass == null) return;
    Future<http.Response> call(String a) => http.post(
        Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:$a?key=$apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': mail.trim(), 'password': pass, 'returnSecureToken': true}));
    var res = await call('signInWithPassword');
    if (res.statusCode != 200) res = await call('signUp');
    if (res.statusCode != 200) {
      final String code = jsonDecode(res.body)['error']?['message'] ?? '${res.statusCode}';
      final hint = code.contains('API key') || code.contains('API_KEY')
          ? 'مفتاح Firebase غلط أو ناقص في GitHub Variables'
          : code.contains('OPERATION_NOT_ALLOWED') || code.contains('CONFIGURATION_NOT_FOUND')
              ? 'فعّل Email/Password من Firebase Authentication'
              : code.contains('EMAIL_EXISTS')
                  ? 'الحساب موجود وكلمة السر غلط'
                  : code.contains('WEAK_PASSWORD')
                      ? 'كلمة السر لازم 6 حروف على الأقل'
                      : code.contains('INVALID_EMAIL')
                          ? 'الإيميل مكتوب غلط'
                          : 'فشل الدخول';
      return snack('$hint\n($code)');
    }
    final j = jsonDecode(res.body);
    await p.setString('uid', j['localId']);
    await p.setString('refresh', j['refreshToken']);
    await pull();
    if (role == 'child') await sendApps();
    snack('تم ربط الحساب ✅');
  }

  Future<void> sendApps() async {
    if (isAndroid) await run({'installed': (await native.invokeMethod<String>('apps'))!});
  }

  Future<void> choose(String r) async {
    final pin = await ask(context, 'اختار رقم سري لولي الأمر');
    if (pin == null || pin.length < 4) return snack('4 أرقام على الأقل');
    await p.setString('pin', pin);
    await p.setString('role', r);
    if (r == 'child') await sendApps();
    setState(() => parentOpen = true);
  }

  Widget big(String text, Color color, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size.fromHeight(58)),
          onPressed: onTap,
          child: Text(text, style: const TextStyle(fontSize: 19))));

  Widget page(List<Widget> children) => Scaffold(
      appBar: AppBar(title: const Text('🛡️ حارس الصغار')),
      body: ListView(padding: const EdgeInsets.all(20), children: children));

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      if (p.getString('refresh') == null) {
        return page([
          const Text('لوحة ولي الأمر', textAlign: TextAlign.center, style: TextStyle(fontSize: 26)),
          big('🔑 دخول بحساب العيلة', Colors.indigo, login),
        ]);
      }
      parentOpen = true;
    }
    if (role.isEmpty) {
      return page([
        const Text('الجهاز ده بتاع مين؟', textAlign: TextAlign.center, style: TextStyle(fontSize: 26)),
        big('🧒 جهاز طفلي', Colors.orange, () => choose('child')),
        big('👨 جهازي أنا (تحكم)', Colors.teal, () => choose('parent')),
      ]);
    }
    final left = Duration(milliseconds: until > now ? until - now : 0);
    final time = left == Duration.zero ? '🔒 مقفول' : '⏳ ${left.inHours}:${'${left.inMinutes % 60}'.padLeft(2, '0')}:${'${left.inSeconds % 60}'.padLeft(2, '0')}';
    final card = Card(
        color: left == Duration.zero ? const Color(0xFF5B4BDB) : const Color(0xFF1B998B),
        child: Padding(
            padding: const EdgeInsets.all(30),
            child: Text(time, textAlign: TextAlign.center, style: const TextStyle(fontSize: 44, color: Colors.white))));
    if (!parentOpen) {
      return page([
        card,
        big('🔑 دخول ولي الأمر', Colors.orange, () async {
          if (await ask(context, 'الرقم السري') == p.getString('pin')) setState(() => parentOpen = true);
        }),
      ]);
    }
    final selected = (p.getString('apps') ?? '').split(',').where((s) => s.isNotEmpty).toSet();
    final allow = p.getString('mode') == 'allow';
    final installed = (p.getString('installed') ?? '').split('\n').where((s) => s.contains('|'));
    return page([
      card,
      for (final m in [15, 30, 60])
        big('➕ $m دقيقة', Colors.teal, () => run({'until': (until > now ? until : now) + m * 60000})),
      big('🔒 اقفل دلوقتي', Colors.redAccent, () => run({'until': 0})),
      big(p.getString('refresh') == null ? '☁️ ربط الحساب للتحكم عن بعد' : '☁️ الحساب مربوط', Colors.indigo, login),
      if (kIsWeb)
        big('🚪 تسجيل الخروج', Colors.grey, () async {
          await p.clear();
          await p.setString('role', 'parent');
          setState(() {});
        }),
      if (role == 'child' && isAndroid) ...[
        big('⚙️ تفعيل الحماية', Colors.deepPurple, () async {
          await p.setInt('pause', now + 120000);
          await native.invokeMethod('access');
        }),
        big('⏸️ وقف الحماية 5 دقايق', Colors.grey, () => run({'pause': now + 300000})),
        big('🔄 تحديث قائمة التطبيقات', Colors.blueGrey, sendApps),
      ],
      if (role == 'child') big('✅ خروج من وضع ولي الأمر', Colors.orange, () => setState(() => parentOpen = false)),
      SwitchListTile(
          title: Text(allow ? 'المختار بس هو المسموح' : 'المختار هو الممنوع'),
          value: allow,
          onChanged: (v) => run({'mode': v ? 'allow' : 'block'})),
      for (final a in installed)
        CheckboxListTile(
            title: Text(a.split('|')[0]),
            value: selected.contains(a.split('|')[1]),
            onChanged: (v) {
              v! ? selected.add(a.split('|')[1]) : selected.remove(a.split('|')[1]);
              run({'apps': selected.join(',')});
            }),
    ]);
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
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

// ---------- themes ----------
class Th {
  final String name, emoji;
  final Color seed, a, b;
  final List<String> fx;
  const Th(this.name, this.emoji, this.seed, this.a, this.b, this.fx);
}

const themes = [
  Th('السماء', '🌙', Color(0xFF5B4BDB), Color(0xFFEDE9FF), Color(0xFFD5F3EE), ['⭐', '🌙', '✨']),
  Th('الغابة', '🌿', Color(0xFF2E9E5B), Color(0xFFE3F6DC), Color(0xFFFFF1CC), ['🍃', '🦋', '🌼']),
  Th('الحلوى', '🍭', Color(0xFFE0457B), Color(0xFFFFE0EE), Color(0xFFFFF0C2), ['🍭', '🎈', '🍬']),
];
final themeIdx = ValueNotifier<int>(3);
Th get th {
  var i = themeIdx.value;
  if (i >= 3) i = (DateTime.now().hour >= 19 || DateTime.now().hour < 6) ? 0 : 1;
  return themes[i];
}

// ---------- error log ----------
final errs = ValueNotifier<List<Map<String, dynamic>>>([]);

List<String> hintFor(String m) {
  final s = m.toUpperCase();
  bool has(String x) => s.contains(x);
  if (has('فاضي')) return ['المفتاح أو رقم المشروع ما دخلوش التطبيق وقت البناء', 'ضيف FIREBASE_API_KEY و FIREBASE_PROJECT_ID في GitHub ثم Variables، وابني من جديد'];
  if (has('OPERATION_NOT_ALLOWED') || has('CONFIGURATION_NOT_FOUND')) return ['تسجيل الدخول بالإيميل مش متفعل', 'Firebase ثم Authentication ثم Sign-in method وفعّل Email/Password'];
  if (has('API KEY') || has('API_KEY')) return ['مفتاح Firebase غلط أو ناقص', 'راجع FIREBASE_API_KEY (بيبدأ بـ AIza) وابني من جديد'];
  if (has('PERMISSION_DENIED') || has('PERMISSION DENIED') || has('403')) return ['Google منعت المفتاح أو قواعد Firestore رفضت الطلب', 'فعّل Identity Toolkit API، شيل القيود عن المفتاح، وراجع قواعد Firestore'];
  if (has('EMAIL_EXISTS') || has('INVALID_PASSWORD') || has('INVALID_LOGIN') || has('USER_NOT_FOUND')) return ['الإيميل أو كلمة السر مش مظبوطين', 'اكتبهم تاني، ولو الحساب جديد استخدم إيميل ما اتسجلش قبل كده'];
  if (has('WEAK_PASSWORD')) return ['كلمة السر ضعيفة', 'استخدم 6 حروف أو أرقام إنجليزي على الأقل'];
  if (has('INVALID_EMAIL')) return ['الإيميل مكتوب غلط', 'راجع الإيميل'];
  if (has('TOO_MANY')) return ['محاولات كتير', 'استنى كام دقيقة وجرب تاني'];
  if (has('SOCKET') || has('CLIENTEXCEPTION') || has('LOOKUP') || has('TIMEOUT')) return ['مفيش نت أو الشبكة بتحجب Google', 'تأكد من النت وجرب تاني'];
  if (has('404') || has('NOT_FOUND')) return ['قاعدة Firestore مش متعملة أو المستند لسه ما اتكتبش', 'Firebase ثم Firestore Database ثم Create database'];
  if (has('AUTH')) return ['الجلسة انتهت أو بيانات الدخول مش صالحة', 'اربط الحساب من جديد'];
  return ['خطأ غير معروف', 'انسخ التقرير وابعته للمطور'];
}

void logErr(String src, Object e, [StackTrace? st]) {
  var m = e.toString();
  if (m.length > 400) m = m.substring(0, 400);
  final l = [...errs.value];
  if (l.isNotEmpty && l[0]['src'] == src && l[0]['msg'] == m) {
    l[0] = {...l[0], 't': DateTime.now().toIso8601String(), 'n': (l[0]['n'] ?? 1) + 1};
  } else {
    final h = hintFor(m);
    l.insert(0, {'t': DateTime.now().toIso8601String(), 'src': src, 'msg': m, 'why': h[0], 'fix': h[1], 'n': 1,
      'st': st == null ? '' : st.toString().split('\n').take(5).join('\n')});
  }
  errs.value = l.take(60).toList();
  p.setString('errs', jsonEncode(errs.value));
}

String apiErr(http.Response r) {
  var m = r.body;
  try {
    m = jsonDecode(r.body)['error']['message'].toString();
  } catch (_) {}
  return 'HTTP ${r.statusCode}: ${m.length > 200 ? m.substring(0, 200) : m}';
}

Future<Map<String, bool>> status() async {
  await p.reload();
  final m = <String, bool>{};
  if (isAndroid) {
    try {
      final r = Map<String, dynamic>.from(await native.invokeMethod('status'));
      m['صلاحية الوصول'] = r['acc'] == true;
      m['استثناء البطارية'] = r['battery'] == true;
    } catch (e) {
      logErr('صلاحيات', e);
    }
    m['الخدمة شغالة فعليًا'] = now - (p.getInt('beat') ?? 0) < 6000;
  }
  m['الحساب مربوط'] = p.getString('refresh') != null;
  m['قائمة التطبيقات متزامنة'] = (p.getString('installed') ?? '').isNotEmpty;
  return m;
}

String entryText(Map e) =>
    '[${e['t']}] ${e['src']} ×${e['n']}\n${e['msg']}\nالسبب: ${e['why']}\nالحل: ${e['fix']}${(e['st'] ?? '').toString().isEmpty ? '' : '\n${e['st']}'}';

Future<String> report() async {
  final st = await status();
  final b = StringBuffer('تقرير حارس الصغار\nالوقت: ${DateTime.now()}\nالنظام: ${kIsWeb ? 'web' : defaultTargetPlatform.name}\nالدور: $role\n'
      'مفتاح Firebase: ${apiKey.isEmpty ? 'فاضي' : 'موجود (${apiKey.length} حرف)'}\nرقم المشروع: ${project.isEmpty ? 'فاضي' : 'موجود'}\n');
  st.forEach((k, v) => b.writeln('$k: ${v ? 'نعم' : 'لا'}'));
  b.writeln('\nالأخطاء (${errs.value.length}):');
  for (final e in errs.value) {
    b.writeln('\n${entryText(e)}');
  }
  return b.toString();
}

void toast(BuildContext c, String s, {bool err = false}) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(
      content: Text(s),
      action: err ? SnackBarAction(label: 'تفاصيل', onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const ErrorsPage()))) : null));
}

Future<void> copyText(BuildContext c, String t) async {
  await Clipboard.setData(ClipboardData(text: t));
  toast(c, 'اتنسخ ✅');
}

Future<void> shareText(String t) => Share.share(t, subject: 'تقرير أخطاء حارس الصغار');

// ---------- Firebase (REST) ----------
Future<String?> token() async {
  final r = p.getString('refresh') ?? '';
  if (r.isEmpty) return null;
  final res = await http.post(Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
      body: {'grant_type': 'refresh_token', 'refresh_token': r});
  if (res.statusCode != 200) throw 'AUTH ${apiErr(res)}';
  return jsonDecode(res.body)['id_token'];
}

Uri docUri([Iterable<String> mask = const []]) => Uri.parse(
    'https://firestore.googleapis.com/v1/projects/$project/databases/(default)/documents/users/${p.getString('uid')}'
    '${mask.isEmpty ? '' : '?${mask.map((k) => 'updateMask.fieldPaths=$k').join('&')}'}');

Future<void> pull() async {
  final t = await token();
  if (t == null) return;
  final res = await http.get(docUri(), headers: {'Authorization': 'Bearer $t'});
  if (res.statusCode == 404) return;
  if (res.statusCode != 200) throw 'Firestore GET ${apiErr(res)}';
  final Map f = jsonDecode(res.body)['fields'] ?? {};
  for (final k in ['until', 'ask']) {
    if (f[k] != null) await p.setInt(k, int.parse(f[k]['integerValue']));
  }
  for (final e in {'beat': 'rbeat', 'bat': 'rbat', 'pausedUntil': 'rpause'}.entries) {
    if (f[e.key] != null) await p.setInt(e.value, int.parse(f[e.key]['integerValue']));
  }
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
  if (res.statusCode != 200) throw 'Firestore SAVE ${apiErr(res)}';
}

Future<void> saveSafe(BuildContext c, Map<String, Object> d) async {
  try {
    await save(d);
  } catch (e, s) {
    logErr('حفظ', e, s);
    toast(c, 'اتحفظ على الجهاز ده بس', err: true);
  }
}

Future<void> sendApps(BuildContext c) async {
  if (!isAndroid) return;
  try {
    await saveSafe(c, {'installed': (await native.invokeMethod<String>('apps'))!});
  } catch (e, s) {
    logErr('التطبيقات', e, s);
  }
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

Future<void> doLogin(BuildContext c) async {
  final mail = await ask(c, 'البريد الإلكتروني', secret: false);
  if (mail == null || !c.mounted) return;
  final pass = await ask(c, 'كلمة السر (6 حروف على الأقل)');
  if (pass == null) return;
  try {
    if (apiKey.isEmpty) throw 'المفتاح فاضي';
    Future<http.Response> call(String a) => http.post(
        Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:$a?key=$apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': mail.trim(), 'password': pass, 'returnSecureToken': true}));
    var res = await call('signInWithPassword');
    if (res.statusCode != 200) res = await call('signUp');
    if (res.statusCode != 200) throw 'Login ${apiErr(res)}';
    final j = jsonDecode(res.body);
    await p.setString('uid', j['localId']);
    await p.setString('refresh', j['refreshToken']);
    await pull();
    if (role == 'child' && c.mounted) await sendApps(c);
    toast(c, 'تم ربط الحساب ✅');
  } catch (e, s) {
    logErr('الدخول', e, s);
    toast(c, hintFor(e.toString())[0], err: true);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  p = await SharedPreferences.getInstance();
  try {
    errs.value = (jsonDecode(p.getString('errs') ?? '[]') as List).map((e) => Map<String, dynamic>.from(e)).toList();
  } catch (_) {}
  FlutterError.onError = (d) => logErr('Flutter', d.exception, d.stack);
  PlatformDispatcher.instance.onError = (e, s) {
    logErr('Dart', e, s);
    return true;
  };
  themeIdx.value = p.getInt('theme') ?? 3;
  if (isWindows) await windowManager.ensureInitialized();
  await p.setString('key', apiKey);
  await p.setString('project', project);
  if (kIsWeb) await p.setString('role', 'parent');
  if (apiKey.isEmpty || project.isEmpty) logErr('إعداد', 'FIREBASE_API_KEY / PROJECT_ID فاضي');
  runApp(ValueListenableBuilder<int>(
      valueListenable: themeIdx,
      builder: (_, __, ___) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(colorSchemeSeed: th.seed, useMaterial3: true),
            builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
            home: const Home(),
          )));
}

// ---------- widgets ----------
class Shell extends StatefulWidget {
  final String? title;
  final Widget child;
  final List<Widget> actions;
  const Shell({super.key, this.title, required this.child, this.actions = const []});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = th;
    final cs = Theme.of(context).colorScheme;
    return Stack(children: [
      Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [t.a, t.b]))),
      Positioned.fill(
          child: IgnorePointer(
              child: AnimatedBuilder(
                  animation: c,
                  builder: (_, __) => LayoutBuilder(
                      builder: (_, box) => Stack(children: [
                            for (var i = 0; i < 14; i++)
                              Positioned(
                                  left: ((i * 0.173 + 0.05) % 1) * box.maxWidth + sin(c.value * 2 * pi + i) * 14,
                                  top: box.maxHeight * (1 - ((c.value * 2 + i / 14) % 1)),
                                  child: Opacity(opacity: .35, child: Text(t.fx[i % 3], style: TextStyle(fontSize: 16.0 + (i % 3) * 8))))
                          ]))))),
      Scaffold(
          backgroundColor: Colors.transparent,
          appBar: widget.title == null
              ? null
              : AppBar(title: Text(widget.title!, style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold)), backgroundColor: Colors.transparent, actions: widget.actions),
          body: SafeArea(child: widget.child)),
    ]);
  }
}

class Tile extends StatelessWidget {
  final String emoji, title;
  final String? sub;
  final int badge;
  final VoidCallback onTap;
  const Tile(this.emoji, this.title, this.onTap, {super.key, this.sub, this.badge = 0});
  @override
  Widget build(BuildContext context) => Material(
      color: Colors.white.withOpacity(.88),
      borderRadius: BorderRadius.circular(26),
      elevation: 2,
      child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: Stack(children: [
            Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(emoji, style: const TextStyle(fontSize: 38)),
              const SizedBox(height: 6),
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              if (sub != null) Text(sub!, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ])),
            if (badge > 0) Positioned(top: 10, left: 10, child: CircleAvatar(radius: 11, backgroundColor: Colors.redAccent, child: Text('$badge', style: const TextStyle(fontSize: 11, color: Colors.white)))),
          ])));
}

Widget pill(String text, Color c, VoidCallback f) => Material(
    color: c,
    borderRadius: BorderRadius.circular(30),
    child: InkWell(borderRadius: BorderRadius.circular(30), onTap: f, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12), child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)))));

Widget ring(double v, Widget center, Color c, double size) => SizedBox(
    width: size,
    height: size,
    child: Stack(alignment: Alignment.center, children: [SizedBox.expand(child: CircularProgressIndicator(value: v, strokeWidth: 14, color: c, backgroundColor: c.withOpacity(.15))), center]));

String fmt(int ms) {
  final d = Duration(milliseconds: ms);
  return '${d.inHours}:${'${d.inMinutes % 60}'.padLeft(2, '0')}:${'${d.inSeconds % 60}'.padLeft(2, '0')}';
}

class Bob extends StatefulWidget {
  final Widget child;
  const Bob(this.child, {super.key});
  @override
  State<Bob> createState() => _BobState();
}

class _BobState extends State<Bob> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: c, builder: (_, __) => Transform.translate(offset: Offset(0, -12 * c.value), child: widget.child));
}

// ---------- home ----------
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
      } catch (e, s) {
        logErr('مزامنة', e, s);
      }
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

  Future<void> run(Map<String, Object> d) async {
    await saveSafe(context, d);
    if (mounted) setState(() {});
  }

  void addTime(int m) {
    final nu = (until > now ? until : now) + m * 60000;
    p.setInt('total', nu - now);
    run({'until': nu});
  }

  Future<void> choose(String r) async {
    final pin = await ask(context, 'اختار رقم سري لولي الأمر');
    if (pin == null || pin.length < 4) return toast(context, '4 أرقام على الأقل');
    await p.setString('pin', pin);
    await p.setString('role', r);
    if (r == 'child' && mounted) await sendApps(context);
    setState(() => parentOpen = true);
  }

  Widget guardBanner() {
    final beat = p.getInt('rbeat') ?? 0, pausedUntil = p.getInt('rpause') ?? 0, bat = p.getInt('rbat') ?? 1;
    final mins = (now - beat) ~/ 60000;
    final ago = mins < 60 ? '$mins دقيقة' : '${mins ~/ 60} ساعة';
    String icon, text;
    Color c;
    if (beat == 0) {
      icon = '⚪'; c = Colors.grey; text = 'حماية الطفل لسه ما اتفعلتش، افتح التطبيق على موبايله';
    } else if (now - beat > 150000) {
      icon = '🔴'; c = Colors.red; text = 'مفيش إشارة من موبايل الطفل من $ago. ممكن النت قاطع أو الحماية اتقفلت';
    } else if (pausedUntil > now) {
      icon = '🟠'; c = Colors.orange; text = 'الحماية موقوفة مؤقتًا من موبايل الطفل';
    } else if (bat == 0) {
      icon = '🟡'; c = Colors.amber; text = 'الحماية شغالة، لكن البطارية ممكن توقفها. افتح "حماية الطفل" على موبايله';
    } else {
      icon = '🟢'; c = Colors.green; text = 'حماية الطفل شغالة';
    }
    return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.withOpacity(.16), borderRadius: BorderRadius.circular(20)),
        child: Row(children: [Text(icon, style: const TextStyle(fontSize: 26)), const SizedBox(width: 10), Expanded(child: Text(text))]));
  }

  void themeSheet() => showModalBottomSheet(
      context: context,
      builder: (c) => Directionality(
          textDirection: TextDirection.rtl,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 4; i++)
              ListTile(
                  leading: Text(i < 3 ? themes[i].emoji : '🕒', style: const TextStyle(fontSize: 26)),
                  title: Text(i < 3 ? themes[i].name : 'تلقائي (ليل ونهار)'),
                  trailing: themeIdx.value == i ? const Icon(Icons.check_circle) : null,
                  onTap: () {
                    themeIdx.value = i;
                    p.setInt('theme', i);
                    Navigator.pop(c);
                  })
          ])));

  @override
  Widget build(BuildContext context) {
    if (kIsWeb && p.getString('refresh') == null) {
      return Shell(
          title: '🛡️ لوحة ولي الأمر',
          child: Center(child: Padding(padding: const EdgeInsets.all(24), child: SizedBox(height: 170, child: Tile('🔑', 'دخول بحساب العيلة', () => doLogin(context))))));
    }
    if (role.isEmpty) {
      return Shell(
          title: '🛡️ حارس الصغار',
          child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('الجهاز ده بتاع مين؟', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                SizedBox(height: 160, child: Row(children: [
                  Expanded(child: Tile('🧒', 'جهاز طفلي', () => choose('child'))),
                  const SizedBox(width: 12),
                  Expanded(child: Tile('👨', 'جهازي أنا', () => choose('parent'))),
                ]))
              ])));
    }
    final left = until > now ? until - now : 0;
    if (!parentOpen) {
      return ChildView(
          left: left,
          onParent: () async {
            if (await ask(context, 'الرقم السري') == p.getString('pin')) setState(() => parentOpen = true);
          },
          onMore: () async {
            await run({'ask': now});
            if (mounted) toast(context, 'بعتّ لبابا 🙏');
          });
    }
    final total = max(p.getInt('total') ?? 3600000, 1);
    final locked = left == 0;
    final c = locked ? const Color(0xFF5B4BDB) : const Color(0xFF1B998B);
    final linked = p.getString('refresh') != null;
    final askAt = p.getInt('ask') ?? 0;
    final allow = p.getString('mode') == 'allow';
    final nApps = (p.getString('apps') ?? '').split(',').where((s) => s.isNotEmpty).length;
    return Shell(
        title: '🛡️ حارس الصغار',
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white.withOpacity(.88), borderRadius: BorderRadius.circular(32)),
              child: Column(children: [
                ring((left / total).clamp(0.0, 1.0), Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(locked ? '🔒' : '😊', style: const TextStyle(fontSize: 40)),
                  Text(locked ? 'مقفول' : fmt(left), style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: c)),
                ]), c, 190),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  pill('➕ 15 د', Colors.teal, () => addTime(15)),
                  pill('➕ 30 د', Colors.orange, () => addTime(30)),
                  pill('➕ ساعة', Colors.pinkAccent, () => addTime(60)),
                  pill('🔒 اقفل الآن', Colors.indigo, () => run({'until': 0})),
                ]),
              ])),
          if (role != 'child') guardBanner(),
          if (askAt > (p.getInt('askSeen') ?? 0))
            Card(
                color: Colors.amber.shade100,
                margin: const EdgeInsets.only(top: 12),
                child: ListTile(
                    leading: const Text('🙏', style: TextStyle(fontSize: 28)),
                    title: const Text('طفلك طلب وقت زيادة'),
                    trailing: Wrap(spacing: 6, children: [
                      TextButton(onPressed: () { addTime(15); p.setInt('askSeen', askAt); }, child: const Text('+15 د')),
                      TextButton(onPressed: () => setState(() => p.setInt('askSeen', askAt)), child: const Text('تجاهل')),
                    ]))),
          const SizedBox(height: 16),
          GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.1, children: [
            Tile('📱', 'التطبيقات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppsPage())).then((_) => setState(() {})), sub: allow ? 'مسموح $nApps' : 'ممنوع $nApps'),
            Tile('🛡️', 'حماية الطفل', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtectPage())), sub: role == 'child' ? 'خطوات وفحص' : 'من موبايل الطفل'),
            Tile('🎨', 'الثيم', themeSheet, sub: themeIdx.value >= 3 ? 'تلقائي' : themes[themeIdx.value].name),
            Tile('☁️', 'الحساب', () => doLogin(context), sub: linked ? 'مربوط ✅' : 'اربط الحساب'),
            Tile('🐞', 'الأخطاء', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ErrorsPage())), badge: errs.value.length, sub: 'نسخ ومشاركة'),
            if (role == 'child' && isAndroid) Tile('⏸️', 'وقف الحماية', () => run({'pause': now + 300000}), sub: '5 دقايق'),
            if (role == 'child') Tile('🚪', 'وضع الطفل', () => setState(() => parentOpen = false), sub: 'خروج'),
            if (kIsWeb)
              Tile('🚪', 'تسجيل الخروج', () async {
                await p.clear();
                await p.setString('role', 'parent');
                setState(() {});
              }),
          ]),
        ]));
  }
}

class ChildView extends StatelessWidget {
  final int left;
  final VoidCallback onParent, onMore;
  const ChildView({super.key, required this.left, required this.onParent, required this.onMore});
  @override
  Widget build(BuildContext context) {
    final total = max(p.getInt('total') ?? 3600000, 1);
    final locked = left == 0;
    final c = locked ? const Color(0xFF5B4BDB) : (left < 600000 ? Colors.orange : const Color(0xFF1B998B));
    final msg = locked ? 'وقت الراحة يا بطل 🌙\nروح العب أو احضن بابا' : left < 600000 ? 'فاضل شوية، خلّص اللي في إيدك ⏰' : 'استمتع بوقتك يا بطل 🎉';
    return Shell(
        child: Center(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  ring((left / total).clamp(0.0, 1.0), Bob(Text(locked ? '🌙' : '🚀', style: const TextStyle(fontSize: 80))), c, 240),
                  const SizedBox(height: 18),
                  Text(locked ? 'مقفول' : fmt(left), style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: c)),
                  const SizedBox(height: 8),
                  Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22)),
                  const SizedBox(height: 26),
                  Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                    pill('🙏 عايز وقت زيادة', Colors.orange, onMore),
                    pill('👨 بابا', Colors.indigo, onParent),
                  ]),
                ]))));
  }
}

// ---------- apps ----------
class AppsPage extends StatefulWidget {
  const AppsPage({super.key});
  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final selected = (p.getString('apps') ?? '').split(',').where((s) => s.isNotEmpty).toSet();
    final allow = p.getString('mode') == 'allow';
    final list = (p.getString('installed') ?? '').split('\n').where((s) => s.contains('|') && s.split('|')[0].toLowerCase().contains(q.toLowerCase()));
    return Shell(
        title: '📱 التطبيقات',
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(child: SwitchListTile(title: Text(allow ? 'المختار بس هو المسموح' : 'المختار هو الممنوع'), value: allow, onChanged: (v) async { await saveSafe(context, {'mode': v ? 'allow' : 'block'}); setState(() {}); })),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'دوّر على تطبيق', filled: true, fillColor: Colors.white70), onChanged: (v) => setState(() => q = v))),
          if (list.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('مفيش تطبيقات ظاهرة. افتح التطبيق على موبايل الطفل واربط الحساب أولًا.', textAlign: TextAlign.center)),
          for (final a in list)
            Card(
                child: CheckboxListTile(
                    title: Text(a.split('|')[0]),
                    value: selected.contains(a.split('|')[1]),
                    onChanged: (v) async {
                      v! ? selected.add(a.split('|')[1]) : selected.remove(a.split('|')[1]);
                      await saveSafe(context, {'apps': selected.join(',')});
                      setState(() {});
                    })),
        ]));
  }
}

// ---------- protection wizard ----------
class ProtectPage extends StatefulWidget {
  const ProtectPage({super.key});
  @override
  State<ProtectPage> createState() => _ProtectPageState();
}

class _ProtectPageState extends State<ProtectPage> with WidgetsBindingObserver {
  Map<String, bool> st = {};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final r = await status();
    if (mounted) setState(() => st = r);
  }

  Future<void> call(String m) async {
    try {
      await native.invokeMethod(m);
    } catch (e, s) {
      logErr('صلاحيات', e, s);
      if (mounted) toast(context, 'مقدرتش أفتح الإعدادات، جرب البدائل تحت', err: true);
    }
  }

  Future<void> testNet() async {
    try {
      if (apiKey.isEmpty) throw 'المفتاح فاضي';
      if (p.getString('refresh') == null) throw 'AUTH مفيش حساب مربوط';
      await token();
      await pull();
      if (mounted) toast(context, 'الاتصال بـ Firebase شغال ✅');
    } catch (e, s) {
      logErr('اختبار الاتصال', e, s);
      if (mounted) toast(context, hintFor(e.toString())[0], err: true);
    }
  }

  Widget alt(String title, String body, {String? copy}) => Card(
      child: ExpansionTile(title: Text(title), childrenPadding: const EdgeInsets.all(14), expandedCrossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(body),
        if (copy != null) TextButton.icon(onPressed: () => copyText(context, copy), icon: const Icon(Icons.copy), label: const Text('انسخ الأمر')),
      ]));

  @override
  Widget build(BuildContext context) {
    final actions = <String, List<(String, VoidCallback)>>{
      'الحساب مربوط': [('اربط', () => doLogin(context).then((_) => load()))],
      'صلاحية الوصول': [('افتح الإعدادات', () => call('access')), ('إعدادات مقيّدة', () => call('appinfo'))],
      'الخدمة شغالة فعليًا': [],
      'استثناء البطارية': [('اسمح', () => call('battery'))],
      'قائمة التطبيقات متزامنة': [('حدّث', () => sendApps(context).then((_) => load()))],
    };
    final ok = st.values.where((v) => v).length;
    const adb = 'adb shell settings put secure enabled_accessibility_services com.ahmed.kids_guard/com.ahmed.kids_guard.GuardService\nadb shell settings put secure accessibility_enabled 1';
    return Shell(
        title: '🛡️ حماية الطفل',
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
              color: Colors.white.withOpacity(.9),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(role != 'child' ? 'الشاشة دي لفحص جهاز الطفل. افتحها من موبايله.' : 'جاهز $ok من ${st.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: st.isEmpty ? 0 : ok / st.length, minHeight: 10, borderRadius: BorderRadius.circular(10)),
                    const SizedBox(height: 8),
                    const Text('الخطوات: 1) اربط الحساب  2) فعّل صلاحية الوصول  3) اسمح باستثناء البطارية  4) اضغط اختبار.'),
                  ]))),
          for (final e in st.entries)
            Card(
                child: ListTile(
                    leading: Text(e.value ? '✅' : '❌', style: const TextStyle(fontSize: 24)),
                    title: Text(e.key),
                    subtitle: e.key == 'الخدمة شغالة فعليًا' && !e.value ? const Text('لو الصلاحية مفعّلة: اقفلها وافتحها تاني') : null,
                    trailing: e.value ? null : Wrap(spacing: 4, children: [for (final a in actions[e.key] ?? <(String, VoidCallback)>[]) TextButton(onPressed: a.$2, child: Text(a.$1))]))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            pill('🔄 افحص تاني', Colors.teal, load),
            pill('🔌 اختبر الاتصال', Colors.indigo, testNet),
            pill('🧪 جرّب القفل (20 ثانية)', Colors.orange, () async { await saveSafe(context, {'until': now + 20000}); }),
          ]),
          const Padding(padding: EdgeInsets.only(top: 18, bottom: 6), child: Text('بدائل لو في مشكلة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          alt('الخيار رمادي ولا بيرجع يتقفل', 'أندرويد 13 فأعلى بيمنع الصلاحية للتطبيقات المثبتة من برا المتجر:\n1) دوس "إعدادات مقيّدة" فوق\n2) النقط التلاتة أعلى الشاشة\n3) "السماح بالإعدادات المقيّدة"\n4) ارجع لصلاحية الوصول وفعّلها'),
          alt('تفعيل من الكمبيوتر (ADB)', 'فعّل خيارات المطور وتصحيح USB، وصّل الموبايل بالكمبيوتر، ثم شغّل الأمرين:\n\n$adb', copy: adb),
          alt('الحماية بتقف بعد شوية', 'شاومي وأوبو وفيفو: فعّل "التشغيل التلقائي" وثبّت التطبيق في قائمة التطبيقات الأخيرة وخلي البطارية "بدون قيود".\nسامسونج: الإعدادات ثم البطارية ثم حدود الاستخدام في الخلفية ثم "تطبيقات لا تنام أبدًا" وضيف التطبيق.'),
          alt('بدائل رسمية', 'Google Family Link: وقت وحجب وتحكم عن بعد من غير صلاحيات خاصة.\nDigital Wellbeing: حدود لكل تطبيق على الجهاز.\nتثبيت الشاشة (Screen pinning): يقفل الموبايل على تطبيق واحد.\nويندوز: Microsoft Family Safety.'),
        ]));
  }
}

// ---------- errors ----------
class ErrorsPage extends StatelessWidget {
  const ErrorsPage({super.key});
  @override
  Widget build(BuildContext context) => Shell(
      title: '🐞 سجل الأخطاء',
      actions: [
        IconButton(tooltip: 'نسخ الكل', icon: const Icon(Icons.copy), onPressed: () async => copyText(context, await report())),
        IconButton(tooltip: 'مشاركة', icon: const Icon(Icons.share), onPressed: () async => shareText(await report())),
        IconButton(tooltip: 'مسح', icon: const Icon(Icons.delete_outline), onPressed: () { errs.value = []; p.setString('errs', '[]'); }),
      ],
      child: ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: errs,
          builder: (c, l, _) => ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                    color: Colors.white.withOpacity(.9),
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(children: [
                          Text(l.isEmpty ? '✨ مفيش أخطاء' : '${l.length} خطأ مسجّل', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          const Text('التقرير فيه حالة الصلاحيات والأخطاء، من غير المفتاح أو كلمة السر.', textAlign: TextAlign.center),
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            pill('📋 انسخ التقرير', Colors.teal, () async => copyText(c, await report())),
                            pill('📤 شارك', Colors.indigo, () async => shareText(await report())),
                          ]),
                        ]))),
                for (final e in l)
                  Card(
                      child: ExpansionTile(
                          leading: Text(e['n'] > 1 ? '×${e['n']}' : '⚠️'),
                          title: Text('${e['src']}: ${e['why']}'),
                          subtitle: Text(e['t'].toString().substring(11, 19)),
                          childrenPadding: const EdgeInsets.all(14),
                          expandedCrossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('إيه اللي حصل: ${e['why']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            Text('الحل: ${e['fix']}'),
                            const SizedBox(height: 6),
                            SelectableText('${e['msg']}${(e['st'] ?? '').toString().isEmpty ? '' : '\n${e['st']}'}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                            Row(children: [
                              TextButton.icon(onPressed: () => copyText(c, entryText(e)), icon: const Icon(Icons.copy), label: const Text('نسخ')),
                              TextButton.icon(onPressed: () => shareText(entryText(e)), icon: const Icon(Icons.share), label: const Text('مشاركة')),
                            ]),
                          ])),
              ])));
}

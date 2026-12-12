import 'dart:convert';
import 'dart:io' show NetworkInterface, InternetAddressType;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'services/huawei_api.dart';

const kBg = Color(0xFF0F172A);
const kCard = Color(0xFF1E293B);
const kAccent = Color(0xFF38BDF8);
const kAccentSoft = Color(0x2638BDF8);
const kGreen = Color(0xFF22C55E);
const kRed = Color(0xFFEF4444);
const kDefaultIp = '192.168.100.1';
const storage = FlutterSecureStorage();

void main() => runApp(const RouterApp());

class RouterApp extends StatelessWidget {
  const RouterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'راوتر هواوي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(
            primary: kAccent, secondary: Color(0xFF818CF8), surface: kCard),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kCard,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const LoginScreen(),
    );
  }
}

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? Colors.redAccent : null));
}

Future<bool> confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأكيد')),
      ],
    ),
  );
  return r ?? false;
}

void showDebugDialog(BuildContext context, String debug) {
  final text = debug.isEmpty ? 'لا يوجد سجل بعد.' : debug;
  showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('تشخيص الاتصال'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: SelectableText(text,
              textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            Navigator.pop(c);
            toast(context, 'تم النسخ');
          },
          child: const Text('نسخ'),
        ),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
      ],
    ),
  );
}

// ==================== تسجيل الدخول ====================
class LoginScreen extends StatefulWidget {
  final bool autoBio;
  const LoginScreen({super.key, this.autoBio = true});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _ip = TextEditingController(text: kDefaultIp);
  final _user = TextEditingController(text: 'admin');
  final _pass = TextEditingController();
  final _api = HuaweiRouterService();
  bool _loading = false, _hide = true, _remember = true, _hasSaved = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final ip = await storage.read(key: 'ip');
      final user = await storage.read(key: 'user');
      final pass = await storage.read(key: 'pass');
      if (!mounted) return;
      setState(() {
        if (ip != null && ip.isNotEmpty) _ip.text = ip;
        if (user != null && user.isNotEmpty) _user.text = user;
        _hasSaved = pass != null && pass.isNotEmpty;
      });
      if (_hasSaved && widget.autoBio) _bioLogin();
    } catch (_) {}
  }

  Future<void> _bioLogin() async {
    final auth = LocalAuthentication();
    try {
      if (await auth.isDeviceSupported()) {
        final ok = await auth.authenticate(
          localizedReason: 'أكد بصمتك للدخول للراوتر',
          options: const AuthenticationOptions(stickyAuth: true),
        );
        if (!ok) return;
      }
      _pass.text = await storage.read(key: 'pass') ?? '';
      await _login();
    } on PlatformException catch (e) {
      if (mounted) toast(context, 'البصمة مش متاحة: ${e.message ?? e.code}', error: true);
    }
  }

  Future<void> _login() async {
    if (_loading) return;
    setState(() => _loading = true);
    _api.setRouterIp(_ip.text);
    final err = await _api.login(_user.text.trim(), _pass.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (err != null) {
      toast(context, err, error: true);
      return;
    }
    try {
      await storage.write(key: 'ip', value: _ip.text.trim());
      await storage.write(key: 'user', value: _user.text.trim());
      if (_remember) {
        await storage.write(key: 'pass', value: _pass.text);
      } else {
        await storage.delete(key: 'pass');
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => Dashboard(api: _api)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(color: kAccentSoft, shape: BoxShape.circle),
                child: const Icon(Icons.router_rounded, size: 64, color: kAccent),
              ),
              const SizedBox(height: 16),
              const Text('Huawei HG8145V5',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const Text('لوحة التحكم في الراوتر', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 32),
              TextField(
                controller: _ip,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                    labelText: 'عنوان الراوتر (IP)', prefixIcon: Icon(Icons.lan)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _user,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                    labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _pass,
                obscureText: _hide,
                textDirection: TextDirection.ltr,
                onSubmitted: (_) => _login(),
                decoration: InputDecoration(
                  labelText: 'كلمة المرور',
                  prefixIcon: const Icon(Icons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
              ),
              CheckboxListTile(
                value: _remember,
                onChanged: (v) => setState(() => _remember = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('احفظ كلمة المرور وافتح بالبصمة'),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _loading ? null : _login,
                  child: _loading
                      ? const SizedBox(
                          width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('دخول',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              if (_hasSaved) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.fingerprint, size: 28),
                    label: const Text('دخول بالبصمة', style: TextStyle(fontSize: 16)),
                    onPressed: _loading ? null : _bioLogin,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.bug_report_outlined, size: 18),
                label: const Text('تشخيص الاتصال'),
                onPressed: () => showDebugDialog(context, _api.lastDebug),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ==================== الشاشة الرئيسية ====================
class Dashboard extends StatefulWidget {
  final HuaweiRouterService api;
  const Dashboard({super.key, required this.api});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int _tab = 0;
  bool _wifiOn = true, _busy = false, _loading = true, _is5g = false, _limit5g = false;
  double _maxDevices = 10;
  List<RouterDevice> _devices = [];
  Map<String, String> _blocked = {};
  Map<String, String> _names = {};
  Set<String> _myIps = {};
  final Set<String> _pending = {};
  final _ssid = TextEditingController();
  final _wifiPass = TextEditingController();

  HuaweiRouterService get api => widget.api;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<Set<String>> _localIps() async {
    final s = <String>{};
    try {
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in i.addresses) {
          s.add(a.address);
        }
      }
    } catch (_) {}
    return s;
  }

  Future<Map<String, String>> _loadNames() async {
    try {
      final raw = await storage.read(key: 'names');
      if (raw == null) return {};
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final devices = await api.getConnectedDevices();
    final blocked = await api.getBlockedDevices();
    final ips = await _localIps();
    final names = await _loadNames();
    // نحفظ أسماء الأجهزة عشان تفضل ظاهرة بعد الحظر
    for (final d in devices) {
      if (d.name != 'جهاز غير معروف') names[d.mac] = d.name;
    }
    try {
      await storage.write(key: 'names', value: jsonEncode(names));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _devices = devices;
      _blocked = blocked;
      _myIps = ips;
      _names = names;
      _loading = false;
    });
  }

  String _nameOf(String mac) {
    for (final d in _devices) {
      if (d.mac == mac) return d.name;
    }
    return _names[mac] ?? 'جهاز غير معروف';
  }

  void _fail() => toast(context, 'الراوتر رفض الأمر. اضغط 🐞 فوق وابعت السجل', error: true);

  Future<bool> _run(Future<bool> Function() action, String okMsg) async {
    setState(() => _busy = true);
    final ok = await action();
    if (!mounted) return ok;
    setState(() => _busy = false);
    ok ? toast(context, okMsg) : _fail();
    return ok;
  }

  Future<void> _block(String mac, String ip) async {
    if (_myIps.contains(ip) &&
        !await confirm(context, 'ده موبايلك!',
            'لو حظرته هتفصل عن الراوتر ومش هتقدر تلغي الحظر من التطبيق. متأكد؟')) return;
    setState(() => _pending.add(mac));
    final ok = await api.blockDevice(mac);
    final blocked = await api.getBlockedDevices();
    if (!mounted) return;
    setState(() {
      _pending.remove(mac);
      _blocked = blocked;
      if (ok) _blocked.putIfAbsent(mac, () => '');
    });
    ok ? toast(context, 'تم حظر ${_nameOf(mac)}') : _fail();
  }

  Future<void> _unblock(String mac) async {
    setState(() => _pending.add(mac));
    final ok = await api.unblockDevice(mac);
    final blocked = await api.getBlockedDevices();
    if (!mounted) return;
    setState(() {
      _pending.remove(mac);
      _blocked = blocked;
      if (ok) _blocked.remove(mac);
    });
    ok ? toast(context, 'تم السماح لـ ${_nameOf(mac)}') : _fail();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_homeTab(), _devicesTab(), _controlTab(), _wifiTab()];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('HG8145V5', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.bug_report_outlined),
            tooltip: 'سجل آخر أمر',
            onPressed: () => showDebugDialog(context, api.lastDebug),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'خروج',
            onPressed: () => Navigator.pushReplacement(context,
                MaterialPageRoute(builder: (_) => const LoginScreen(autoBio: false))),
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3), child: LinearProgressIndicator())
            : null,
      ),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: kCard,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_rounded), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.devices_rounded), label: 'المتصلون'),
          NavigationDestination(icon: Icon(Icons.admin_panel_settings_rounded), label: 'التحكم'),
          NavigationDestination(icon: Icon(Icons.wifi_rounded), label: 'الواي فاي'),
        ],
      ),
    );
  }

  // ---------- الرئيسية ----------
  Widget _homeTab() {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF0284C7), kCard]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('متصل بالراوتر', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                  _loading
                      ? 'جاري التحميل…'
                      : 'متصل: ${_devices.length}   •   محظور: ${_blocked.length}',
                  style: const TextStyle(color: Colors.white70)),
              Text(api.baseUrl, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ]),
          ),
          const Icon(Icons.check_circle_rounded, size: 48, color: Colors.greenAccent),
        ]),
      ),
      const SizedBox(height: 20),
      const Text('إجراءات سريعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.3,
        children: [
          _actionCard(
            title: _wifiOn ? 'إيقاف الواي فاي' : 'تشغيل الواي فاي',
            icon: _wifiOn ? Icons.wifi_off : Icons.wifi,
            color: _wifiOn ? Colors.orangeAccent : Colors.greenAccent,
            onTap: () async {
              if (_wifiOn &&
                  !await confirm(context, 'إيقاف الواي فاي؟',
                      'لو موبايلك متصل بالواي فاي هيفصل، ومش هتقدر ترجّعه من التطبيق إلا عن طريق كابل.')) return;
              final next = !_wifiOn;
              if (await _run(() => api.toggleWifi(next), next ? 'تم تشغيل الواي فاي' : 'تم إيقاف الواي فاي')) {
                setState(() => _wifiOn = next);
              }
            },
          ),
          _actionCard(
            title: 'إعادة تشغيل الراوتر',
            icon: Icons.restart_alt_rounded,
            color: Colors.redAccent,
            onTap: () async {
              if (!await confirm(context, 'إعادة تشغيل الراوتر؟', 'النت هيقطع حوالي دقيقتين.')) return;
              await _run(api.rebootRouter, 'جاري إعادة التشغيل…');
            },
          ),
        ],
      ),
    ]);
  }

  Widget _actionCard(
      {required String title, required IconData icon, required Color color, required VoidCallback onTap}) {
    return Material(
      color: kCard,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 36, color: color),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  // ---------- الأجهزة ----------
  Widget _devicesTab() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _devices.isEmpty
          ? ListView(children: [
              const SizedBox(height: 200),
              const Center(child: Text('لا توجد أجهزة ظاهرة. اسحب لأسفل للتحديث')),
              const SizedBox(height: 16),
              Center(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.bug_report_outlined),
                  label: const Text('عرض رد الراوتر'),
                  onPressed: () => showDebugDialog(context, api.lastDebug),
                ),
              ),
            ])
          : ListView(
              padding: const EdgeInsets.all(16),
              children: _devices.map(_deviceCard).toList(),
            ),
    );
  }

  Widget _deviceCard(RouterDevice d) {
    final blocked = _blocked.containsKey(d.mac);
    final mine = _myIps.contains(d.ip);
    final pending = _pending.contains(d.mac);
    return Card(
      color: kCard,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: blocked ? kRed : Colors.transparent, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          Row(children: [
            CircleAvatar(
              backgroundColor: kAccentSoft,
              child: Icon(d.isWifi ? Icons.smartphone : Icons.computer, color: kAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(d.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  if (mine) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: kAccentSoft, borderRadius: BorderRadius.circular(8)),
                      child: const Text('موبايلك', style: TextStyle(color: kAccent, fontSize: 12)),
                    ),
                  ],
                ]),
                const SizedBox(height: 4),
                Text('${d.ip}  •  ${d.mac}',
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          if (pending)
            const LinearProgressIndicator()
          else
            Row(children: [
              Expanded(
                child: _stateButton('سماح', Icons.check_circle_rounded, kGreen,
                    active: !blocked, onTap: () => _unblock(d.mac)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _stateButton('حظر', Icons.block_rounded, kRed,
                    active: blocked, onTap: () => _block(d.mac, d.ip)),
              ),
            ]),
        ]),
      ),
    );
  }

  // الزرار المليان = الحالة الحالية، والمفرغ = اضغطه عشان تغيّر
  Widget _stateButton(String label, IconData icon, Color color,
      {required bool active, required VoidCallback onTap}) {
    return SizedBox(
      height: 44,
      child: active
          ? FilledButton.icon(
              onPressed: null,
              icon: Icon(icon),
              label: Text(label),
              style: FilledButton.styleFrom(
                  disabledBackgroundColor: color, disabledForegroundColor: Colors.white),
            )
          : OutlinedButton.icon(
              onPressed: _busy ? null : onTap,
              icon: Icon(icon),
              label: Text(label),
              style: OutlinedButton.styleFrom(
                  foregroundColor: color, side: BorderSide(color: color)),
            ),
    );
  }

  // ---------- التحكم ----------
  Widget _statCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: const TextStyle(color: Colors.grey)),
      ]),
    );
  }

  Widget _controlTab() {
    final blockedMacs = _blocked.keys.toList();
    final allowed = _devices.where((d) => !_blocked.containsKey(d.mac)).length;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: _statCard('متصل ومسموح', '$allowed', kGreen)),
          const SizedBox(width: 12),
          Expanded(child: _statCard('محظور', '${blockedMacs.length}', kRed)),
        ]),
        const SizedBox(height: 24),
        const Text('أقصى عدد أجهزة على الواي فاي',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('2.4 جيجا')),
            ButtonSegment(value: true, label: Text('5 جيجا')),
          ],
          selected: {_limit5g},
          onSelectionChanged: (s) => setState(() => _limit5g = s.first),
        ),
        Row(children: [
          Expanded(
            child: Slider(
              value: _maxDevices,
              min: 1,
              max: 32,
              divisions: 31,
              label: '${_maxDevices.round()}',
              onChanged: (v) => setState(() => _maxDevices = v),
            ),
          ),
          Text('${_maxDevices.round()}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ]),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('حفظ الحد (تجريبي)'),
          onPressed: _busy
              ? null
              : () => _run(() => api.setMaxDevices(_maxDevices.round(), is5G: _limit5g),
                  'تم حفظ الحد: ${_maxDevices.round()} أجهزة'),
        ),
        const SizedBox(height: 28),
        const Text('الأجهزة المحظورة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (blockedMacs.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: Text('مفيش أجهزة محظورة', style: TextStyle(color: Colors.grey))),
          )
        else
          ...blockedMacs.map((mac) => Card(
                color: kCard,
                child: ListTile(
                  leading: const Icon(Icons.block_rounded, color: kRed),
                  title: Text(_nameOf(mac)),
                  subtitle: Text(mac, textDirection: TextDirection.ltr, textAlign: TextAlign.right),
                  trailing: _pending.contains(mac)
                      ? const SizedBox(
                          width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                      : FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: kGreen, foregroundColor: Colors.white),
                          onPressed: _busy ? null : () => _unblock(mac),
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('سماح'),
                        ),
                ),
              )),
      ]),
    );
  }

  // ---------- الواي فاي ----------
  Widget _wifiTab() {
    final ssid = _ssid.text.trim();
    final pass = _wifiPass.text;
    final valid = ssid.isNotEmpty && pass.length >= 8;
    String esc(String s) => s.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');

    return ListView(padding: const EdgeInsets.all(16), children: [
      SwitchListTile(
        value: _is5g,
        onChanged: (v) => setState(() => _is5g = v),
        title: Text(_is5g ? 'شبكة 5 جيجا' : 'شبكة 2.4 جيجا'),
        subtitle: const Text('اختار الشبكة اللي عايز تعدّلها'),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _ssid,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'اسم الشبكة الجديد', prefixIcon: Icon(Icons.wifi)),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _wifiPass,
        onChanged: (_) => setState(() {}),
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(
            labelText: 'كلمة المرور الجديدة (8 حروف على الأقل)', prefixIcon: Icon(Icons.key)),
      ),
      const SizedBox(height: 20),
      SizedBox(
        height: 50,
        child: FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('حفظ إعدادات الواي فاي'),
          onPressed: !valid || _busy
              ? null
              : () async {
                  if (!await confirm(context, 'حفظ الإعدادات؟',
                      'كل الأجهزة هتفصل ولازم توصلها تاني بالاسم والباسورد الجديد.')) return;
                  _run(() => api.updateWifiSettings(ssid, pass, is5G: _is5g), 'تم حفظ الإعدادات');
                },
        ),
      ),
      if (valid) ...[
        const SizedBox(height: 28),
        const Center(child: Text('امسح الكود للاتصال بالشبكة', style: TextStyle(color: Colors.grey))),
        const SizedBox(height: 12),
        Center(
          child: QrImageView(
            data: 'WIFI:T:WPA;S:${esc(ssid)};P:${esc(pass)};;',
            size: 220,
            backgroundColor: Colors.white,
          ),
        ),
      ],
    ]);
  }
}

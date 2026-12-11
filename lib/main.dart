import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'services/huawei_api.dart';

const kBg = Color(0xFF0F172A);
const kCard = Color(0xFF1E293B);
const kAccent = Color(0xFF38BDF8);
const kAccentSoft = Color(0x2638BDF8);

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
  final text = debug.isEmpty ? 'لا يوجد سجل بعد. جرّب الدخول أو التحديث أولًا.' : debug;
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
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _ip = TextEditingController(text: '192.168.1.1');
  final _user = TextEditingController(text: 'admin');
  final _pass = TextEditingController();
  final _api = HuaweiRouterService();
  bool _loading = false;
  bool _hide = true;

  Future<void> _login() async {
    setState(() => _loading = true);
    _api.setRouterIp(_ip.text);
    final err = await _api.login(_user.text.trim(), _pass.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (err == null) {
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => Dashboard(api: _api)));
    } else {
      toast(context, err, error: true);
    }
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
              const SizedBox(height: 28),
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
              const SizedBox(height: 12),
              const Text('بيانات الدخول مكتوبة غالبًا على الملصق أسفل الراوتر',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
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
  bool _wifiOn = true;
  bool _busy = false;
  bool _loadingDevices = true;
  bool _is5g = false;
  List<RouterDevice> _devices = [];
  final _ssid = TextEditingController();
  final _wifiPass = TextEditingController();

  HuaweiRouterService get api => widget.api;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loadingDevices = true);
    final list = await api.getConnectedDevices();
    if (!mounted) return;
    setState(() {
      _devices = list;
      _loadingDevices = false;
    });
  }

  Future<bool> _run(Future<bool> Function() action, String okMsg) async {
    setState(() => _busy = true);
    final ok = await action();
    if (!mounted) return ok;
    setState(() => _busy = false);
    toast(context, ok ? okMsg : 'الراوتر رفض الأمر. قد تكون الجلسة انتهت أو الفيرموير مختلف',
        error: !ok);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_homeTab(), _devicesTab(), _wifiTab()];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('HG8145V5', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'خروج',
            onPressed: () => Navigator.pushReplacement(
                context, MaterialPageRoute(builder: (_) => const LoginScreen())),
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
              Text(_loadingDevices ? 'جاري عد الأجهزة…' : 'الأجهزة المتصلة: ${_devices.length}',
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
              if (!await confirm(context, 'إعادة تشغيل الراوتر؟',
                  'النت هيقطع حوالي دقيقتين.')) return;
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
    if (_loadingDevices) return const Center(child: CircularProgressIndicator());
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
                  onPressed: _showDebug,
                ),
              ),
            ])
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _devices.length,
              itemBuilder: (context, i) {
                final d = _devices[i];
                return Card(
                  color: kCard,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: kAccentSoft,
                      child: Icon(d.isWifi ? Icons.smartphone : Icons.computer, color: kAccent),
                    ),
                    title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('IP: ${d.ip}\nMAC: ${d.mac}', textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'speed') {
                          _speedDialog(d);
                        } else if (v == 'block' &&
                            await confirm(context, 'حظر ${d.name}؟',
                                'الجهاز مش هيقدر يتصل بالشبكة. تقدر تلغي الحظر من صفحة MAC Filter في الراوتر.')) {
                          await _run(() => api.blockDevice(d.mac), 'تم حظر ${d.name}');
                          _refresh();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'speed', child: Text('تحديد السرعة (تجريبي)')),
                        PopupMenuItem(
                            value: 'block',
                            child: Text('حظر الجهاز', style: TextStyle(color: Colors.redAccent))),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  void _showDebug() => showDebugDialog(context, api.lastDebug);

  void _speedDialog(RouterDevice d) {
    final ctrl = TextEditingController(text: '2048');
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تحديد سرعة ${d.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'أقصى سرعة بالـ Kbps (2048 = 2 ميجابت)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final kbps = int.tryParse(ctrl.text.trim());
              Navigator.pop(c);
              if (kbps == null || kbps <= 0) {
                toast(context, 'اكتب رقم صحيح', error: true);
                return;
              }
              _run(() => api.setDeviceSpeedLimit(d.ip, kbps), 'تم تحديد السرعة');
            },
            child: const Text('تطبيق'),
          ),
        ],
      ),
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

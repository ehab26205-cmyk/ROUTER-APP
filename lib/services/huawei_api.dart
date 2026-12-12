import 'dart:convert';
import 'dart:io' show Cookie, HttpClient;
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

class RouterDevice {
  final String ip, mac, name;
  final bool isWifi;
  RouterDevice({required this.ip, required this.mac, required this.name, required this.isWifi});
}

class HuaweiRouterService {
  final CookieJar _jar = CookieJar();
  late final Dio _dio;
  String baseUrl = 'http://192.168.1.1';
  String _token = '';

  HuaweiRouterService() {
    _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
      responseType: ResponseType.plain,
      followRedirects: false,
      validateStatus: (s) => s != null && s < 500,
    ));
    // الراوتر بيستخدم شهادة HTTPS ذاتية، نقبلها للعناوين المحلية بس
    (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final c = HttpClient();
      c.badCertificateCallback = (cert, host, port) =>
          host.startsWith('192.168.') || host.startsWith('10.') || host.startsWith('172.');
      return c;
    };
    _dio.interceptors.add(CookieManager(_jar));
  }

  void setRouterIp(String ip) {
    ip = ip.trim();
    baseUrl = ip.startsWith('http') ? ip : 'http://$ip';
    if (baseUrl.endsWith('/')) baseUrl = baseUrl.substring(0, baseUrl.length - 1);
  }

  Options get _form => Options(contentType: Headers.formUrlEncodedContentType);

  // هواوي بترجع النصوص مشفرة بصيغة \x2e ... نفكها
  static String _decode(String s) => s.replaceAllMapped(
      RegExp(r'\\x([0-9a-fA-F]{2})'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)));

  // صفحة "مش مسجل دخول" اللي الراوتر بيرجعها لأي طلب من غير جلسة
  bool _isAuthPage(String s) =>
      s.contains('txt_Username') || (s.contains('SSLHostIp') && s.length < 5000);

  static String _short(String s, [int n = 300]) {
    final p = _decode(s).replaceAll(RegExp(r'\s+'), ' ').trim();
    return p.length > n ? '${p.substring(0, n)}…' : p;
  }

  static String _mask(String s) => s.replaceAll(RegExp(r'sid=[^:;,\s\]]+'), 'sid=***');

  Future<String?> _getRandToken(StringBuffer log) async {
    final r = await _dio.post('$baseUrl/asp/GetRandCount.asp');
    final body = r.data.toString().replaceAll('\uFEFF', '').trim();
    log.writeln('■ POST $baseUrl/asp/GetRandCount.asp → ${r.statusCode} | ${body.length} chars\n${_short(body, 200)}\n');
    if (body.isEmpty || body.contains('<') || body.length > 80) return null;
    return body.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  }

  /// يرجع null لو الدخول نجح، أو رسالة الخطأ
  Future<String?> login(String user, String pass) async {
    final log = StringBuffer();
    try {
      final host = Uri.parse(baseUrl).host;
      final schemes = baseUrl.startsWith('https') ? ['https', 'http'] : ['http', 'https'];
      String? rand;
      for (final scheme in schemes) {
        baseUrl = '$scheme://$host';
        await _jar.saveFromResponse(
            Uri.parse('$baseUrl/'), [Cookie('Cookie', 'body:Language:english:id=-1')..path = '/']);
        try {
          rand = await _getRandToken(log);
        } on DioException catch (e) {
          log.writeln('■ $baseUrl → ${e.type}: ${e.message}\n');
        }
        if (rand != null && rand.isNotEmpty) break;
      }
      if (rand == null || rand.isEmpty) {
        lastDebug = log.toString();
        return 'الراوتر لم يعطِ رمز الدخول. اضغط "تشخيص الاتصال" وابعت النتيجة';
      }

      final res = await _dio.post(
        '$baseUrl/login.cgi',
        data: {
          'UserName': user,
          'PassWord': base64Encode(utf8.encode(pass)),
          'Language': 'english',
          'x.X_HW_Token': rand,
        },
        options: _form,
      );
      log.writeln('■ POST $baseUrl/login.cgi → ${res.statusCode}');
      log.writeln(_mask('Set-Cookie: ${res.headers['set-cookie']}'));
      log.writeln('${_short(res.data.toString())}\n');
      final cookies = await _jar.loadForRequest(Uri.parse('$baseUrl/'));
      log.writeln(_mask('Cookies: ${cookies.map((c) => '${c.name}=${c.value}').join('; ')}\n'));

      final ok = await _refreshToken(log);
      lastDebug = log.toString();
      return ok
          ? null
          : 'الدخول لم ينجح. راجع اسم المستخدم وكلمة المرور، أو اضغط "تشخيص الاتصال"';
    } catch (e) {
      log.writeln('error: $e');
      lastDebug = log.toString();
      return 'تعذر الوصول للراوتر على $baseUrl';
    }
  }

  // يتأكد إن الجلسة شغالة ويجيب التوكن المطلوب لأي تعديل
  Future<bool> _refreshToken([StringBuffer? log]) async {
    try {
      final res = await _dio.get('$baseUrl/index.asp');
      final page = res.data.toString();
      log?.writeln('■ GET $baseUrl/index.asp → ${res.statusCode} | ${page.length} chars\n${_short(page, 200)}\n');
      if (res.statusCode != 200 || _isAuthPage(page)) return false;
      final m = RegExp(r'''onttoken[^>]*value=["']([^"']+)''').firstMatch(page);
      if (m != null) {
        _token = m[1]!;
        return true;
      }
      final t = await _dio.post('$baseUrl/html/ssmp/common/getRandString.asp');
      final body = t.data.toString().replaceAll('\uFEFF', '').trim();
      log?.writeln('■ getRandString → ${t.statusCode} | ${_short(body, 100)}\n');
      if (body.isNotEmpty && !body.contains('<') && body.length <= 80) {
        _token = body.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      }
      return true; // الجلسة سليمة حتى لو التوكن مش موجود
    } catch (e) {
      log?.writeln('■ index.asp → error: $e\n');
      return false;
    }
  }

  Future<bool> _set(String path, Map<String, String> data) async {
    try {
      if (!await _refreshToken()) {
        lastDebug = 'الجلسة انتهت. اخرج وادخل تاني.';
        return false;
      }
      final res = await _dio.post('$baseUrl/$path',
          data: {...data, 'x.X_HW_Token': _token}, options: _form);
      final body = res.data.toString();
      lastDebug = '■ POST /$path\n${data.keys.join(', ')}\n→ ${res.statusCode} | ${body.length} chars\n${_short(body, 600)}';
      if (_isAuthPage(body)) return false;
      return res.statusCode == 200 || res.statusCode == 302;
    } catch (e) {
      lastDebug = '■ POST /$path → error: $e';
      return false;
    }
  }

  // نص تشخيصي بيبين كل مسار رد بإيه (لو الأجهزة طلعت صفر)
  String lastDebug = '';

  static const _deviceEndpoints = [
    'html/bbsp/common/GetLanUserDevInfo.asp',
    'html/bbsp/userdevinfo/userdevinfo.asp',
    'html/bbsp/common/lanuserinfo.asp',
    'html/amp/wlaninfo/getassociateddeviceinfo.asp',
    'html/bbsp/dhcpinfo/dhcpinfo.asp',
  ];

  Future<List<RouterDevice>> getConnectedDevices() async {
    final log = StringBuffer();
    for (final ep in _deviceEndpoints) {
      for (final method in ['POST', 'GET']) {
        try {
          final res = await _dio.request('$baseUrl/$ep', options: Options(method: method));
          final raw = res.data.toString();
          final list = _parseDevices(raw);
          if (_isAuthPage(raw)) log.writeln('(صفحة الدخول — الجلسة غير مسجلة)');
          log.writeln('■ $method /$ep → ${res.statusCode} | ${raw.length} chars | ${list.length} devices');
          final preview = _decode(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
          log.writeln(preview.length > 500 ? '${preview.substring(0, 500)}…' : preview);
          log.writeln();
          if (list.isNotEmpty) {
            lastDebug = log.toString();
            return list;
          }
        } catch (e) {
          log.writeln('■ $method /$ep → error: $e\n');
        }
      }
    }
    lastDebug = log.toString();
    return [];
  }

  List<RouterDevice> _parseDevices(String raw) {
    final ipRe = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
    final macRe = RegExp(r'^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$');
    const junk = {
      'online', 'offline', 'wifi', 'eth', 'lan', 'wlan', 'dhcp', 'static', 'ipv4', 'ipv6',
      '--', 'unknown', 'pc', 'phone', 'stb', 'camera', 'other', 'true', 'false', 'active', 'inactive'
    };
    bool isName(String x) =>
        x.length >= 2 &&
        x.length <= 40 &&
        !ipRe.hasMatch(x) &&
        !macRe.hasMatch(x) &&
        !RegExp(r'^[\d\s:./-]+$').hasMatch(x) &&
        !junk.contains(x.toLowerCase()) &&
        !x.contains('InternetGatewayDevice') &&
        !x.toUpperCase().contains('SSID') &&
        !x.toUpperCase().startsWith('LAN');

    final quoted = RegExp("\"([^\"]*)\"|'([^']*)'");
    final seen = <String>{};
    final devices = <RouterDevice>[];
    for (final m in RegExp(r'new\s+\w+\s*\((.*?)\)', dotAll: true).allMatches(raw)) {
      final f = quoted
          .allMatches(m[1]!)
          .map((x) => _decode(x[1] ?? x[2] ?? '').trim())
          .toList();
      final mac = f.firstWhere(macRe.hasMatch, orElse: () => '').replaceAll('-', ':');
      if (mac.isEmpty || !seen.add(mac.toLowerCase())) continue;
      if (f.any((x) => x.toLowerCase() == 'offline')) continue;
      final ip = f.firstWhere(ipRe.hasMatch, orElse: () => '-');
      final isWifi = f.any((x) {
        final u = x.toUpperCase();
        return u.contains('SSID') || u == 'WIFI' || u == 'WLAN';
      });
      String name = (f.length > 9 && isName(f[9])) ? f[9] : f.firstWhere(isName, orElse: () => '');
      if (name.isEmpty) name = 'جهاز غير معروف';
      devices.add(RouterDevice(ip: ip, mac: mac.toUpperCase(), name: name, isWifi: isWifi));
    }
    return devices;
  }

  static final _macRe = RegExp(r'^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$');
  static final _quoted = RegExp("\"([^\"]*)\"|'([^']*)'");

  /// الأجهزة المحظورة: MAC ← اسم القيد في الراوتر (لازم عشان إلغاء الحظر)
  Future<Map<String, String>> getBlockedDevices() async {
    final out = <String, String>{};
    try {
      final res = await _dio.get('$baseUrl/html/bbsp/macfilter/macfilter.asp');
      final raw = res.data.toString();
      for (final m in RegExp(r'new\s+\w+\s*\((.*?)\)', dotAll: true).allMatches(raw)) {
        final f = _quoted.allMatches(m[1]!).map((x) => _decode(x[1] ?? x[2] ?? '').trim()).toList();
        final dom = f.firstWhere((x) => x.contains('MacFilter.'), orElse: () => '');
        final mac = f.firstWhere(_macRe.hasMatch, orElse: () => '');
        if (dom.isNotEmpty && mac.isNotEmpty) out[mac.toUpperCase().replaceAll('-', ':')] = dom;
      }
    } catch (_) {}
    return out;
  }

  Future<bool> blockDevice(String mac) async {
    mac = mac.toUpperCase();
    // تشغيل فلتر الـ MAC على وضع "حظر المحددين" (لو مش شغال)
    await _set(
        'html/bbsp/macfilter/set.cgi?x=InternetGatewayDevice.X_HW_Security&RequestFile=html/bbsp/macfilter/macfilter.asp',
        {'x.MacFilterRight': '1', 'x.MacFilterPolicy': '0'});
    final ok = await _set(
        'html/bbsp/macfilter/add.cgi?x=InternetGatewayDevice.X_HW_Security.MacFilter&RequestFile=html/bbsp/macfilter/macfilter.asp',
        {'x.SourceMACAddress': mac});
    if (!ok) return false;
    final blocked = await getBlockedDevices();
    return blocked.isEmpty || blocked.containsKey(mac);
  }

  Future<bool> unblockDevice(String mac) async {
    mac = mac.toUpperCase();
    final dom = (await getBlockedDevices())[mac];
    if (dom == null) {
      lastDebug = 'الجهاز $mac مش موجود في قايمة الحظر بالراوتر';
      return false;
    }
    final ok = await _set(
        'html/bbsp/macfilter/del.cgi?RequestFile=html/bbsp/macfilter/macfilter.asp', {dom: ''});
    if (!ok) return false;
    return !(await getBlockedDevices()).containsKey(mac);
  }

  // تجريبي: أقصى عدد أجهزة على شبكة الواي فاي
  Future<bool> setMaxDevices(int n, {bool is5G = false}) {
    final i = is5G ? '5' : '1';
    return _set(
        'html/amp/wlanbasic/set.cgi?x=InternetGatewayDevice.LANDevice.1.WLANConfiguration.$i&RequestFile=html/amp/wlanbasic/WlanBasic.asp',
        {'x.X_HW_AssociateNum': '$n'});
  }

  // تجريبي: مسار الـ QoS بيختلف كتير بين نسخ الفيرموير
  Future<bool> setDeviceSpeedLimit(String ip, int kbps) => _set(
      'html/bbsp/qos/add.cgi?x=InternetGatewayDevice.QueueManagement.Classification&RequestFile=html/bbsp/qos/qosadvanced.asp',
      {'x.SourceIP': ip, 'x.PolicerRate': '$kbps'});

  Future<bool> updateWifiSettings(String ssid, String pass, {bool is5G = false}) {
    final i = is5G ? '5' : '1';
    return _set(
        'html/amp/wlanbasic/set.cgi?x=InternetGatewayDevice.LANDevice.1.WLANConfiguration.$i&y=InternetGatewayDevice.LANDevice.1.WLANConfiguration.$i.PreSharedKey.1&RequestFile=html/amp/wlanbasic/WlanBasic.asp',
        {'x.SSID': ssid, 'y.PreSharedKey': pass});
  }

  Future<bool> toggleWifi(bool enable) => _set(
      'html/amp/wlanbasic/set.cgi?x=InternetGatewayDevice.LANDevice.1.WLANConfiguration.1&RequestFile=html/amp/wlanbasic/WlanBasic.asp',
      {'x.Enable': enable ? '1' : '0'});

  Future<bool> rebootRouter() async {
    if (!await _refreshToken()) return false;
    try {
      await _dio.post(
          '$baseUrl/html/ssmp/devmanage/set.cgi?x=InternetGatewayDevice.X_HW_DEBUG.SMP.DM.ResetBoard&RequestFile=html/ssmp/devmanage/cfgfile.asp',
          data: {'x.X_HW_Token': _token},
          options: _form);
    } on DioException {
      // الراوتر غالبًا بيقطع الاتصال وهو بيعيد التشغيل
    }
    return true;
  }
}

import 'dart:convert';
import 'dart:io' show Cookie;
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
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

  /// يرجع null لو الدخول نجح، أو رسالة الخطأ
  Future<String?> login(String user, String pass) async {
    try {
      await _jar.saveFromResponse(
          Uri.parse('$baseUrl/'), [Cookie('Cookie', 'body:Language:english:id=-1')..path = '/']);
      final rand = await _dio.post('$baseUrl/asp/GetRandCount.asp');
      final randToken = rand.data.toString().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      if (randToken.isEmpty) return 'الراوتر لم يرد. تأكد من عنوان الـ IP وأنك متصل بشبكته';

      await _dio.post(
        '$baseUrl/login.cgi',
        data: {
          'UserName': user,
          'PassWord': base64Encode(utf8.encode(pass)),
          'Language': 'english',
          'x.X_HW_Token': randToken,
        },
        options: _form,
      );
      return await _refreshToken() ? null : 'اسم المستخدم أو كلمة المرور غير صحيحة';
    } on DioException {
      return 'تعذر الوصول للراوتر على $baseUrl';
    } catch (e) {
      return 'خطأ غير متوقع: $e';
    }
  }

  // يتأكد إن الجلسة شغالة ويجيب التوكن المطلوب لأي تعديل
  Future<bool> _refreshToken() async {
    try {
      final res = await _dio.get('$baseUrl/index.asp');
      final page = res.data.toString();
      if (res.statusCode != 200 || page.contains('txt_Username')) return false;
      final m = RegExp(r'hwonttoken[^>]*value="([^"]+)"').firstMatch(page);
      if (m != null) {
        _token = m[1]!;
        return true;
      }
      final t = await _dio.post('$baseUrl/html/ssmp/common/getRandString.asp');
      _token = t.data.toString().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      return _token.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _set(String path, Map<String, String> data) async {
    try {
      if (!await _refreshToken()) return false;
      final res = await _dio.post('$baseUrl/$path',
          data: {...data, 'x.X_HW_Token': _token}, options: _form);
      return res.statusCode == 200 || res.statusCode == 302;
    } catch (_) {
      return false;
    }
  }

  Future<List<RouterDevice>> getConnectedDevices() async {
    try {
      final res = await _dio.post('$baseUrl/html/bbsp/common/GetLanUserDevInfo.asp');
      final raw = res.data.toString();
      final ipRe = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
      final macRe = RegExp(r'^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$');
      final seen = <String>{};
      final devices = <RouterDevice>[];
      for (final m in RegExp(r'new USERDevice\((.*?)\)').allMatches(raw)) {
        final f = RegExp(r'"([^"]*)"').allMatches(m[1]!).map((x) => _decode(x[1]!).trim()).toList();
        final mac = f.firstWhere(macRe.hasMatch, orElse: () => '');
        if (mac.isEmpty || !seen.add(mac.toLowerCase())) continue;
        if (f.any((x) => x.toLowerCase() == 'offline')) continue;
        final ip = f.firstWhere(ipRe.hasMatch, orElse: () => '-');
        final isWifi = f.any((x) => x.toUpperCase().contains('SSID') || x.toUpperCase() == 'WIFI');
        final name = (f.length > 9 && f[9].isNotEmpty && f[9] != '--') ? f[9] : 'جهاز غير معروف';
        devices.add(RouterDevice(ip: ip, mac: mac, name: name, isWifi: isWifi));
      }
      return devices;
    } catch (_) {
      return [];
    }
  }

  Future<bool> blockDevice(String mac) => _set(
      'html/bbsp/macfilter/add.cgi?x=InternetGatewayDevice.X_HW_Security.MacFilter&RequestFile=html/bbsp/macfilter/macfilter.asp',
      {'x.SourceMACAddress': mac});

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

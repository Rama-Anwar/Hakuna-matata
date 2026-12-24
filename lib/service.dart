import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'demo_stub.dart' if (dart.library.js_interop) 'demo_web.dart';

typedef J = Map<String, dynamic>;
J obj(dynamic x) =>
    x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
List<J> rows(dynamic x) =>
    x is List
        ? x.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : [];
const configuredApi = String.fromEnvironment('MASAR_API_URL');
final apiBase = configuredApi.isNotEmpty ? configuredApi : (kIsWeb ? Uri.base.resolve('/api').toString() : 'http://127.0.0.1:8000/api');
const firebaseKey = String.fromEnvironment('FIREBASE_WEB_API_KEY',defaultValue:'AIzaSyB_VsMXNoXndjl4Z7mUV-6x8glstKn2qwA');

class MasarService {
  String? token, refreshToken;
DateTime expires=DateTime.fromMillisecondsSinceEpoch(0);
String dataset='primary';
void signOut(){token=null;refreshToken=null;}
Future<void> refresh() async {
 if(DateTime.now().isBefore(expires)) return;
 final r=await http.post(Uri.parse('https://securetoken.googleapis.com/v1/token?key=$firebaseKey'),body:{'grant_type':'refresh_token','refresh_token':refreshToken??''}).timeout(const Duration(seconds:20));
 if(r.statusCode!=200){signOut();throw Exception('Session expired. Sign in again.');}
 final j=obj(jsonDecode(utf8.decode(r.bodyBytes)));token=j['id_token'];refreshToken=j['refresh_token'];expires=DateTime.now().add(Duration(seconds:(int.tryParse('${j['expires_in']}')??3600)-60));
}
  bool get connected => apiBase.isNotEmpty && token != null;
  Future<J> signIn(String email, String password, {bool create = false}) async {
    if (firebaseKey.isEmpty)
      throw Exception('Firebase project configuration is required.');
    final action = create ? 'signUp' : 'signInWithPassword';
    final res = await http
        .post(
          Uri.parse(
            'https://identitytoolkit.googleapis.com/v1/accounts:$action?key=$firebaseKey',
          ),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
            'returnSecureToken': true,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final json = obj(jsonDecode(utf8.decode(res.bodyBytes)));
    if (res.statusCode != 200)
      throw Exception(
        'Sign-in failed. Check your credentials and configuration.',
      );
    token = json['idToken'] as String?;
    refreshToken=json['refreshToken'] as String?;
    expires=DateTime.now().add(const Duration(minutes:55));
    return json;
  }

  Future<J> post(String path, J payload) async {
    if (!connected)
      throw Exception('Connect the authenticated Masar backend first.');
    await refresh();
    final response = await http
        .post(
          Uri.parse('$apiBase$path'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'dataset':dataset,...payload}),
        )
        .timeout(const Duration(seconds: 90));
    final data = obj(jsonDecode(utf8.decode(response.bodyBytes)));
    if (response.statusCode >= 400)
      throw Exception(data['message'] ?? 'Backend request failed.');
    return data;
  }

  J local(String id, J payload) =>
      obj(jsonDecode(runDemo(id, jsonEncode(payload))));
}

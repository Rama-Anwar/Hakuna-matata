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
    J json;
    try {
      json = obj(jsonDecode(utf8.decode(res.bodyBytes)));
    } on FormatException {
      throw Exception('Firebase returned an invalid response. Check your internet connection and Firebase configuration.');
    }
    if (res.statusCode != 200) {
      final firebaseCode = obj(json['error'])['message']?.toString() ?? 'UNKNOWN_ERROR';
      final message = switch (firebaseCode) {
        'EMAIL_NOT_FOUND' || 'INVALID_PASSWORD' || 'INVALID_LOGIN_CREDENTIALS' =>
          'The email or password is incorrect. If you are a new student, choose Create account first.',
        'USER_DISABLED' => 'This account has been disabled. Contact the administrator.',
        'OPERATION_NOT_ALLOWED' =>
          'Email/password sign-in is disabled. In Firebase Console, open Authentication → Sign-in method and enable Email/Password.',
        'TOO_MANY_ATTEMPTS_TRY_LATER' =>
          'Firebase temporarily blocked sign-in attempts. Wait a little and try again.',
        'API_KEY_INVALID' || 'INVALID_API_KEY' =>
          'The Firebase web API key is invalid. Check the Firebase project configuration.',
        'WEAK_PASSWORD' => 'Choose a stronger password with at least 6 characters.',
        'EMAIL_EXISTS' => 'This email already has an account. Switch to Sign in instead.',
        _ => 'Firebase sign-in failed ($firebaseCode). Check the Firebase Authentication settings.',
      };
      throw Exception(message);
    }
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

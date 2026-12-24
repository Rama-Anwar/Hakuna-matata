import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:registration_advisor/main.dart';
import 'package:registration_advisor/service.dart';

class FakeService extends MasarService {
  bool? created;
  bool admin = false;
  @override
  Future<J> signIn(String email, String password, {bool create = false}) async {
    created = create;
    token = 'test-token';
    return {};
  }
  @override
  Future<J> post(String path, J payload) async => {
    'snapshot': {'courses': []}, 'saved': [], 'isAdmin':admin,
  };
}

void main() {
  testWidgets('Starts at login, validates credentials, signs in and out', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FakeService();
    await tester.pumpWidget(MasarApp(service: service));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Masar'), findsOneWidget);
    expect(find.text('Overview'), findsNothing);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'student@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'pass1234');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(service.created, false);
    expect(find.text('Welcome to Masar'), findsNothing);
    expect(find.text('Overview'), findsWidgets);
    expect(find.text('Admin'), findsNothing);
    await tester.tap(find.byTooltip('Account settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Masar'), findsOneWidget);
    expect(find.text('Overview'), findsNothing);
    expect(service.connected, false);
  });

  testWidgets('Account creation fits a phone display', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FakeService();
    await tester.pumpWidget(MasarApp(service: service));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New to Masar? Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'student@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'pass1234');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(service.created, true);
    expect(find.text('Overview'), findsWidgets);
  });
  testWidgets('Admin account opens restricted admin dashboard', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FakeService()..admin=true;
    await tester.pumpWidget(MasarApp(service: service));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'admin@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'pass1234');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Admin dashboard'), findsOneWidget);
    expect(find.text('Overview'), findsNothing);
    expect(find.text('Data administration'), findsOneWidget);
    expect(find.text('Save changes'), findsNWidgets(2));
  });

}

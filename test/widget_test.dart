import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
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
  final requests=<String>[];
  @override
  Future<J> post(String path, J payload) async {
    requests.add(path);
    if(path=='/admin/validate') return {'rows':1};
    if(path=='/admin/save') return {'courses':1,'sections':1,'skipped':0};
    if(path=='/plan/extract') return {'dataset':'alternate','rows':[{'code':'7701011101','grade':'B+','sourceGrade':'B+'}],'message':'Report imported'};
    return {'snapshot':{'courses':dataset=='alternate'?[{'code':'7701011101','name':'Sample course','credits':3}]:[]},'saved':[],'isAdmin':admin};
  }
}

class FakePicker extends FilePicker {
  final List<String> names;
  FakePicker(this.names);
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle, String? initialDirectory, FileType type=FileType.any,
    List<String>? allowedExtensions, Function(FilePickerStatus)? onFileLoading,
    bool allowCompression=true, int compressionQuality=30, bool allowMultiple=false,
    bool withData=false, bool withReadStream=false, bool lockParentWindow=false,
    bool readSequential=false,
  }) async {
    final name=names.removeAt(0);
    return FilePickerResult([PlatformFile(name:name,size:3,bytes:Uint8List.fromList([1,2,3]))]);
  }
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

  testWidgets('Admin can pick both files and save uploaded data', (tester) async {
    tester.view.physicalSize=const Size(1440,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FilePicker.platform=FakePicker(['catalog.csv','timetable.csv']);
    final service=FakeService()..admin=true;
    await tester.pumpWidget(MasarApp(service:service));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0),'admin@example.com');
    await tester.enterText(find.byType(TextFormField).at(1),'test1234');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Select CSV').first);
    await tester.tap(find.text('Select CSV').first);
    await tester.pumpAndSettle();
    expect(find.text('catalog.csv'),findsOneWidget);
    await tester.ensureVisible(find.text('Select CSV').first);
    await tester.tap(find.text('Select CSV').first);
    await tester.pumpAndSettle();
    expect(find.text('timetable.csv'),findsOneWidget);
    final save=find.text('Save changes').last;
    await tester.ensureVisible(save); await tester.tap(save);
    await tester.pumpAndSettle();
    expect(service.requests.where((x)=>x=='/admin/validate').length,2);
    expect(service.requests,contains('/admin/save'));
    expect(find.textContaining('Saved to Firestore'),findsOneWidget);
  });
  testWidgets('Student PDF picker switches to matched dataset and displays draft', (tester) async {
    tester.view.physicalSize=const Size(1440,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FilePicker.platform=FakePicker(['report.pdf']);
    final service=FakeService();
    await tester.pumpWidget(MasarApp(service:service));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0),'student@example.com');
    await tester.enterText(find.byType(TextFormField).at(1),'test1234');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Study plan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(service.requests,contains('/plan/extract'));
    expect(service.dataset,'alternate');
    expect(find.text('report.pdf'),findsOneWidget);
    expect(find.text('Report imported'),findsOneWidget);
  });

}

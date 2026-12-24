import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:registration_advisor/main.dart';

void main() {
  testWidgets('Masar app opens its MaterialApp', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MasarApp());
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}

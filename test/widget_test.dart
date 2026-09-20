import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wasl/features/auth/screens/activation_screen.dart';
import 'package:wasl/features/splash/splash_screen.dart';
import 'package:wasl/main.dart';

void main() {
  testWidgets('App renders splash screen successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const WaslApp());

    // Verify splash screen branding
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Seamless Quranic Connection'), findsOneWidget);
    expect(find.text('by Tahseena'), findsOneWidget);
  });

  testWidgets('Activation screen renders form elements correctly', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ActivationScreen(),
      ),
    );

    // Check Header & Branding
    expect(find.text('WASL'), findsOneWidget);
    expect(find.text('Seamless Quran Connection'), findsOneWidget);

    // Check Activation Screen Elements
    expect(find.text('Aktivasi Akun Wasl'), findsOneWidget);
    expect(find.text('Nama Lengkap'), findsOneWidget);
    expect(find.text('Kode Aktivasi'), findsOneWidget);
    expect(find.text('Aktivasi Akun'), findsOneWidget);
  });
}

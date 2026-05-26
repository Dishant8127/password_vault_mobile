import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_vault_mobile/main.dart';

void main() {
  testWidgets('App starts without crash', (WidgetTester tester) async {
    await tester.pumpWidget(const PasswordVaultApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}

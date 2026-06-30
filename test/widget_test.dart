import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_keycloak/main.dart';

void main() {
  testWidgets('shows Keycloak login form', (WidgetTester tester) async {
    await tester.pumpWidget(const KeycloakDemoApp());

    expect(find.text('Keycloak Login'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Keycloak URL'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Realm'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Client ID'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Login'), findsOneWidget);
  });
}

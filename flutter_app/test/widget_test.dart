import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:uniequip_mobile/main.dart';

void main() {
  testWidgets('Login page navigates to create account page', (WidgetTester tester) async {
    await tester.pumpWidget(const UniEquipApp());

    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Create borrower account'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);
  });
}

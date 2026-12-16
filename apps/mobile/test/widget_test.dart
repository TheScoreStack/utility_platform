import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:platform_mobile/core/api_client.dart';
import 'package:platform_mobile/modules/module_registry.dart';
import 'package:platform_mobile/screens/module_hub.dart';

void main() {
  testWidgets('renders the module catalog', (tester) async {
    // The app root is now an auth gate (RootGate) that needs Amplify, which
    // isn't available in widget tests — exercise the hub directly.
    final api = ApiClient(
      baseUrl: 'https://example.test',
      tokenProvider: () async => 'token',
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ModuleHub(modules: registeredModules, api: api),
      ),
    );
    await tester.pump();

    expect(find.text('Stack Core'), findsWidgets);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Atlas'), findsOneWidget);
    // Invite-only tools stay hidden until access is confirmed.
    expect(find.text('Harmony'), findsNothing);
  });
}

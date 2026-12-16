// Renders the hub and Group Expenses screens at iPhone size with real fonts
// and writes PNGs, for UX reviews (before/after). Off by default; run with:
//   EXPENSES_SHOT_DIR=/tmp/shots flutter test test/screenshots/expenses_shots_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:platform_mobile/core/api_client.dart';
import 'package:platform_mobile/core/app_theme.dart';
import 'package:platform_mobile/models/models.dart';
import 'package:platform_mobile/modules/group_expenses/screens/account_screen.dart';
import 'package:platform_mobile/modules/group_expenses/screens/members_screen.dart';
import 'package:platform_mobile/modules/group_expenses/screens/scan_review_screen.dart';
import 'package:platform_mobile/modules/group_expenses/screens/sign_in_screen.dart';
import 'package:platform_mobile/modules/group_expenses/screens/trip_detail_screen.dart';
import 'package:platform_mobile/modules/group_expenses/screens/trip_list_screen.dart';
import 'package:platform_mobile/modules/module_registry.dart';
import 'package:platform_mobile/screens/module_hub.dart';

final shotDir = Platform.environment['EXPENSES_SHOT_DIR'];

Future<void> _loadFonts() async {
  Future<void> load(List<String> families, String path) async {
    final bytes = File(path).readAsBytesSync();
    for (final family in families) {
      final loader = FontLoader(
        family,
      )..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
      await loader.load();
    }
  }

  // Styles without a family fall back to the test font (boxes) in
  // flutter_test but to the system font on a phone; load SF under it.
  await load([
    'Roboto',
    'FlutterTest',
    '.SF Pro Text',
    '.SF Pro Display',
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
  ], '/System/Library/Fonts/SFNS.ttf');
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  await load(
    ['MaterialIcons'],
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
}

const me = 'user-me';
String _ago(int days) =>
    DateTime.now().subtract(Duration(days: days)).toUtc().toIso8601String();

final _members =
    [
          {
            'memberId': me,
            'displayName': 'Sam Rivera',
            'email': 'sam@example.com',
          },
          {'memberId': 'u2', 'displayName': 'Jordan Lee'},
          {'memberId': 'u3', 'displayName': 'Priya Patel'},
          {'memberId': 'u4', 'displayName': 'Alex Kim', 'placeholder': true},
        ]
        .map(
          (m) => {'tripId': 't1', 'addedBy': me, 'createdAt': _ago(20), ...m},
        )
        .toList();
final _ids = _members.map((m) => m['memberId']! as String).toList();

Map<String, Object?> _expense(
  String id,
  int days,
  String description,
  double total,
  String paid, [
  Map<String, Object?> extra = const {},
]) => {
  'tripId': 't1',
  'expenseId': id,
  'createdAt': _ago(days),
  'updatedAt': _ago(days),
  'description': description,
  'total': total,
  'currency': 'USD',
  'paidByMemberId': paid,
  'sharedWithMemberIds': _ids,
  'allocations': [
    for (final m in _ids) {'memberId': m, 'amount': total / 4},
  ],
  'createdBy': paid,
  ...extra,
};

final _trip = {
  'tripId': 't1',
  'ownerId': me,
  'name': 'Big Sur weekend',
  'startDate': '2026-11-20',
  'endDate': '2026-11-23',
  'createdAt': _ago(20),
  'updatedAt': _ago(1),
  'currency': 'USD',
};

final _summary = {
  'trip': _trip,
  'members': _members,
  'expenses': [
    _expense('e1', 1, 'Dinner at Nopa', 184.4, me, {
      'category': 'food',
      'vendor': 'Nopa',
      'tax': 14.2,
      'tip': 30,
      'receiptId': 'r1',
      'lineItems': [
        {
          'lineItemId': 'l1',
          'description': 'Burrata',
          'total': 18,
          'assignedMemberIds': [me, 'u2'],
        },
        {
          'lineItemId': 'l2',
          'description': 'Pork chop',
          'total': 38,
          'assignedMemberIds': ['u3'],
        },
        {
          'lineItemId': 'l3',
          'description': 'Wine',
          'total': 84.2,
          'assignedMemberIds': <String>[],
        },
      ],
    }),
    _expense('e2', 2, 'Airbnb — 3 nights', 912, 'u2', {'category': 'lodging'}),
    _expense('e3', 2, 'Groceries', 76.18, 'u3', {'category': 'groceries'}),
    _expense('e4', 3, 'Gas', 58, me, {'category': 'transport'}),
    _expense('e5', 4, 'Museum tickets', 96, 'u2', {'category': 'activities'}),
    _expense('e6', 5, 'Coffee', 21.5, 'u3', {'category': 'food'}),
  ],
  'draftExpenses': [
    _expense('d1', 0, 'Parking', 24, me, {'draft': true}),
  ],
  'deletedExpenses': <Object>[],
  'receipts': <Object>[],
  'settlements': [
    {
      'tripId': 't1',
      'settlementId': 's1',
      'fromMemberId': 'u3',
      'toMemberId': me,
      'amount': 40,
      'currency': 'USD',
      'createdAt': _ago(1),
      'createdBy': 'u3',
      'confirmedAt': _ago(1),
    },
  ],
  'deletedSettlements': <Object>[],
  'pendingSettlements': <Object>[],
  'recurringExpenses': <Object>[],
  'balances': [
    {'memberId': me, 'displayName': 'Sam Rivera', 'balance': 52.3},
    {'memberId': 'u2', 'displayName': 'Jordan Lee', 'balance': 671.6},
    {'memberId': 'u3', 'displayName': 'Priya Patel', 'balance': -270.9},
    {'memberId': 'u4', 'displayName': 'Alex Kim', 'balance': -453},
  ],
  'currentUserId': me,
};

final _trips = {
  'trips': [
    {..._trip, 'owedToYou': 52.3, 'outstandingBalance': 0},
    {
      ..._trip,
      'tripId': 't2',
      'name': 'Tahoe ski cabin',
      'startDate': '2027-01-15',
      'endDate': '2027-01-19',
      'owedToYou': 0,
      'outstandingBalance': 118.25,
      'hasPendingActions': true,
    },
    {
      ..._trip,
      'tripId': 't3',
      'name': 'Roommates — December',
      'startDate': null,
      'endDate': null,
      'owedToYou': 0,
      'outstandingBalance': 0,
    },
    {
      ..._trip,
      'tripId': 't4',
      'name': 'Lisbon 2025',
      'startDate': '2025-06-02',
      'endDate': '2025-06-09',
      'archivedAt': _ago(100),
      'owedToYou': 0,
      'outstandingBalance': 0,
    },
  ],
};

final _profile = {
  'profile': {
    'userId': me,
    'displayName': 'Sam Rivera',
    'email': 'sam@example.com',
    'paymentMethods': {'venmo': 'sam-r', 'primary': 'venmo'},
  },
};

ApiClient _api() => ApiClient(
  baseUrl: 'https://example.test',
  tokenProvider: () async => 'token',
  httpClient: MockClient((request) async {
    final path = request.url.path;
    Object body = const {};
    if (path == '/trips') body = _trips;
    if (RegExp(r'^/trips/t\d$').hasMatch(path)) body = _summary;
    if (path.endsWith('/invite')) {
      body = {
        'invite': {'inviteId': 'abc123'},
      };
    }
    if (path == '/profile') body = _profile;
    return http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }),
);

/// Which themes to render. Each shot is written once per entry.
final Map<String, ThemeData Function()> themes = {
  'light': AppTheme.light,
  'dark': AppTheme.dark,
};

void main() {
  if (shotDir == null) {
    test('screenshots (set EXPENSES_SHOT_DIR to render)', () {}, skip: true);
    return;
  }

  final boundary = GlobalKey();
  final navKey = GlobalKey<NavigatorState>();

  Future<void> pump(
    WidgetTester tester,
    ThemeData Function() theme,
    Widget home,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556); // iPhone 15
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 177, bottom: 102);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugDisableShadows = false;
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          navigatorKey: navKey,
          debugShowCheckedModeBanner: false,
          // Built after the iOS override so typography resolves to SF.
          theme: theme(),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    await settle(tester);
    await tester.runAsync(() async {
      final object =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await object.toImage(pixelRatio: 1);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shotDir/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  setUpAll(_loadFonts);

  for (final entry in themes.entries) {
    final mode = entry.key;
    ThemeData theme() => entry.value();

    shotTest('$mode hub', (tester) async {
      await pump(tester, theme, ModuleHub(modules: registeredModules));
      await shoot(tester, 'e01-hub-$mode');
    });

    shotTest('$mode trip list', (tester) async {
      await pump(
        tester,
        theme,
        TripListScreen(api: _api(), onSignOut: () async {}),
      );
      await shoot(tester, 'e02-trips-$mode');
    });

    shotTest('$mode trip detail', (tester) async {
      await pump(
        tester,
        theme,
        TripDetailScreen(
          api: _api(),
          tripId: 't1',
          tripName: 'Big Sur weekend',
        ),
      );
      await shoot(tester, 'e03-trip-expenses-$mode');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -600));
      await shoot(tester, 'e04-trip-expenses-scrolled-$mode');
      await tester.tap(find.text('Settle up').first);
      await shoot(tester, 'e05-trip-settle-$mode');
      await tester.tap(find.text('Record').last);
      await shoot(tester, 'e12-record-payment-$mode');
    });

    shotTest('$mode invite', (tester) async {
      await pump(
        tester,
        theme,
        TripDetailScreen(
          api: _api(),
          tripId: 't1',
          tripName: 'Big Sur weekend',
        ),
      );
      await tester.tap(find.byTooltip('Invite'));
      await shoot(tester, 'e13-invite-$mode');
    });

    shotTest('$mode new trip', (tester) async {
      await pump(
        tester,
        theme,
        TripListScreen(api: _api(), onSignOut: () async {}),
      );
      await tester.tap(find.byTooltip('New trip'));
      await shoot(tester, 'e14-new-trip-$mode');
    });

    shotTest('$mode add expense', (tester) async {
      await pump(
        tester,
        theme,
        TripDetailScreen(
          api: _api(),
          tripId: 't1',
          tripName: 'Big Sur weekend',
        ),
      );
      await tester.tap(find.text('Add expense').first);
      await shoot(tester, 'e06-add-choice-$mode');
      final manual = find.text('Quick expense');
      if (manual.evaluate().isNotEmpty) {
        await tester.tap(manual.first);
        await shoot(tester, 'e07-quick-expense-$mode');
      }
    });

    shotTest('$mode trip menu', (tester) async {
      await pump(
        tester,
        theme,
        TripDetailScreen(
          api: _api(),
          tripId: 't1',
          tripName: 'Big Sur weekend',
        ),
      );
      final menu = find.byTooltip('Trip options');
      if (menu.evaluate().isNotEmpty) {
        await tester.tap(menu.first);
        await shoot(tester, 'e08-trip-menu-$mode');
      }
    });

    shotTest('$mode itemized', (tester) async {
      final summary = TripSummary.fromJson(_summary);
      await pump(
        tester,
        theme,
        ScanReviewScreen(api: _api(), summary: summary),
      );
      await shoot(tester, 'e09-itemized-$mode');
    });

    shotTest('$mode members', (tester) async {
      final summary = TripSummary.fromJson(_summary);
      await pump(tester, theme, MembersScreen(api: _api(), summary: summary));
      await shoot(tester, 'e10-members-$mode');
    });

    shotTest('$mode sign in', (tester) async {
      await pump(tester, theme, SignInScreen(onSignedIn: () {}));
      await shoot(tester, 'e15-sign-in-$mode');
    });

    shotTest('$mode account', (tester) async {
      await pump(tester, theme, AccountScreen(api: _api()));
      await shoot(tester, 'e11-account-$mode');
    });
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var round = 0; round < 3; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

/// Wraps a screenshot test so the debug overrides are reset before
/// flutter_test checks that they were.
void shotTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    }
  });
}

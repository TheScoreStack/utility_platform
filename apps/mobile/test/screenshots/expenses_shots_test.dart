// Renders the home screen and Group Expenses screens at iPhone size with real
// fonts and writes PNGs, for UX reviews (before/after). Off by default; run:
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
import 'package:platform_mobile/core/person_colors.dart';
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
  // Money uses SF Pro Rounded (kMoneyFontFamily); macOS ships it.
  await load([
    '.SF Pro Rounded',
    'SF Pro Rounded',
  ], '/System/Library/Fonts/SFNSRounded.ttf');
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  await load(
    ['MaterialIcons'],
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
}

const me = 'user-me';

/// Fixed mid-day UTC timestamps so the day headers read like the mockup
/// ("Sunday, Nov 23") in any local zone.
String _on(int day, int hour) =>
    DateTime.utc(2026, 11, day, 18 + hour).toIso8601String();

final _members =
    [
          {
            'memberId': me,
            'displayName': 'Sam Rivera',
            'email': 'sam@example.com',
          },
          {
            'memberId': 'u2',
            'displayName': 'Jordan Lee',
            'paymentMethods': {'venmo': 'jordan-lee', 'primary': 'venmo'},
          },
          {'memberId': 'u3', 'displayName': 'Priya Patel'},
          {'memberId': 'u4', 'displayName': 'Maya Chen', 'placeholder': true},
        ]
        .map(
          (m) => {
            'tripId': 't1',
            'addedBy': me,
            'createdAt': '2026-11-01T00:00:00Z',
            ...m,
          },
        )
        .toList();
final _ids = _members.map((m) => m['memberId']! as String).toList();

Map<String, Object?> _expense(
  String id,
  String createdAt,
  String description,
  double total,
  String paid, [
  Map<String, Object?> extra = const {},
]) {
  final cents = (total * 100).round();
  final base = cents ~/ 4;
  final remainder = cents - base * 4;
  return {
    'tripId': 't1',
    'expenseId': id,
    'createdAt': createdAt,
    'updatedAt': createdAt,
    'description': description,
    'total': total,
    'currency': 'USD',
    'paidByMemberId': paid,
    'sharedWithMemberIds': _ids,
    'allocations': [
      for (final m in _ids)
        {'memberId': m, 'amount': (base + (m == paid ? remainder : 0)) / 100},
    ],
    'createdBy': paid,
    ...extra,
  };
}

final _trip = {
  'tripId': 't1',
  'ownerId': me,
  'name': 'Big Sur weekend',
  'startDate': '2026-11-20',
  'endDate': '2026-11-23',
  'createdAt': '2026-11-01T00:00:00Z',
  'updatedAt': '2026-11-23T00:00:00Z',
  'currency': 'USD',
};

final _expenses = [
  _expense('e1', _on(23, 2), 'Gas', 58, me, {'category': 'transport'}),
  _expense('e2', _on(23, 1), 'Coffee', 21.6, 'u3', {'category': 'food'}),
  _expense('e3', _on(22, 2), 'Dinner at Nepenthe', 184.4, me, {
    'category': 'food',
    'vendor': 'Nepenthe',
    'tax': 14.2,
    'tip': 30,
    'receiptId': 'r1',
    'lineItems': [
      {
        'lineItemId': 'l1',
        'description': 'Ambrosia burgers',
        'total': 72,
        'assignedMemberIds': [me, 'u2', 'u3', 'u4'],
      },
      {
        'lineItemId': 'l2',
        'description': 'Wine',
        'total': 68.2,
        'assignedMemberIds': <String>[],
      },
    ],
  }),
  _expense('e4', _on(22, 1), 'Whale watching', 96, 'u4', {
    'category': 'activities',
  }),
  _expense('e5', _on(21, 1), 'Groceries', 76.2, 'u3', {
    'category': 'groceries',
  }),
  _expense('e6', _on(20, 1), 'Airbnb, 3 nights', 912, 'u2', {
    'category': 'lodging',
  }),
];

Map<String, Object?> _summaryJson({
  bool withDraft = false,
  bool withHistory = false,
}) => {
  'trip': _trip,
  'members': _members,
  'expenses': _expenses,
  'draftExpenses': [
    if (withDraft)
      _expense('d1', _on(23, 3), 'Parking', 24, me, {'draft': true}),
  ],
  'deletedExpenses': <Object>[],
  'receipts': <Object>[],
  'settlements': [
    if (withHistory)
      {
        'tripId': 't1',
        'settlementId': 's1',
        'fromMemberId': 'u3',
        'toMemberId': 'u2',
        'amount': 100,
        'currency': 'USD',
        'createdAt': _on(23, 4),
        'createdBy': 'u3',
        'confirmedAt': _on(23, 4),
      },
  ],
  'deletedSettlements': <Object>[],
  'pendingSettlements': <Object>[],
  'recurringExpenses': <Object>[],
  'balances': [
    {'memberId': me, 'displayName': 'Sam Rivera', 'balance': -94.65},
    {'memberId': 'u2', 'displayName': 'Jordan Lee', 'balance': 574.95},
    {'memberId': 'u3', 'displayName': 'Priya Patel', 'balance': -239.25},
    {'memberId': 'u4', 'displayName': 'Maya Chen', 'balance': -241.05},
  ],
  'currentUserId': me,
};

final _trips = {
  'trips': [
    {..._trip, 'owedToYou': 0, 'outstandingBalance': 94.65},
    {
      ..._trip,
      'tripId': 't2',
      'name': 'Tahoe ski cabin',
      'startDate': '2027-01-15',
      'endDate': '2027-01-19',
      'owedToYou': 52.3,
      'outstandingBalance': 0,
      'hasPendingActions': true,
    },
    {
      ..._trip,
      'tripId': 't3',
      'name': 'Roommates, December',
      'startDate': null,
      'endDate': null,
      'owedToYou': 0,
      'outstandingBalance': 0,
    },
    {
      ..._trip,
      'tripId': 't4',
      'name': 'Lisbon',
      'startDate': '2025-06-02',
      'endDate': '2025-06-09',
      'archivedAt': '2025-07-01T00:00:00Z',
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
    if (path == '/trips/t1') body = _summaryJson();
    if (path == '/trips/t8') body = _summaryJson(withHistory: true);
    if (path == '/trips/t9') body = _summaryJson(withDraft: true);
    if (path.endsWith('/invite')) {
      body = {
        'invite': {'inviteId': 'abc123'},
      };
    }
    if (path == '/profile') body = _profile;
    if (path == '/harmony-ledger/access') {
      body = {'allowed': true};
    }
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

  /// Pumps [home] as the root route, or — with [pushed] — pushes it over a
  /// blank root so back buttons render like they do in the app.
  Future<void> pump(
    WidgetTester tester,
    ThemeData Function() theme,
    Widget home, {
    bool pushed = false,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532); // iPhone 14/15 (390pt)
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 162, bottom: 102);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugDisableShadows = false;
    PersonColors.register(TripSummary.fromJson(_summaryJson()));
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          navigatorKey: navKey,
          debugShowCheckedModeBanner: false,
          // Built after the iOS override so typography resolves to SF.
          theme: theme(),
          home: pushed ? const Scaffold() : home,
        ),
      ),
    );
    if (pushed) {
      navKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => home));
    }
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

  Widget trip([String id = 't1']) =>
      TripDetailScreen(api: _api(), tripId: id, tripName: 'Big Sur weekend');

  setUpAll(_loadFonts);

  for (final entry in themes.entries) {
    final mode = entry.key;
    ThemeData theme() => entry.value();

    shotTest('$mode home', (tester) async {
      await pump(
        tester,
        theme,
        ModuleHub(modules: registeredModules, api: _api()),
      );
      await shoot(tester, 'e01-home-$mode');
    });

    shotTest('$mode trip list', (tester) async {
      await pump(
        tester,
        theme,
        TripListScreen(api: _api(), onSignOut: () async {}),
        pushed: true,
      );
      await shoot(tester, 'e02-trips-$mode');
    });

    shotTest('$mode trip detail', (tester) async {
      await pump(tester, theme, trip(), pushed: true);
      await shoot(tester, 'e03-trip-$mode');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await shoot(tester, 'e04-trip-scrolled-$mode');
      await tester.tap(find.text('Dinner at Nepenthe'));
      await shoot(tester, 'e04b-trip-expanded-$mode');
    });

    shotTest('$mode settle up', (tester) async {
      await pump(tester, theme, trip(), pushed: true);
      await tester.tap(find.text('Settle up').first);
      await shoot(tester, 'e05-settle-$mode');
      await tester.tap(find.text('Mark as paid'));
      await shoot(tester, 'e12-record-payment-$mode');
    });

    shotTest('$mode settle up history', (tester) async {
      await pump(tester, theme, trip('t8'), pushed: true);
      await tester.tap(find.text('Settle up').first);
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await shoot(tester, 'e05b-settle-history-$mode');
    });

    shotTest('$mode add expense', (tester) async {
      await pump(tester, theme, trip(), pushed: true);
      await tester.tap(find.text('Add expense').first);
      await settle(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '184.40');
      await tester.enterText(fields.at(1), 'Dinner at Nepenthe');
      FocusManager.instance.primaryFocus?.unfocus();
      await shoot(tester, 'e06-add-expense-$mode');
      await tester.tap(find.text('Amounts'));
      await shoot(tester, 'e07-add-expense-amounts-$mode');
    });

    shotTest('$mode receipt source', (tester) async {
      await pump(tester, theme, trip(), pushed: true);
      await tester.tap(find.byTooltip('Scan a receipt'));
      await shoot(tester, 'e16-receipt-source-$mode');
    });

    shotTest('$mode trip with draft', (tester) async {
      await pump(tester, theme, trip('t9'), pushed: true);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -420));
      await shoot(tester, 'e17-trip-draft-$mode');
    });

    shotTest('$mode trip menu', (tester) async {
      await pump(tester, theme, trip(), pushed: true);
      await tester.tap(find.byTooltip('Trip options'));
      await shoot(tester, 'e08-trip-menu-$mode');
      await tester.tap(find.text('Invite people'));
      await shoot(tester, 'e13-invite-$mode');
    });

    shotTest('$mode new trip', (tester) async {
      await pump(
        tester,
        theme,
        TripListScreen(api: _api(), onSignOut: () async {}),
        pushed: true,
      );
      await tester.tap(find.byTooltip('New trip'));
      await shoot(tester, 'e14-new-trip-$mode');
    });

    shotTest('$mode itemized', (tester) async {
      final summary = TripSummary.fromJson(_summaryJson());
      await pump(
        tester,
        theme,
        ScanReviewScreen(api: _api(), summary: summary),
        pushed: true,
      );
      await shoot(tester, 'e09-itemized-$mode');
    });

    shotTest('$mode members', (tester) async {
      final summary = TripSummary.fromJson(_summaryJson());
      await pump(
        tester,
        theme,
        MembersScreen(api: _api(), summary: summary),
        pushed: true,
      );
      await shoot(tester, 'e10-members-$mode');
    });

    shotTest('$mode sign in', (tester) async {
      await pump(tester, theme, SignInScreen(onSignedIn: () {}));
      await shoot(tester, 'e15-sign-in-$mode');
    });

    shotTest('$mode account', (tester) async {
      await pump(tester, theme, AccountScreen(api: _api()), pushed: true);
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

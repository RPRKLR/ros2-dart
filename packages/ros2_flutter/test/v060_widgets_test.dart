// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ros2_flutter/ros2_flutter.dart';
import 'package:ros2_flutter/viz.dart';

import 'support/fake_client.dart';

void main() {
  setUpAll(registerStandardMessages);

  late FakeTransport transport;
  late Ros2Client client;

  setUp(() => (:client, :transport) = fakeClient());
  tearDown(() => client.close());

  Future<void> pump(WidgetTester tester, Widget child, {ThemeData? theme}) =>
      tester.pumpWidget(MaterialApp(
        theme: theme,
        home: RosConnection.withClient(
          client: client,
          child: Scaffold(body: child),
        ),
      ));

  void answer(String service, Map<String, Object?> values) {
    final call = transport.sent.lastWhere((f) => f['service'] == service);
    transport.emit({
      'op': 'service_response',
      'id': call['id'],
      'service': service,
      'result': true,
      'values': values,
    });
  }

  testWidgets('status colours come from the theme when it has them',
      (tester) async {
    const own = RosStatusColors(
      ok: Color(0xFF000001),
      warn: Color(0xFF000002),
      error: Color(0xFF000003),
      muted: Color(0xFF000004),
    );
    late RosStatusColors found;
    final child = Builder(builder: (context) {
      found = RosStatusColors.of(context);
      return const SizedBox();
    });
    await pump(tester, child, theme: ThemeData(extensions: const [own]));
    expect(found.ok, own.ok);
    await tester.pumpWidget(MaterialApp(theme: ThemeData(), home: child));
    await tester.pumpAndSettle(); // The theme changes gradually.
    expect(found.ok, isNot(own.ok));
  });

  testWidgets('3D view shapes come from the theme when it has them',
      (tester) async {
    const square = RoundedRectangleBorder();
    Future<(ShapeBorder?, ShapeBorder)> shapes(ThemeData theme) async {
      final scene = VizScene(client, displays: []);
      await pump(tester, RosVizView(key: UniqueKey(), scene: scene),
          theme: theme);
      await tester.pumpAndSettle(const Duration(milliseconds: 10));
      final button = tester.widget<Material>(find
          .descendant(
            of: find.widgetWithIcon(IconButton, Icons.pause),
            matching: find.byType(Material),
          )
          .first);
      final chip = tester.widget<DecoratedBox>(find
          .ancestor(
            of: find.textContaining('Waiting for'),
            matching: find.byType(DecoratedBox),
          )
          .first);
      await tester.pumpWidget(const SizedBox());
      scene.dispose();
      return (button.shape, (chip.decoration as ShapeDecoration).shape);
    }

    expect(
      await shapes(ThemeData(
        chipTheme: const ChipThemeData(shape: square),
        iconButtonTheme:
            IconButtonThemeData(style: IconButton.styleFrom(shape: square)),
      )),
      (square, square),
    );
    expect(await shapes(ThemeData()), (
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ));
  });

  testWidgets('hidden, the app stops receiving after a grace period',
      (tester) async {
    for (final t in ['/cloud', '/alerts']) {
      final sub = client.subscribeJson(t).listen((_) {});
      addTearDown(sub.cancel);
    }
    await tester.pumpWidget(RosConnection.withClient(
      client: client,
      pauseWhenHidden: true,
      keepWhenHidden: const {'/alerts'},
      child: const SizedBox(),
    ));
    await tester.pump();
    List<Object?> ops(String op) => [
          for (final f in transport.sent)
            if (f['op'] == op) f['topic']
        ];
    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    const away = [AppLifecycleState.inactive, AppLifecycleState.hidden];
    const back = [AppLifecycleState.inactive, AppLifecycleState.resumed];

    go(away);
    await tester.pump(const Duration(seconds: 4));
    go(back);
    await tester.pump(const Duration(seconds: 10));
    expect(ops('unsubscribe'), isEmpty); // A glance elsewhere.

    go(away);
    await tester.pump(const Duration(seconds: 6));
    expect(ops('unsubscribe'), ['/cloud']);
    transport.sent.clear();
    go(back);
    expect(ops('subscribe'), ['/cloud']);
  });

  testWidgets("the app's own hold survives a resume", (tester) async {
    await pump(tester, const SizedBox());
    client.holdSubscriptions();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(client.isHoldingSubscriptions, isTrue);
  });

  testWidgets('the link label shows the round trip, then silence',
      (tester) async {
    await pump(tester, const RosLinkStatus());
    await tester.pump();
    await tester.pump();
    expect(find.text('connected'), findsOneWidget);
    answer('/rosapi/get_time', const {});
    await tester.pump();
    await tester.pump();
    expect(find.textContaining(' ms'), findsOneWidget);
    // Asked again at 2 s, given up on 4 s later.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('no answer'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('parameters are listed, filtered by name and value',
      (tester) async {
    await pump(tester, const RosParametersView(node: '/planner'));
    await tester.pump();
    Future<void> answerAll() async {
      for (final (service, values) in [
        (
          'list_parameters',
          {
            'result': {
              'names': ['tolerance', 'plugin'],
            },
          }
        ),
        (
          'get_parameter_types',
          {
            'types': [4, 3],
          }
        ),
        (
          'get_parameters',
          {
            'values': [
              {'type': 4, 'string_value': 'NavFn'},
              {'type': 3, 'double_value': 0.5},
            ],
          }
        ),
      ]) {
        answer('/planner/$service', values);
        await tester.pump();
        await tester.pump();
      }
    }

    await answerAll();
    expect(find.text('NavFn'), findsOneWidget);
    expect(find.text('0.5'), findsOneWidget);
    transport.sent.clear();
    await tester.tap(find.byTooltip('Read again'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await answerAll();
    expect(find.text('NavFn'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'navfn');
    await tester.pump();
    expect(find.text('plugin'), findsOneWidget);
    expect(find.text('tolerance'), findsNothing);
  });

  testWidgets('a plot forgets a series that stopped', (tester) async {
    final real = RosTimeSeries.clock;
    addTearDown(() => RosTimeSeries.clock = real);
    var time = 0.0;
    RosTimeSeries.clock = () => time;
    final series = RosTimeSeries('speed')
      ..add(1)
      ..add(double.nan);
    await pump(tester, RosLivePlot(series: [series], title: 'Speed'));
    expect(series.latest, 1);
    expect(tester.takeException(), isNull);
    time = 31;
    await tester.pump(const Duration(milliseconds: 100));
    expect(series.latest, isNull);
  });

  testWidgets('the timeline scrubs back, and one tap returns to live',
      (tester) async {
    var now = DateTime(2026);
    final scene = VizScene(
      client,
      displays: [
        PathDisplay()
          ..topic = '/plan'
          ..type = 'nav_msgs/msg/Path',
      ],
      clock: () => now,
    );
    addTearDown(scene.dispose);
    await pump(tester, RosVizView(scene: scene));
    await tester.pump();
    expect(find.byType(Slider), findsNothing);
    for (var i = 0; i < 20; i++) {
      transport.publish('/plan', {'poses': <Object?>[]});
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await tester.pump();
    expect(scene.viewTime, isNotNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('The past: '), findsOneWidget);

    // Dragged to its right end, the timeline is live again too.
    now = now.add(const Duration(milliseconds: 300));
    transport.publish('/plan', {'poses': <Object?>[]});
    await tester.pump();
    tester
        .widget<Slider>(find.byType(Slider))
        .onChanged!(tester.widget<Slider>(find.byType(Slider)).max);
    expect(scene.viewTime, isNull);
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await tester.pump();
    expect(scene.viewTime, isNotNull);

    await tester.tap(find.text('Live'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(scene.viewTime, isNull);
    expect(find.textContaining('The past: '), findsNothing);
  });
}

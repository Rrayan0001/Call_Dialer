import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_dialer/app/app.dart';
import 'package:halo_dialer/core/models.dart';
import 'package:halo_dialer/platform/halo_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.halodialer.app/bridge'),
          (call) async => switch (call.method) {
            'getCapabilities' => {
              'roleAvailable': true,
              'roleHeld': true,
              'hasReadCallLog': true,
            },
            'queryCallLog' || 'getFavorites' || 'queryContacts' => [],
            'saveSetting' => true,
            _ => null,
          },
        );
  });
  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(740, 360),
  ]) {
    testWidgets('Call and delete stay reachable at $size without contacts', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            capabilitiesProvider.overrideWith(
              (ref) async => const DeviceCapabilities(
                apiLevel: 36,
                roleAvailable: true,
                roleHeld: true,
              ),
            ),
          ],
          child: const HaloApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keypad'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('0'));
      await tester.pump();
      await tester.tap(find.text('3'));
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, '+3');
      expect(find.byIcon(Icons.call_rounded).hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byIcon(Icons.call_rounded)).dy,
        lessThan(tester.getTopLeft(find.byIcon(Icons.dialpad)).dy),
      );
      await tester.longPress(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(field.controller!.text, isEmpty);
      expect(find.byTooltip('Paste number'), findsOneWidget);
    });
  }
  testWidgets(
    'Unified calls, Classic layout and dial buffer survive switching tabs',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            capabilitiesProvider.overrideWith(
              (ref) async => const DeviceCapabilities(
                apiLevel: 36,
                roleAvailable: true,
                roleHeld: true,
                hasCallPhone: true,
              ),
            ),
          ],
          child: const HaloApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byTooltip('Search'), findsOneWidget);
      await tester.tap(find.text('Keypad'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(GestureDetector, '2'), findsWidgets);
      expect(find.byIcon(Icons.dialpad), findsWidgets);

      await tester.tap(find.text('2').first);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('5').first);
      await tester.pump(const Duration(milliseconds: 100));

      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.controller?.text, '25');
      await tester.tap(find.text('Calls').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Layout and filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Classic'));
      await tester.pumpAndSettle();
      expect(find.text('Voicemail'), findsOneWidget);
      expect(find.byTooltip('Search'), findsNothing);
      await tester.tap(find.text('Keypad'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '25',
      );
    },
  );

  testWidgets('onboarding gate shows when dialer role is not held', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          capabilitiesProvider.overrideWith(
            (ref) async => const DeviceCapabilities(
              apiLevel: 36,
              roleAvailable: true,
              roleHeld: false,
            ),
          ),
        ],
        child: const HaloApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Halo Dialer'), findsOneWidget);
    expect(
      find.textContaining('default phone app', findRichText: false),
      findsWidgets,
    );
    await tester.scrollUntilVisible(find.text('Continue in preview mode'), 200);
    expect(find.text('Continue in preview mode'), findsOneWidget);
  });
}

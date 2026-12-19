import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:halo_dialer/app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Device integration smoke test. Run on a physical phone/emulator with:
///   flutter test integration_test
/// Cellular actions (real place/answer) must only be exercised manually with
/// consenting participants — never automated against live numbers here.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app boots to dialer or onboarding without crashing', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: HaloApp()));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(HaloApp), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/app/app.dart';

void main() {
  testWidgets('home displays the five public vehicle models', (tester) async {
    await tester.pumpWidget(const AndalousApp());

    expect(find.text('Dacia Logan'), findsOneWidget);
    expect(find.text('Dacia Sandero'), findsOneWidget);
    expect(find.text('Peugeot 208'), findsOneWidget);
    expect(find.text('Renault Clio 5'), findsOneWidget);
    expect(find.text('MG ZS'), findsOneWidget);
    expect(find.text('Economy'), findsNothing);
    expect(find.text('SUV'), findsNothing);
  });
}

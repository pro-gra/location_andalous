import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/app/app.dart';

void main() {
  testWidgets('home keeps fleet hidden until a date search', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const AndalousApp());

    expect(find.text('Dacia Logan'), findsNothing);
    expect(find.text('Dacia Sandero'), findsNothing);
    expect(find.text('Peugeot 208'), findsNothing);
    expect(find.text('Renault Clio 5'), findsNothing);
    expect(find.text('MG ZS'), findsNothing);
    expect(find.text('Economy'), findsNothing);
    expect(find.text('SUV'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('COMMENT ÇA MARCHE'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('COMMENT ÇA MARCHE'), findsOneWidget);
    expect(find.text('DÉPART'), findsOneWidget);
    expect(find.text('RETOUR'), findsOneWidget);
  });
}

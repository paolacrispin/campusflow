import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/main.dart';

void main() {
  testWidgets('se muestra el estado de scaffold y navegación', (tester) async {
    await tester.pumpWidget(const StudentPlannerApp());
    expect(find.text('DABE · Student Planner'), findsOneWidget);
    expect(find.text('ESQUELETO · No es el MVP funcional'), findsOneWidget);
  });
}

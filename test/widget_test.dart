import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_manager/main.dart';

void main() {
  testWidgets('يعرض التطبيق شاشة تسجيل الدخول', (WidgetTester tester) async {
    await tester.pumpWidget(const ClinicApp());
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('نظام إدارة العيادة'), findsOneWidget);
  });
}

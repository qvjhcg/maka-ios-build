import 'package:flutter_test/flutter_test.dart';
import 'package:maka_rebuild/main.dart';

void main() {
  testWidgets('app builds', (tester) async {
    await tester.pumpWidget(const MakaApp());
    expect(find.textContaining('玛卡之声'), findsWidgets);
  });
}

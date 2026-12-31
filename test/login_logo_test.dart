import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/screen/auth/login_screen.dart';

void main() {
  testWidgets('로그인 화면에 온하루 심볼 이미지를 보여준다', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      final logo = find.bySemanticsLabel('온하루');
      expect(logo, findsOneWidget);
      // pubspec 에 등록되지 않은 이미지면 여기서 예외가 난다.
      final image = tester.widget<Image>(find.byType(Image)).image;
      await precacheImage(image, tester.element(find.byType(Image)));
    });
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/auth/model/auth_model.dart';
import 'package:cooli/features/auth/repo/auth_repo.dart';
import 'package:cooli/features/auth/view/otp_verification_view.dart';
import 'package:cooli/features/auth/view_model/auth_view_model.dart';

class _FakeAuthRepo extends AuthRepo {
  @override
  Future<LoginResponse> login({
    required String phoneNumber,
    required String otp,
    String? fcmToken,
  }) async {
    return const LoginResponse(
      message: 'Invalid or expired OTP',
      success: false,
    );
  }
}

void main() {
  testWidgets('OtpVerificationView supports continuous backspace across all boxes',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthViewModel(repo: _FakeAuthRepo()),
        child: const MaterialApp(
          home: OtpVerificationView(phoneNumber: '+919876543210'),
        ),
      ),
    );
    await tester.pump();

    final fieldFinder = find.byType(TextField);
    expect(fieldFinder, findsOneWidget);

    await tester.enterText(fieldFinder, '1234');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    Finder boxDigit(String d) => find.byWidgetPredicate(
          (w) => w is Text && w.data == d,
        );

    expect(boxDigit('1'), findsOneWidget);
    expect(boxDigit('2'), findsOneWidget);
    expect(boxDigit('3'), findsOneWidget);
    expect(boxDigit('4'), findsOneWidget);

    // Deleting step by step removes digits 4 -> 3 -> 2 -> 1 without changing focus box
    await tester.enterText(fieldFinder, '123');
    await tester.pump();
    expect(boxDigit('4'), findsNothing);
    expect(boxDigit('3'), findsOneWidget);

    await tester.enterText(fieldFinder, '12');
    await tester.pump();
    expect(boxDigit('3'), findsNothing);
    expect(boxDigit('2'), findsOneWidget);

    await tester.enterText(fieldFinder, '1');
    await tester.pump();
    expect(boxDigit('2'), findsNothing);
    expect(boxDigit('1'), findsOneWidget);

    await tester.enterText(fieldFinder, '');
    await tester.pump();
    expect(boxDigit('1'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  });
}

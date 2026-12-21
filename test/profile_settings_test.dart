import 'package:cooli/features/address/model/address_model.dart';
import 'package:cooli/features/address/repo/address_repo.dart';
import 'package:cooli/features/address/view_model/address_view_model.dart';
import 'package:cooli/features/auth/model/auth_model.dart';
import 'package:cooli/features/profile/repo/profile_repo.dart';
import 'package:cooli/features/profile/view/edit_profile_view.dart';
import 'package:cooli/features/profile/view/profile_view.dart';
import 'package:cooli/features/profile/view/settings_view.dart';
import 'package:cooli/features/profile/view_model/profile_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _FakeProfileRepo extends ProfileRepo {
  UserModel? storedUser = const UserModel(
    id: '1',
    fullName: 'Alice Johnson',
    email: 'alice@example.com',
    phoneNumber: '+91 9876543210',
    address: '123 Main Street',
  );

  bool deletedCalled = false;
  String? lastUpdatedEmail;
  String? lastUpdatedName;
  String? lastUpdatedPhone;
  String? lastUpdatedAddress;

  @override
  Future<UserModel?> fetchUserProfile({int userId = 1}) async {
    return storedUser;
  }

  @override
  Future<bool> updateProfile({
    required String fullName,
    required String email,
    required String phoneNumber,
    String? address,
    String? profilePhoto,
  }) async {
    lastUpdatedName = fullName;
    lastUpdatedEmail = email;
    lastUpdatedPhone = phoneNumber;
    lastUpdatedAddress = address;
    storedUser = storedUser?.copyWith(email: email);
    return true;
  }

  @override
  Future<bool> deleteAccount() async {
    deletedCalled = true;
    storedUser = null;
    return true;
  }
}

class _FakeAddressRepo extends AddressRepo {
  @override
  Future<List<AddressModel>> fetchAddresses({int? userId}) async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'key_user_id': '1',
      'key_user_name': 'Alice Johnson',
      'key_email': 'alice@example.com',
      'key_user_mobile': '+91 9876543210',
      'key_user_address': '123 Main Street',
    });
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Widget buildTestApp({
    required Widget home,
    required _FakeProfileRepo profileRepo,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ProfileViewModel(repo: profileRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => AddressViewModel(repo: _FakeAddressRepo()),
        ),
      ],
      child: MaterialApp(
        home: home,
        routes: {
          EditProfileView.routeName: (_) => const EditProfileView(),
          SettingsView.routeName: (_) => const SettingsView(),
          '/login': (_) => const Scaffold(body: Text('Login Screen')),
        },
      ),
    );
  }

  testWidgets('ProfileView moves Edit Profile under Settings', (tester) async {
    final repo = _FakeProfileRepo();
    await tester.pumpWidget(
      buildTestApp(home: const ProfileView(), profileRepo: repo),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit Profile'), findsNothing);
    expect(find.byTooltip('Edit Profile'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Settings'), 200);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsView), findsOneWidget);
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);
  });

  testWidgets('SettingsView opens About sheet and Delete Account dialog',
      (tester) async {
    final repo = _FakeProfileRepo();
    await tester.pumpWidget(
      buildTestApp(home: const SettingsView(), profileRepo: repo),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('Version 1.0.0'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('permanently delete your Cooli account'),
      findsOneWidget,
    );

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(repo.deletedCalled, isTrue);
    expect(find.text('Login Screen'), findsOneWidget);
  });

  testWidgets('EditProfileView allows editing email and profile photo',
      (tester) async {
    final repo = _FakeProfileRepo();
    await tester.pumpWidget(
      buildTestApp(home: const EditProfileView(), profileRepo: repo),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);
    expect(find.text('Add Photo'), findsOneWidget);

    final textFields =
        tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(textFields.length, 3);

    // Full Name and Mobile Number are non-editable; Email is editable
    expect(textFields[0].readOnly, isTrue);
    expect(textFields[0].enabled, isFalse);
    expect(textFields[1].readOnly, isTrue);
    expect(textFields[1].enabled, isFalse);
    expect(textFields[2].readOnly, isFalse);
    expect(textFields[2].enabled, isTrue);

    await tester.enterText(
      find.byWidget(textFields[2]),
      'newalice@example.com',
    );
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(repo.lastUpdatedEmail, 'newalice@example.com');
    expect(repo.lastUpdatedName, 'Alice Johnson');
    expect(repo.lastUpdatedPhone, '+91 9876543210');
    expect(repo.lastUpdatedAddress, '123 Main Street');
  });
}

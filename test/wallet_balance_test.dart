import 'package:cooli/features/wallet/repo/wallet_repo.dart';
import 'package:cooli/features/wallet/view/wallet_view.dart';
import 'package:cooli/features/wallet/view_model/wallet_view_model.dart';
import 'package:cooli/utils/sp_keys.dart' as sp_keys;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      sp_keys.keyUserId: '73',
      sp_keys.keyUserName: 'Test User',
    });
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('WalletRepo returns exact 0.00 API balance without falling back to user 1',
      () async {
    final requestedPaths = <String>[];
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      requestedPaths.add(options.uri.toString());
      if (options.uri.path.endsWith('/wallet/')) {
        expect(options.uri.queryParameters['user_id'], '73');
        return ResponseBody.fromString(
          '{"id":16,"user":73,"balance":0.00,"is_active":true,"created_at":"2026-12-04T04:33:22.072232Z","updated_at":"2026-12-04T04:33:22.072684Z"}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString('[]', 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
    });

    final repo = WalletRepo(dio: dio);
    final wallet = await repo.fetchWalletBalance();

    expect(wallet.balance, 0.0);
    expect(wallet.userId, 73);
    expect(requestedPaths.length, 1);
  });

  test('WalletRepo returns exact non-zero API balance and 0.0 on offline miss',
      () async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      return ResponseBody.fromString(
        '{"id":16,"user":73,"balance":"245.50","is_active":true}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = WalletRepo(dio: dio);
    final wallet = await repo.fetchWalletBalance();
    expect(wallet.balance, 245.50);

    // Offline with no cache for user 74 should return 0.0, not 5000.0
    final offlineDio = Dio();
    offlineDio.httpClientAdapter = _StubAdapter((options) async {
      throw DioException(requestOptions: options);
    });
    final offlineRepo = WalletRepo(dio: offlineDio);
    final offlineWallet = await offlineRepo.fetchWalletBalance(userId: 74);
    expect(offlineWallet.balance, 0.0);
  });

  testWidgets('WalletView displays exact ₹ 0.00 balance from API',
      (tester) async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/wallet/')) {
        return ResponseBody.fromString(
          '{"id":16,"user":73,"balance":0.00,"is_active":true}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString('[]', 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
    });

    final repo = WalletRepo(dio: dio);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => WalletViewModel(repo: repo),
        child: const MaterialApp(home: WalletView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹ 0.00'), findsOneWidget);
  });
}

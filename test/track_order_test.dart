import 'package:cooli/features/ecommerce/model/cart_model.dart';
import 'package:cooli/features/ecommerce/model/order_model.dart';
import 'package:cooli/features/ecommerce/model/product_model.dart';
import 'package:cooli/features/ecommerce/repo/ecommerce_repo.dart';
import 'package:cooli/features/ecommerce/view/my_orders_view.dart';
import 'package:cooli/features/ecommerce/view/track_order_view.dart';
import 'package:cooli/features/ecommerce/view_model/ecommerce_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEcommerceRepo extends EcommerceRepo {
  final List<OrderModel> orders;

  _FakeEcommerceRepo(this.orders);

  @override
  Future<List<CategoryModel>> fetchCategories() async => [];

  @override
  Future<List<ProductModel>> fetchProducts({int? categoryId}) async => [];

  @override
  Future<CartResponseModel?> fetchCart({int? userId}) async => null;

  @override
  Future<List<OrderModel>> fetchOrders({int? userId}) async => orders;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final sampleOrders = [
    OrderModel(
      numericId: 101,
      orderId: 'ORD-2026-999',
      status: 'pending',
      paymentStatus: 'paid',
      subtotal: 1200,
      deliveryCharge: 100,
      totalAmount: 1300,
      items: const [
        OrderItemModel(
          id: 1,
          order: 101,
          productName: 'Cement Bag',
          unitPrice: 400,
          quantity: 3,
          totalPrice: 1200,
        ),
      ],
      createdAt: DateTime(2026, 12, 19, 10, 30),
    ),
  ];

  testWidgets('MyOrdersView Track Order button opens TrackOrderView for order',
      (tester) async {
    final vm = EcommerceViewModel(repo: _FakeEcommerceRepo(sampleOrders));

    await tester.pumpWidget(
      ChangeNotifierProvider<EcommerceViewModel>.value(
        value: vm,
        child: const MaterialApp(
          home: MyOrdersView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ORD-2026-999'), findsOneWidget);
    final trackBtn = find.text('Track Order');
    expect(trackBtn, findsOneWidget);

    await tester.tap(trackBtn);
    await tester.pumpAndSettle();

    expect(find.byType(TrackOrderView), findsOneWidget);
    expect(find.text('Order #ORD-2026-999'), findsOneWidget);
    expect(find.text('Order Placed'), findsOneWidget);
    expect(find.text('Payment Confirmed'), findsOneWidget);
    expect(find.text('Processing Order'), findsOneWidget);
    expect(find.text('Out for Delivery'), findsOneWidget);
    expect(find.text('Estimated Delivery'), findsOneWidget);
  });

  testWidgets('MyOrdersView order details sheet Track Order opens TrackOrderView',
      (tester) async {
    final vm = EcommerceViewModel(repo: _FakeEcommerceRepo(sampleOrders));

    await tester.pumpWidget(
      ChangeNotifierProvider<EcommerceViewModel>.value(
        value: vm,
        child: const MaterialApp(
          home: MyOrdersView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();

    // Tap the Track Order button inside the bottom sheet (last one in tree)
    await tester.tap(find.text('Track Order').last);
    await tester.pumpAndSettle();

    expect(find.byType(TrackOrderView), findsOneWidget);
    expect(find.text('Order #ORD-2026-999'), findsOneWidget);
  });
}

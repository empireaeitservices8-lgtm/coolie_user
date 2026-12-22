import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/ecommerce/model/order_model.dart';
import 'package:cooli/features/ecommerce/view_model/ecommerce_view_model.dart';
import 'package:cooli/utils/cooli_theme.dart';

class TrackOrderView extends StatefulWidget {
  static const String routeName = '/track-order';

  final OrderModel? order;

  const TrackOrderView({super.key, this.order});

  @override
  State<TrackOrderView> createState() => _TrackOrderViewState();
}

class _TrackOrderViewState extends State<TrackOrderView> {
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<EcommerceViewModel>().fetchUserOrders(silent: true);
    });
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      context.read<EcommerceViewModel>().fetchUserOrders(silent: true);
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshOrder() async {
    await context.read<EcommerceViewModel>().fetchUserOrders(silent: true);
  }

  OrderModel? _resolveOrder(BuildContext context) {
    final vm = context.watch<EcommerceViewModel>();
    final routeArg = ModalRoute.of(context)?.settings.arguments;
    final baseOrder = widget.order ??
        (routeArg is OrderModel ? routeArg : null) ??
        vm.currentOrder ??
        (vm.orders.isNotEmpty ? vm.orders.first : null);

    if (baseOrder == null) return null;

    if (vm.orders.isNotEmpty) {
      for (final latest in vm.orders) {
        if (baseOrder.numericId != null &&
            latest.numericId == baseOrder.numericId) {
          return latest;
        }
        if (latest.orderId == baseOrder.orderId) {
          return latest;
        }
      }
    }
    return baseOrder;
  }

  @override
  Widget build(BuildContext context) {
    final order = _resolveOrder(context);
    final orderSubtitle = order == null
        ? 'Loading order...'
        : order.orderId.startsWith('#') || order.orderId.startsWith('Order')
            ? order.orderId
            : 'Order #${order.orderId}';

    return Scaffold(
      backgroundColor: CooliColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: CooliColors.textDark, size: 20),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Column(
          children: [
            const Text(
              'Track Order',
              style: TextStyle(
                color: CooliColors.textDark,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              orderSubtitle,
              style: const TextStyle(
                color: CooliColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded,
                color: CooliColors.textDark, size: 22),
            onPressed: _refreshOrder,
          ),
        ],
      ),
      body: order == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refreshOrder,
              color: CooliColors.primary,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: CooliShadows.card,
                          border: Border.all(color: CooliColors.border),
                        ),
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: order.steps.length,
                          itemBuilder: (context, index) {
                            final step = order.steps[index];
                            final isLast = index == order.steps.length - 1;
                            final isConnectorCompleted = !isLast &&
                                step.isCompleted &&
                                order.steps[index + 1].isCompleted;

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Column(
                                  children: [
                                    Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: step.isCompleted
                                            ? CooliColors.success
                                            : step.isCurrent
                                                ? CooliColors.primary
                                                : CooliColors.surfaceAlt,
                                        border: Border.all(
                                          color: step.isCompleted
                                              ? CooliColors.success
                                              : step.isCurrent
                                                  ? CooliColors.primary
                                                  : CooliColors.border,
                                          width: 2,
                                        ),
                                      ),
                                      child: Center(
                                        child: step.isCompleted
                                            ? const Icon(Icons.check,
                                                size: 14, color: Colors.white)
                                            : null,
                                      ),
                                    ),
                                    if (!isLast)
                                      Container(
                                        width: 2,
                                        height: 50,
                                        color: isConnectorCompleted
                                            ? CooliColors.success
                                            : CooliColors.border,
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        step.title,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: step.isCompleted ||
                                                  step.isCurrent
                                              ? CooliColors.textDark
                                              : CooliColors.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        step.time,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: CooliColors.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 28),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Estimated Delivery Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: CooliShadows.card,
                        border: Border.all(color: CooliColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: CooliColors.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.access_time_filled_rounded,
                              color: CooliColors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Estimated Delivery',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: CooliColors.textMuted,
                                ),
                              ),
                              Text(
                                order.estimatedDelivery,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: CooliColors.textDark,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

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
  bool _didInit = false;
  String? _targetOrderId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      final vm = context.read<EcommerceViewModel>();
      final order = _extractBaseOrder(vm);
      final routeArg = ModalRoute.of(context)?.settings.arguments;
      final argOrderId = routeArg is String && routeArg.trim().isNotEmpty
          ? routeArg.trim()
          : null;
      _targetOrderId = argOrderId ?? _resolveOrderId(order);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _refreshOrder(silent: false);
      });

      _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!mounted) return;
        _refreshOrder(silent: true);
      });
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  OrderModel? _extractBaseOrder(EcommerceViewModel vm) {
    final routeArg = ModalRoute.of(context)?.settings.arguments;
    return widget.order ??
        (routeArg is OrderModel ? routeArg : null) ??
        vm.currentOrder ??
        (vm.orders.isNotEmpty ? vm.orders.first : null);
  }

  String? _resolveOrderId(OrderModel? order) {
    if (order == null) return null;
    final idStr = order.orderId.trim();
    if (idStr.isNotEmpty) return idStr;
    return order.numericId?.toString();
  }

  Future<void> _refreshOrder({bool silent = false}) async {
    final vm = context.read<EcommerceViewModel>();
    final orderId = _targetOrderId ?? _resolveOrderId(_extractBaseOrder(vm));
    if (orderId == null || orderId.isEmpty) return;
    _targetOrderId = orderId;
    await vm.trackOrder(orderId: orderId, silent: silent);
  }

  OrderTrackingModel? _resolveTracking(
    EcommerceViewModel vm,
    OrderModel? baseOrder,
  ) {
    final tracked = vm.trackedOrder;
    if (tracked == null) return null;
    final targetId = _targetOrderId ?? _resolveOrderId(baseOrder);
    if (targetId != null && tracked.orderId == targetId) {
      return tracked;
    }
    if (baseOrder?.numericId != null && tracked.id == baseOrder!.numericId) {
      return tracked;
    }
    return null;
  }

  String _formatOrderLabel(String rawId) {
    if (rawId.startsWith('#') || rawId.startsWith('Order')) {
      return rawId;
    }
    return 'Order #$rawId';
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EcommerceViewModel>();
    final order = _extractBaseOrder(vm);
    final tracking = _resolveTracking(vm, order);
    final isLoading = vm.isLoadingTracking;

    final displayOrderId = (tracking != null && tracking.orderId.isNotEmpty)
        ? tracking.orderId
        : (order?.orderId ?? _targetOrderId ?? '');
    final orderSubtitle = displayOrderId.isEmpty
        ? 'Loading order...'
        : _formatOrderLabel(displayOrderId);

    final steps = (tracking != null && tracking.statusHistory.isNotEmpty)
        ? tracking.toTimelineSteps()
        : (order?.steps ?? const <OrderTimelineStep>[]);
    final estimatedDelivery = tracking != null
        ? tracking.formattedEstimatedDelivery
        : (order?.estimatedDelivery ?? '1-2 Days');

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
              style: CooliTextStyles.pageTitle,
            ),
            // Text(
            //   orderSubtitle,
            //   style: const TextStyle(
            //     color: CooliColors.textMuted,
            //     fontSize: 12,
            //     fontWeight: FontWeight.w500,
            //   ),
            // ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CooliColors.primary,
                    ),
                  )
                : const Icon(Icons.refresh_rounded,
                    color: CooliColors.textDark, size: 22),
            onPressed: () => _refreshOrder(silent: false),
          ),
        ],
      ),
      body: (steps.isEmpty && isLoading) || (order == null && tracking == null)
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _refreshOrder(silent: false),
              color: CooliColors.primary,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    // if (tracking != null &&
                    //     (tracking.statusDisplay.isNotEmpty ||
                    //         tracking.paymentStatusDisplay.isNotEmpty))
                    //   Padding(
                    //     padding: const EdgeInsets.only(bottom: 12.0),
                    //     child: Align(
                    //       alignment: Alignment.centerLeft,
                    //       child: Wrap(
                    //         spacing: 8,
                    //         runSpacing: 8,
                    //         children: [
                    //           if (tracking.statusDisplay.isNotEmpty)
                    //             Container(
                    //               padding: const EdgeInsets.symmetric(
                    //                   horizontal: 12, vertical: 6),
                    //               decoration: BoxDecoration(
                    //                 color: CooliColors.primarySoft,
                    //                 borderRadius: BorderRadius.circular(20),
                    //               ),
                    //               child: Text(
                    //                 'Status: ${tracking.statusDisplay}',
                    //                 style: const TextStyle(
                    //                   fontSize: 12,
                    //                   fontWeight: FontWeight.w700,
                    //                   color: CooliColors.primary,
                    //                 ),
                    //               ),
                    //             ),
                    //           if (tracking.paymentStatusDisplay.isNotEmpty)
                    //             Container(
                    //               padding: const EdgeInsets.symmetric(
                    //                   horizontal: 12, vertical: 6),
                    //               decoration: BoxDecoration(
                    //                 color: tracking.paymentStatus == 'paid'
                    //                     ? CooliColors.success
                    //                         .withValues(alpha: 0.12)
                    //                     : CooliColors.surfaceAlt,
                    //                 borderRadius: BorderRadius.circular(20),
                    //               ),
                    //               child: Text(
                    //                 'Payment: ${tracking.paymentStatusDisplay}',
                    //                 style: TextStyle(
                    //                   fontSize: 12,
                    //                   fontWeight: FontWeight.w700,
                    //                   color: tracking.paymentStatus == 'paid'
                    //                       ? CooliColors.success
                    //                       : CooliColors.textMuted,
                    //                 ),
                    //               ),
                    //             ),
                    //         ],
                    //       ),
                    //     ),
                    //   ),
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
                          itemCount: steps.length,
                          itemBuilder: (context, index) {
                            final step = steps[index];
                            final isLast = index == steps.length - 1;
                            final isConnectorCompleted = !isLast &&
                                step.isCompleted &&
                                steps[index + 1].isCompleted;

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
                                          color:
                                              step.isCompleted || step.isCurrent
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
                    // Container(
                    //   padding: const EdgeInsets.all(16),
                    //   decoration: BoxDecoration(
                    //     color: Colors.white,
                    //     borderRadius: BorderRadius.circular(16),
                    //     boxShadow: CooliShadows.card,
                    //     border: Border.all(color: CooliColors.border),
                    //   ),
                    //   child: Row(
                    //     children: [
                    //       Container(
                    //         padding: const EdgeInsets.all(10),
                    //         decoration: BoxDecoration(
                    //           color: CooliColors.primarySoft,
                    //           borderRadius: BorderRadius.circular(12),
                    //         ),
                    //         child: const Icon(
                    //           Icons.access_time_filled_rounded,
                    //           color: CooliColors.primary,
                    //           size: 22,
                    //         ),
                    //       ),
                    //       const SizedBox(width: 14),
                    //       // Expanded(
                    //       //   child: Column(
                    //       //     crossAxisAlignment: CrossAxisAlignment.start,
                    //       //     children: [
                    //       //       const Text(
                    //       //         'Estimated Delivery',
                    //       //         style: TextStyle(
                    //       //           fontSize: 12,
                    //       //           color: CooliColors.textMuted,
                    //       //         ),
                    //       //       ),
                    //       //       Text(
                    //       //         estimatedDelivery,
                    //       //         style: const TextStyle(
                    //       //           fontSize: 15,
                    //       //           fontWeight: FontWeight.w700,
                    //       //           color: CooliColors.textDark,
                    //       //         ),
                    //       //       ),
                    //       //     ],
                    //       //   ),
                    //       // ),
                    //     ],
                    //   ),
                    // ),
                  ],
                ),
              ),
            ),
    );
  }
}

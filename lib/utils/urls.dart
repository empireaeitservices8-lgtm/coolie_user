import 'package:cooli/helpers/url_helpers.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

String urlBase = UrlHelpers.baseURL;

String get googleMapsApiKey => dotenv.env['GOOGLE_MAPS_API_KEY'] ?? '';

// Authentication Endpoints
String urlRegister = "${urlBase}auth/register/";
//String urlSendOtp = "${urlBase}auth/send-otp/";
String urlLogin = "${urlBase}auth/login/";
String urlSendLoginOtp = "${urlBase}auth/send-login-otp/";
//String urlVerifyOtp = "${urlBase}auth/verify-otp/";

String urlProfile = "${urlBase}profile/";

// Home Screen Data
String urlHomeScreen = "${urlBase}home/";

// Ride Booking (Folder 04 - Ride Booking Flow)
String urlRideVehicleTypes = "${urlBase}ride/vehicle-types/";
String urlRideCalculateFare = "${urlBase}ride/calculate-fare/";
String urlRideBookings = "${urlBase}ride/bookings/";
String urlRideBookingsList = "${urlBase}ride/bookings/list/";
String urlRideStatus(int bookingId) => "${urlBase}rides/$bookingId/status/";
String urlRideHistory = "${urlBase}ride/history/";
String urlRideBookingCancel(int bookId) =>
    "${urlBase}ride/bookings/$bookId/cancel/";
String urlRatings = "${urlBase}ratings/";

// Rentals
String urlRentalOptions = "${urlBase}rentals/options/";
String urlRentalCalculateFare = "${urlBase}rentals/calculate-fare/";
String urlRentalBookings = "${urlBase}rentals/bookings/";
String urlRentalBookingsList = "${urlBase}rentals/bookings/list/";
String urlRentalBookingDetail(int bookingId) =>
    "${urlBase}rentals/bookings/$bookingId/";
String urlRentalCancel(int bookingId) => "${urlBase}rides/$bookingId/cancel/";

// Goods Booking (Porter Model)
String urlGoodsVehicleTypes = "${urlBase}goods/vehicle-types/";
String urlGoodsCalculateFare = "${urlBase}goods/calculate-fare/";
String urlGoodsBookings = "${urlBase}goods/bookings/";
String urlGoodsBookingsList = "${urlBase}goods/bookings/list/";
String urlGoodsCancel(int bookingId) =>
    "${urlBase}goods/bookings/$bookingId/cancel/";

// Transport (BlackBuck Model)
String urlTransportLoads =
    "https://coolie.pythonanywhere.com/api/transport/loads/";
String urlTransportLoadsList = "${urlBase}transport/loads/list/";
String urlTransportLoadsListByLocation =
    "${urlBase}transport/loads/list-by-location/";
String urlTransportLoadsListByTruckType =
    "${urlBase}transport/loads/list-by-truck-type/";
String urlTransportBids = "${urlBase}transport/bids/";
String urlTransportBidsList = "${urlBase}transport/bids/list/";
String urlTransportBookings = "${urlBase}transport/bookings/";
String urlTransportBookingsList = "${urlBase}transport/bookings/list/";
String urlTransportConsignmentWorkflow(String loadId) =>
    "${urlBase}transport/consignments/$loadId/workflow/";
String urlVehicleTypesByService = "${urlBase}vehicle-types/by-service/";

// E-Commerce
String urlCategories = "${urlBase}categories/";
String urlProducts = "${urlBase}products/";
String urlCart = "${urlBase}cart/";
String urlCartAdd = "${urlBase}cart/add/";
String urlCartUpdate = "${urlBase}cart/update/";
String urlCartUpdateItem(int itemId) => "${urlBase}cart/update/$itemId/";
String urlCartRemoveItem(int itemId) => "${urlBase}cart/remove/$itemId/";
String urlOrders = "${urlBase}orders/";
String urlOrdersList = "${urlBase}orders/list/";
String urlOrdersTrack = "${urlBase}orders/track";
String trackItem(int orderId) =>
    "${urlBase}api/orders/summary?order_id={$orderId}}";

// Address & Payment & Wallet
String urlAddresses = "${urlBase}addresses/";
String urlPayments = "${urlBase}payments/";
String urlPaymentsList = "${urlBase}payments/list/";
String urlWallet = "${urlBase}wallet/";
String urlWalletAddFunds = "${urlBase}wallet/add-funds/";
String urlWalletTransactions = "${urlBase}wallet/transactions/";
// String urlNotifications = "${urlBase}notifications/";
// String urlSaveFcmToken = "${urlBase}notifications/fcm-token/";
String urlSupportTickets = "${urlBase}support/tickets/";

//Register (Legacy / Fallback)
String urlRegistrationRequestOTP = "${urlBase}register/request-otp";
String urlRegistrationVerifyOTP = "${urlBase}register/verify-otp";
String urlRegistration = "${urlBase}register/store";

String urlLoginGenerateOrganization = "${urlBase}owner/mobile/login";
String urlLoginVerify = "${urlBase}owner/mobile/login/verify";
String urlGetDeviceUserCount = '${urlBase}owner/home/device-user-count';
String urlGetLicenseSummary = '${urlBase}owner/home/license-summary';
String urlGetDeviceList = '${urlBase}owner/device/list';
String urlGetDeviceGroupList = '${urlBase}owner/device-group/list';
String urlGetAddDeviceInDeviceGroup = '${urlBase}owner/device-group/add-device';
String urlGetAddDeviceGroup = '${urlBase}owner/device-group/add';
String urlGetDeviceGroupChangeName = '${urlBase}owner/device-group/change-name';
String urlGetDeviceGroupDeviceList = '${urlBase}owner/device-group/device-list';

String urlAddNewBTDevice = '${urlBase}owner/device/add';
String urlGetDeviceTypeList = '${urlBase}owner/device-type';
String urlGetRemoveDevice = '${urlBase}owner/device/remove';
String urlRemoveUserFromDeviceSharedList =
    '${urlBase}owner/device/device-key-revoke';
String urlGetUserDeleteDevice = '${urlBase}owner/user/delete-device';
String urlTransferDeviceKey = '${urlBase}owner/device/transfer-key/user';
String urlDeleteUserGroup = '${urlBase}owner/user-group/delete';
String urlAddUser = '${urlBase}owner/user/add';
String urlgetUserList = '${urlBase}owner/user/list';
String urlRemoveDeviceGroup = '${urlBase}owner/device-group/delete';
String urlAdminEnableBiometric = '${urlBase}owner/config/biometric-login/store';

import '../constants/configuration.dart';
import 'env.dart';

class AppConstant {
  static String get Stripe_prod => Env.get('STRIPE_PUBLISHABLE_KEY');

  static String get baseURL => 'https://api-dev.risksphere.ai';

  static String get baseURL3 => 'https://qa-new.risksphere.ai';

  static String get baseURL1 => 'https://api-dev.risksphere.ai';

  static String get baseURL2 => 'https://api-dev.risksphere.ai';
  static String get chatbotBaseURL => baseURL.contains('api-dev')
      ? 'https://us-central1-risksphere-dev.cloudfunctions.net'
      : 'https://us-central1-${Configuration.projectId}.cloudfunctions.net';
  static String get CORPORATE_MANAGEMENT_URL => '$baseURL/companies';


  static String get PAYMNET_GATEWAY_URL => '$baseURL/pricing/payment_session';

  static String get PAYMNET_DETAILS_URL => '$baseURL/pricing/session_status';

  static String get RECOMMENDATION_ENGINE_V3 => '$baseURL/';

  static String get RECOMMENDATION_ENGINE =>
      '$baseURL/recommendation_engine/confirm_sync';
  static String VENDOR_DATA_COMPARISON =
      '$baseURL/recommendation_engine/vendor_data_comparison';
  static String UNLINK_PARAMETER =
      '$baseURL/vendor_management/unlink_parameter';

  static String get CORPORATE_MANAGEMENT_URL_NEW =>
      '$baseURL/user_management_new/companies_list';

  static String get DELETE_LOCATION_IMAGE =>
      '$baseURL/data_categories/locationparameter/';

  static String get DELETE_SOV_IMAGE =>
      '$baseURL/data_categories/sovparameter/';

  static String get DELETE_CAMPUS_IMAGE =>
      '$baseURL/data_categories/campusparameter/';

  static String get DELETE_DATA_IMAGE =>
      '$baseURL/data_categories/dataparameter/';

  static String get SWITCH_INDIVIDUAL_URL =>
      '$baseURL/user_management_new/last_updated_role';

  static String get CREATE_CORPORATE_URL => '$baseURL/new_user_create';

  static String get Fetch_purchase_chatbot =>
      '$baseURL/chat_with_agent/purchase';

  static String get Fetch_purchase => '$baseURL/chat_with_agent';

  static String get UPDATE_CORPORATE_URL => '$baseURL/companies';

  static String get UPDATE_CORPORATE_URL_NEW => '$baseURL/companies';

  static String get UPLOAD_FILE => '$baseURL/upload_file';

  static String get GET_CORPORATE_ROLES =>
      '$baseURL/support?corporate_type=true';

  static String get GET_FEATURE_LIST => '$baseURL/feature_settings';

  static String get ADD_FEATURE => '$baseURL/feature_settings';

  static String get GET_ROLES => '$baseURL/support?role=true';

  static String get GET_EMAILS => '$baseURL/support?emails=true';

  static String get ADD_EMAILS => '$baseURL/support';

  static String get CHANGE_STATUS => '$baseURL/support';

  static String get GET_GOOGLE_TOKEN => '$baseURL1/locations/get_token';
  static String GET_LOCATION_DETAILS = '$baseURL1/locations/getlocation';

  static String get GET_EMPLOYEES =>
      '$baseURL/user_management?employees_list=true';

  static String get GET_CURRENT_ROLE =>
      '$baseURL/user_management?current_role=true&current_user=true';

  static String get GET_EMPLOYEES_NEW =>
      '$baseURL/user_management_new/employee_list';

  static String get HANDLE_CHATBOT => '$baseURL/handle_chatbot';

  static String get Fetch_user_managements =>
      '$baseURL/user_management?current_role=true&current_user=true';

  static String get CREATE_EMPLOYEES => '$baseURL/new_user_create';

  static String get UPDATE_EMPLOYEES => '$baseURL/user_management';

  static String get Fetch_USER_LIST =>
      '$baseURL/user_management_new/comprehensive_users';

  static String get VIEW_EMPLOYEES => '$baseURL/user_management';

  static String get GET_USER_DETAILS => '$baseURL/user_management';

  static String get UPDATE_USER_DETAILS => '$baseURL/user_management';

  static String get GET_AVATARS => '$baseURL/get_avatar';

  static String get GET_DASHBOARD => '$baseURL/dashboard_data';

  static String get UPLOAD_SOV_LOCATIONS => '$baseURL/sov/upload';

  static String get GET_CONNECTIONS =>
      '$baseURL/user_management/current?connections=true';

  static String get DUPLICATE_ACCOUNT =>
      '$baseURL1/accounts'; //'$baseURL/accounts';

  static String get GET_REQUESTS => '$baseURL/user_management?requests=true';

  static String get GET_NETWORK_LIST =>
      '$baseURL/user_management_new/all_user_list?connections=true';

  static String get ACCEPT_REJECT_REQUEST => '$baseURL/user_management';

  static String get SEND_NETWORKING_REQUEST => '$baseURL/user_management';

  static String get GET_USER_TEAMS => '$baseURL/user_management?my_team=true';

  static String get DELETE_TEAM_MEMBER => '$baseURL/user_management';

  static String get ADD_TEAM_MEMBERS => '$baseURL/user_management';

  static String get GET_CORPORATE_USER => '$baseURL/companies';

  static String get GET_CORPORATE_USER_NEW =>
      '$baseURL/user_management_new/company_user_list';

  static String get UPDATE_USER_STATUS => '$baseURL/user_management';

  static String get NON_CORPORATE_USER_STATUS => '$baseURL/user_management';

  static String get NON_CORPORATE_USER_STATUS_NEW =>
      '$baseURL/user_management_new/individual_user_list';

  static String get CREATE_CORPORATE_EMPLOYEES =>
      '$baseURL/new_company_user_create';

  static String get DELETE_CORPORATE_EMPLOYEES => '$baseURL/delete_user/user/';

  static String get TRANSFER_USER_AUTOCOMPLETE =>
      '$baseURL/user_management_new/company_user_list/current';

  static String get APP_SUPPORT_URL =>
      '$baseURL/sendEmail_to_client?type=support';

  static String get MAIN_HAZARDS_TILE_PROVIDERS =>
      '$baseURL/vendor_hazards/hazards_layer';

  /// ---------------- R2 APIs ----------------

  static String get GET_ACCOUNT_LIST => '$baseURL1/locations/accounts';

  static String get HANDLE_VENDOR_DATA =>
      '$baseURL/recommendation_engine/handle_vendor_data';

  static String get GET_PRICING_LIST => '$baseURL/pricing';

  static String get GET_Transaction_LIST =>
      '$baseURL/pricing/transactions/details';

  static String get GET_INVOICE_LIST => '$baseURL/pricing/payment/details';

  static String get GET_HAZARDHUB_LIST =>
      '$baseURL/vendor_management/vendor_key/hazard_hub';

  static String get GET_RISKSPHERE_LIST =>
      '$baseURL/data_categories?get_filtered=true';

  static String get PARAMETER_CONFIRM_API =>
      '$baseURL/vendor_management/link_company_db_with_vendor_dp';

  static String get GET_RECOMMENDATION_LIST =>
      '$baseURL/recommendation_engine/sov';

  static String get HANDLEVENDORSUBMIT =>
      '$baseURL/recommendation_engine/handle_vendor_data';

  static String get SOV_PARAMETER_UPDATE =>
      '$baseURL/recommendation_engine/sov_update';

  static String get ADD_ACCOUNT => '$baseURL1/locations/create_account';

  static String get UPLOAD_SOV_ACCOUNT => '$baseURL/sov';

  static String get FETCH_LOCATIONS_DUPLICATION_CHECK =>
      '$baseURL/duplicate_check';

  static String get FETCH_LOCATION_DUPLICATIONS =>
      '$baseURL/duplicate_check/duplicate';

  static String get FETCH_LOCATION_CONFLICTS =>
      '$baseURL/duplicate_check/similar';

  static String get RESOLVE_LOCATION_CONFLICTS =>
      '$baseURL/duplicate_check/resolveconflict';

  static String get SKIP_LOCATION_CONFLICTS =>
      '$baseURL/duplicate_check/skipconflict';

  static String get START_HAZARD_CONFLICTS => '$baseURL1/locations/starthazard';

  static String get HANDLE_CONFLICT => '$baseURL1/locations';

  static String get TRANSFER_SOV => '$baseURL1/locations/transfer_sov';

  static String get TRANSFER_SUBACCOUNT =>
      '$baseURL1/locations/transfer_sub_account';

  static String get TRANSFER_ACCOUNT => '$baseURL1/locations/transfer_account';

  /// ---------------- Locations ----------------

  static String get MY_LOCATION => '$baseURL1/locations';

  static String get IMAGE_LIST => '$baseURL1/locations/getmedia';

  static String get DOCUMENT_LIST => '$baseURL/data_categories/documents';

  static String get ADD_COMMENT =>
      '$baseURL1/locations/update_location_comment';

  static String get ADD_TO_SOV => '$baseURL1/locations/add_to_sov';

  static String get LOCATION_SUMMARY => '$baseURL1/locations/location_summary';

  static String get GET_SEARCH_LIST_BY_SOV => '$baseURL/user_management_new';

  static String get EXPORT => '$baseURL1/locations/export';

  static String get EXPORT_SOV => '$baseURL1/locations/export_sov';

  static String get GLOBAL_SEARCH => '$baseURL1/locations/global_search';

  static String get GET_CURRENT_COMPANY_ID =>
      '$baseURL1/locations/current_company_id';

  /// ---------------- Monitoring ----------------

  static String get GET_JOB_MONITORING => '$baseURL/job_monitoring';

  static String get GET_JOB_MONITORING_SUMMARY =>
      '$baseURL/vendor_management/process_summary';

  /// ---------------- Vendor ----------------

  static String get VENDOR_MANAGEMENT_URL =>
      '$baseURL/vendor_management/vendor_list/%20%20';

  static String get GET_VENDOR_HAZARD =>
      '$baseURL/vendor_hazards/vendor_usage_dashboard';

  static String get GET_CORPORATE_DASHBOARD =>
      '$baseURL/vendor_hazards/corporate_usage_dashboard';

  static String get GET_COMPANY_ID =>
      '$baseURL/user_management_new/company_credits/';

  static String get RENAME_ACCOUNT => '$baseURL1/accounts';

  /// ---------------- Notifications ----------------

  static String get SUBSCRIBE_NOTIFICATION =>
      '$baseURL/user_management_new/subscribe_notification';

  static String get GET_NEWS_FEED =>
      '$baseURL/user_management_new/getActivityFeed';

  static String get GET_MAP_URL => '$baseURL/vendor_management/get_map_url';

  static String get GET_WILDFIRE_IMPACTS =>
      '$baseURL/vendor_management/wildfire_impacts';

  static String get GET_EVENT_INFO => '$baseURL/user_management_new/eventinfo';

  static String get GET_SINGLE_EVENT =>
      '$baseURL/vendor_management/single_event';

  /// ---------------- My Toublo APIs ----------------
  static String get GET_MY_COUPONS => '$baseURL/api/v1/me/coupons';

  static String get GET_MY_BRANDS => '$baseURL/api/v1/me/brands';

  static String get GET_MY_DESIGNS => '$baseURL/api/v1/me/designs';

  static String get RENAME_SOV =>
      '$baseURL1/accounts/undefined/subaccount/undefined/sov';

  static String get GET_EVENT_FEED =>
      '$baseURL/user_management_new/getEventFeed';

  static String get GET_EVENT_DATE => '$baseURL/user_management_new/getevent';

  static String get GET_CORPORATE_VERIFICATION_REQUESTS =>
      '$baseURL/companies?leads=company';

  static String get NOTIFICATION_READ =>
      '$baseURL/user_management_new/update_activity_feed_read_by';

  /// ---------------- Delete ----------------

  static String get DELETE_ACCOUNT => '$baseURL1/locations/delete_account/?';

  static String get DELETE_SUB_ACCOUNT =>
      '$baseURL1/locations/delete_subaccount?';

  static String get DELETE_SOV_ACCOUNT => '$baseURL1/locations/delete_sov?';

  /// ---------------- Hazard ----------------

  static String get GET_HAZARD_LIST => '$baseURL/vendor_management/hazard_list';

  static String get REQUEST_ACCESS => '$baseURL1/accounts';

  static String get CONFIGURATIONS =>
      '$baseURL1/locations/account_sub_global_configuration/global';

  static String get CONFIGURATIONS_ACCOUNTS =>
      '$baseURL1/locations/account_sub_global_configuration/account';

  static String get CONFIGURATIONS_SUB_ACCOUNTS =>
      '$baseURL1/locations/account_sub_global_configuration/sub_account';
  static String UPDATE_CONFIGURATION =
      '$baseURL1/locations/update_account_sub_global_configuration';
  static String UPDATE_ACCOUNT_NAME =
      '$baseURL1/locations/update_company_config';

  static String get UPLOAD_IMAGES_NEW =>
      '$baseURL1/locations/location_profile_images';

  static String get GET_USER_VERIFICATION_REQUESTS =>
      '$baseURL/companies?leads=users';

  static String get GET_NETWORKING_USER_SUGGESTIONS =>
      '$baseURL/user_management_new/all_user_list?connections=true';

  static String get GET_ROLES_FOR_EMPLOYEES =>
      '$baseURL/companies?role=internal';

  static String get GET_ROLES_FOR_CORPORATE_EMPLOYEES =>
      '$baseURL/companies?role=external';

  static String get GET_LOCATION_PARAMETERS =>
      '$baseURL/data_categories/locationparameter/';

  static String get CHANGE_USER_ROLE => '$baseURL/companies';

  static String get GET_CAMPUS_PARAMETERS =>
      '$baseURL/data_categories/campusparameter/';

  static String get GET_SOV_PARAMETERS =>
      '$baseURL/data_categories/sovparameter/';

  static String get GET_DATA_PARAMETERS =>
      '$baseURL/data_categories/subaccountparameter/';

  static String get GET_SOV_LIST => '$baseURL1/accounts';

  static String get GET_LOCATION_PROFILE_NEW => '$baseURL1/locations';

  static String get EDIT_CAMPUS => '$baseURL1/locations/editcampus';

  static String get UPLOAD_SOV_SUB_ACCOUNT => '$baseURL/sov';

  static String get GET_LOCATION_PROFILE => '$baseURL1/accounts';

  static String get GET_LOCATION_PROFILE_INDIVIDUAL_NEW =>
      '$baseURL1/locations/getlocation';

  static String get ADD_SUBDESTINATION =>
      '$baseURL1/locations/addsubdestination';

  static String get SOV_COMPLETE_STATUS1 =>
      '$baseURL1/locations/getsubdestination?';
  static String get Fetch_location_profile_chatbot =>
      '$chatbotBaseURL/chat_with_agent';


    static String get Fetch_sub_account_chatbot =>
      '$chatbotBaseURL/chat_with_agent/sub_account';
  static String get SOV_COMPLETE_STATUS =>
      '$baseURL1/locations/location_status';

  static String get UPLOAD_DOCUMENT_NEW =>
      '$baseURL1/locations/location_media/';

  static String get ADD_TO_MONITORING =>
      '$baseURL1/locations/add_to_sov_monitoring';

  static String get DELETE_DOCUMENT_NEW =>
      '$baseURL1/locations/location_media/';
  static String get Fetch_monitoring_sov_chatbot =>
      '$chatbotBaseURL/chat_with_agent/monitoringsov';

    static String get Fetch_dashboard_chatbot =>
      '$chatbotBaseURL/chat_with_agent/dashboard';
  static String get CHANGE_OCCUPANCY => '$baseURL1/locations/rented';

  static String get UPDATE_HAZARD => '$baseURL1/locations/updatehazard';

  static String get GIFT_CREDITS => '$baseURL1/locations/gift_credits';

  static String get ACCEPT_CREDITS => '$baseURL1/locations/accept_credits';

  static String get SENT_GIFTS => '$baseURL1/locations/sent_gifts';

  static String get RENAME_SUB_ACCOUNT => '$baseURL1/accounts';

  static String get REVOKE_GIFTS => '$baseURL1/locations/revoke_gift';

  static String get DUPLICATE_SUB_ACCOUNT => '$baseURL1/accounts';

  static String get CHANGE_COLUMN_VISIBILITY_SUB_ACCOUNT =>
      '$baseURL1/accounts';

  static String get ADD_SUB_ACCOUNT => '$baseURL1/locations/create_sub_account';

  static String get GET_AUTOCOMPLETE_SOV_LIST => '$baseURL1/locations/sov';

  static String get SHARE_SOV_LIST => '$baseURL1/locations/share_sov';

  static String get sendConnectionRequest => '$baseURL/user_management';

  static String get GET_SUB_ACCOUNT_LIST => '$baseURL1/locations';

  static String get CANCEL_SOV_UPLOAD_PROCESS =>
      '$baseURL/user_management_new/my_last_process/cancel';

  static String get GET_SOV_LIST_BY_SOV => '$baseURL1/locations/accessible_sov';

  static String get GET_EVENET_SOV_LIST_BY_SOV =>
      '$baseURL/vendor_management/event_based_on_monitoring_sov';

  static String get CHANGE_CORPORATE_STATUS => '$baseURL/companies';

  static String get CHANGE_COLUMN_VISIBILITY => '$baseURL1/accounts';
}

// import '../constants/configuration.dart';
// import 'env.dart';
//
// class AppConstant {
//   static String get Stripe_prod => Env.get('STRIPE_PUBLISHABLE_KEY');
//
//   static String get baseURL => 'https://api.risksphere.ai';
//
//   static String get CORPORATE_MANAGEMENT_URL => '$baseURL/companies';
//
//   static String get PAYMNET_GATEWAY_URL => '$baseURL/pricing/payment_session';
//
//   static String get PAYMNET_DETAILS_URL => '$baseURL/pricing/session_status';
//
//   static String get RECOMMENDATION_ENGINE_V3 => '$baseURL/';
//
//   static String get RECOMMENDATION_ENGINE =>
//       '$baseURL/recommendation_engine/confirm_sync';
//   static String VENDOR_DATA_COMPARISON =
//       '$baseURL/recommendation_engine/vendor_data_comparison';
//   static String UNLINK_PARAMETER =
//       '$baseURL/vendor_management/unlink_parameter';
//
//   static String get CORPORATE_MANAGEMENT_URL_NEW =>
//       '$baseURL/user_management_new/companies_list';
//
//   static String get DELETE_LOCATION_IMAGE =>
//       '$baseURL/data_categories/locationparameter/';
//
//   static String get DELETE_SOV_IMAGE =>
//       '$baseURL/data_categories/sovparameter/';
//
//   static String get DELETE_CAMPUS_IMAGE =>
//       '$baseURL/data_categories/campusparameter/';
//
//   static String get DELETE_DATA_IMAGE =>
//       '$baseURL/data_categories/dataparameter/';
//
//   static String get SWITCH_INDIVIDUAL_URL =>
//       '$baseURL/user_management_new/last_updated_role';
//
//   static String get CREATE_CORPORATE_URL => '$baseURL/new_user_create';
//
//   static String get chatbotBaseURL => baseURL.contains('api-dev')
//       ? 'https://us-central1-risksphere-dev.cloudfunctions.net'
//       : 'https://us-central1-${Configuration.projectId}.cloudfunctions.net';
//
//   static String get Fetch_purchase_chatbot =>
//       '$chatbotBaseURL/chat_with_agent/purchase';
//
//   static String get Fetch_monitoring_sov_chatbot =>
//       '$chatbotBaseURL/chat_with_agent/monitoringsov';
//
//   static String get Fetch_dashboard_chatbot =>
//       '$chatbotBaseURL/chat_with_agent/dashboard';
//
//   static String get Fetch_sub_account_chatbot =>
//       '$chatbotBaseURL/chat_with_agent/sub_account';
//
//   static String get Fetch_location_profile_chatbot =>
//       '$chatbotBaseURL/chat_with_agent';
//
//   static String get Fetch_purchase => '$chatbotBaseURL/chat_with_agent';
//
//   static String get UPDATE_CORPORATE_URL => '$baseURL/companies';
//
//   static String get UPDATE_CORPORATE_URL_NEW => '$baseURL/companies';
//
//   static String get UPLOAD_FILE => '$baseURL/upload_file';
//
//   static String get GET_CORPORATE_ROLES =>
//       '$baseURL/support?corporate_type=true';
//
//   static String get GET_FEATURE_LIST => '$baseURL/feature_settings';
//
//   static String get ADD_FEATURE => '$baseURL/feature_settings';
//
//   static String get GET_ROLES => '$baseURL/support?role=true';
//
//   static String get GET_EMAILS => '$baseURL/support?emails=true';
//
//   static String get ADD_EMAILS => '$baseURL/support';
//
//   static String get CHANGE_STATUS => '$baseURL/support';
//
//   static String get GET_GOOGLE_TOKEN => '$baseURL/locations/get_token';
//   static String GET_LOCATION_DETAILS = '$baseURL/locations/getlocation';
//
//   static String get GET_EMPLOYEES =>
//       '$baseURL/user_management?employees_list=true';
//
//   static String get GET_CURRENT_ROLE =>
//       '$baseURL/user_management?current_role=true&current_user=true';
//
//   static String get GET_EMPLOYEES_NEW =>
//       '$baseURL/user_management_new/employee_list';
//
//   static String get HANDLE_CHATBOT => '$baseURL/handle_chatbot';
//
//   static String get Fetch_user_managements =>
//       '$baseURL/user_management?current_role=true&current_user=true';
//
//   static String get CREATE_EMPLOYEES => '$baseURL/new_user_create';
//
//   static String get UPDATE_EMPLOYEES => '$baseURL/user_management';
//
//   static String get Fetch_USER_LIST =>
//       '$baseURL/user_management_new/comprehensive_users';
//
//   static String get VIEW_EMPLOYEES => '$baseURL/user_management';
//
//   static String get GET_USER_DETAILS => '$baseURL/user_management';
//
//   static String get UPDATE_USER_DETAILS => '$baseURL/user_management';
//
//   static String get GET_AVATARS => '$baseURL/get_avatar';
//
//   static String get GET_DASHBOARD => '$baseURL/dashboard_data';
//
//   static String get UPLOAD_SOV_LOCATIONS => '$baseURL/sov/upload';
//
//   static String get GET_CONNECTIONS =>
//       '$baseURL/user_management/current?connections=true';
//
//   static String get DUPLICATE_ACCOUNT =>
//       '$baseURL/accounts'; //'$baseURL/accounts';
//
//   static String get GET_REQUESTS => '$baseURL/user_management?requests=true';
//
//   static String get GET_NETWORK_LIST =>
//       '$baseURL/user_management_new/all_user_list?connections=true';
//
//   static String get ACCEPT_REJECT_REQUEST => '$baseURL/user_management';
//
//   static String get SEND_NETWORKING_REQUEST => '$baseURL/user_management';
//
//   static String get GET_USER_TEAMS => '$baseURL/user_management?my_team=true';
//
//   static String get DELETE_TEAM_MEMBER => '$baseURL/user_management';
//
//   static String get ADD_TEAM_MEMBERS => '$baseURL/user_management';
//
//   static String get GET_CORPORATE_USER => '$baseURL/companies';
//
//   static String get GET_CORPORATE_USER_NEW =>
//       '$baseURL/user_management_new/company_user_list';
//
//   static String get UPDATE_USER_STATUS => '$baseURL/user_management';
//
//   static String get NON_CORPORATE_USER_STATUS => '$baseURL/user_management';
//
//   static String get NON_CORPORATE_USER_STATUS_NEW =>
//       '$baseURL/user_management_new/individual_user_list';
//
//   static String get CREATE_CORPORATE_EMPLOYEES =>
//       '$baseURL/new_company_user_create';
//
//   static String get DELETE_CORPORATE_EMPLOYEES => '$baseURL/delete_user/user/';
//
//   static String get TRANSFER_USER_AUTOCOMPLETE =>
//       '$baseURL/user_management_new/company_user_list/current';
//
//   static String get APP_SUPPORT_URL =>
//       '$baseURL/sendEmail_to_client?type=support';
//
//   static String get MAIN_HAZARDS_TILE_PROVIDERS =>
//       '$baseURL/vendor_hazards/hazards_layer';
//
//   /// ---------------- R2 APIs ----------------
//
//   static String get GET_ACCOUNT_LIST => '$baseURL/locations/accounts';
//
//   static String get HANDLE_VENDOR_DATA =>
//       '$baseURL/recommendation_engine/handle_vendor_data';
//
//   static String get GET_PRICING_LIST => '$baseURL/pricing';
//
//   static String get GET_Transaction_LIST =>
//       '$baseURL/pricing/transactions/details';
//
//   static String get GET_INVOICE_LIST => '$baseURL/pricing/payment/details';
//
//   static String get GET_HAZARDHUB_LIST =>
//       '$baseURL/vendor_management/vendor_key/hazard_hub';
//
//   static String get GET_RISKSPHERE_LIST =>
//       '$baseURL/data_categories?get_filtered=true';
//
//   static String get PARAMETER_CONFIRM_API =>
//       '$baseURL/vendor_management/link_company_db_with_vendor_dp';
//
//   static String get GET_RECOMMENDATION_LIST =>
//       '$baseURL/recommendation_engine/sov';
//
//   static String get HANDLEVENDORSUBMIT =>
//       '$baseURL/recommendation_engine/handle_vendor_data';
//
//   static String get SOV_PARAMETER_UPDATE =>
//       '$baseURL/recommendation_engine/sov_update';
//
//   static String get ADD_ACCOUNT => '$baseURL/locations/create_account';
//
//   static String get UPLOAD_SOV_ACCOUNT => '$baseURL/sov';
//
//   static String get FETCH_LOCATIONS_DUPLICATION_CHECK =>
//       '$baseURL/duplicate_check';
//
//   static String get FETCH_LOCATION_DUPLICATIONS =>
//       '$baseURL/duplicate_check/duplicate';
//
//   static String get FETCH_LOCATION_CONFLICTS =>
//       '$baseURL/duplicate_check/similar';
//
//   static String get RESOLVE_LOCATION_CONFLICTS =>
//       '$baseURL/duplicate_check/resolveconflict';
//
//   static String get SKIP_LOCATION_CONFLICTS =>
//       '$baseURL/duplicate_check/skipconflict';
//
//   static String get START_HAZARD_CONFLICTS => '$baseURL/locations/starthazard';
//
//   static String get HANDLE_CONFLICT => '$baseURL/locations';
//
//   static String get TRANSFER_SOV => '$baseURL/locations/transfer_sov';
//
//   static String get TRANSFER_SUBACCOUNT =>
//       '$baseURL/locations/transfer_sub_account';
//
//   static String get TRANSFER_ACCOUNT => '$baseURL/locations/transfer_account';
//
//   /// ---------------- Locations ----------------
//
//   static String get MY_LOCATION => '$baseURL/locations';
//
//   static String get IMAGE_LIST => '$baseURL/locations/getmedia';
//
//   static String get DOCUMENT_LIST => '$baseURL/data_categories/documents';
//
//   static String get ADD_COMMENT => '$baseURL/locations/update_location_comment';
//
//   static String get ADD_TO_SOV => '$baseURL/locations/add_to_sov';
//
//   static String get LOCATION_SUMMARY => '$baseURL/locations/location_summary';
//
//   static String get GET_SEARCH_LIST_BY_SOV => '$baseURL/user_management_new';
//
//   static String get EXPORT => '$baseURL/locations/export';
//
//   static String get EXPORT_SOV => '$baseURL/locations/export_sov';
//
//   static String get GLOBAL_SEARCH => '$baseURL/locations/global_search';
//
//   static String get GET_CURRENT_COMPANY_ID =>
//       '$baseURL/locations/current_company_id';
//
//   /// ---------------- Monitoring ----------------
//
//   static String get GET_JOB_MONITORING => '$baseURL/job_monitoring';
//
//   static String get GET_JOB_MONITORING_SUMMARY =>
//       '$baseURL/vendor_management/process_summary';
//
//   /// ---------------- Vendor ----------------
//
//   static String get VENDOR_MANAGEMENT_URL =>
//       '$baseURL/vendor_management/vendor_list/%20%20';
//
//   static String get GET_VENDOR_HAZARD =>
//       '$baseURL/vendor_hazards/vendor_usage_dashboard';
//
//   static String get GET_CORPORATE_DASHBOARD =>
//       '$baseURL/vendor_hazards/corporate_usage_dashboard';
//
//   static String get GET_COMPANY_ID =>
//       '$baseURL/user_management_new/company_credits/';
//
//   static String get RENAME_ACCOUNT => '$baseURL/accounts';
//
//   /// ---------------- Notifications ----------------
//
//   static String get SUBSCRIBE_NOTIFICATION =>
//       '$baseURL/user_management_new/subscribe_notification';
//
//   static String get GET_NEWS_FEED =>
//       '$baseURL/user_management_new/getActivityFeed';
//
//   static String get GET_MAP_URL => '$baseURL/vendor_management/get_map_url';
//
//   static String get GET_EVENT_INFO => '$baseURL/user_management_new/eventinfo';
//
//   static String get GET_SINGLE_EVENT =>
//       '$baseURL/vendor_management/single_event';
//
//   static String get RENAME_SOV =>
//       '$baseURL/accounts/undefined/subaccount/undefined/sov';
//
//   static String get GET_EVENT_FEED =>
//       '$baseURL/user_management_new/getEventFeed';
//
//   static String get GET_EVENT_DATE => '$baseURL/user_management_new/getevent';
//
//   static String get GET_CORPORATE_VERIFICATION_REQUESTS =>
//       '$baseURL/companies?leads=company';
//
//   static String get NOTIFICATION_READ =>
//       '$baseURL/user_management_new/update_activity_feed_read_by';
//
//   /// ---------------- Delete ----------------
//
//   static String get DELETE_ACCOUNT => '$baseURL/locations/delete_account/?';
//
//   static String get DELETE_SUB_ACCOUNT =>
//       '$baseURL/locations/delete_subaccount?';
//
//   static String get DELETE_SOV_ACCOUNT => '$baseURL/locations/delete_sov?';
//
//   /// ---------------- Hazard ----------------
//
//   static String get GET_HAZARD_LIST => '$baseURL/vendor_management/hazard_list';
//
//   static String get REQUEST_ACCESS => '$baseURL/accounts';
//
//   static String get CONFIGURATIONS =>
//       '$baseURL/locations/account_sub_global_configuration/global';
//
//   static String get CONFIGURATIONS_ACCOUNTS =>
//       '$baseURL/locations/account_sub_global_configuration/account';
//
//   static String get CONFIGURATIONS_SUB_ACCOUNTS =>
//       '$baseURL/locations/account_sub_global_configuration/sub_account';
//   static String UPDATE_CONFIGURATION =
//       '$baseURL/locations/update_account_sub_global_configuration';
//   static String UPDATE_ACCOUNT_NAME =
//       '$baseURL/locations/update_company_config';
//
//   static String get UPLOAD_IMAGES_NEW =>
//       '$baseURL/locations/location_profile_images';
//
//   static String get GET_USER_VERIFICATION_REQUESTS =>
//       '$baseURL/companies?leads=users';
//
//   static String get GET_NETWORKING_USER_SUGGESTIONS =>
//       '$baseURL/user_management_new/all_user_list?connections=true';
//
//   static String get GET_ROLES_FOR_EMPLOYEES =>
//       '$baseURL/companies?role=internal';
//
//   static String get GET_ROLES_FOR_CORPORATE_EMPLOYEES =>
//       '$baseURL/companies?role=external';
//
//   static String get GET_LOCATION_PARAMETERS =>
//       '$baseURL/data_categories/locationparameter/';
//
//   static String get CHANGE_USER_ROLE => '$baseURL/companies';
//
//   static String get GET_CAMPUS_PARAMETERS =>
//       '$baseURL/data_categories/campusparameter/';
//
//   static String get GET_SOV_PARAMETERS =>
//       '$baseURL/data_categories/sovparameter/';
//
//   static String get GET_DATA_PARAMETERS =>
//       '$baseURL/data_categories/subaccountparameter/';
//
//   static String get GET_SOV_LIST => '$baseURL/accounts';
//
//   static String get GET_LOCATION_PROFILE_NEW => '$baseURL/locations';
//
//   static String get EDIT_CAMPUS => '$baseURL/locations/editcampus';
//
//   static String get UPLOAD_SOV_SUB_ACCOUNT => '$baseURL/sov';
//
//   static String get GET_LOCATION_PROFILE => '$baseURL/accounts';
//
//   static String get GET_LOCATION_PROFILE_INDIVIDUAL_NEW =>
//       '$baseURL/locations/getlocation';
//
//   static String get ADD_SUBDESTINATION =>
//       '$baseURL/locations/addsubdestination';
//
//   static String get SOV_COMPLETE_STATUS1 =>
//       '$baseURL/locations/getsubdestination?';
//
//   static String get SOV_COMPLETE_STATUS => '$baseURL/locations/location_status';
//
//   static String get UPLOAD_DOCUMENT_NEW => '$baseURL/locations/location_media/';
//
//   static String get ADD_TO_MONITORING =>
//       '$baseURL/locations/add_to_sov_monitoring';
//
//   static String get DELETE_DOCUMENT_NEW => '$baseURL/locations/location_media/';
//
//   static String get CHANGE_OCCUPANCY => '$baseURL/locations/rented';
//
//   static String get UPDATE_HAZARD => '$baseURL/locations/updatehazard';
//
//   static String get GIFT_CREDITS => '$baseURL/locations/gift_credits';
//
//   static String get ACCEPT_CREDITS => '$baseURL/locations/accept_credits';
//
//   static String get SENT_GIFTS => '$baseURL/locations/sent_gifts';
//
//   static String get RENAME_SUB_ACCOUNT => '$baseURL/accounts';
//
//   static String get REVOKE_GIFTS => '$baseURL/locations/revoke_gift';
//
//   static String get DUPLICATE_SUB_ACCOUNT => '$baseURL/accounts';
//
//   static String get CHANGE_COLUMN_VISIBILITY_SUB_ACCOUNT => '$baseURL/accounts';
//
//   static String get ADD_SUB_ACCOUNT => '$baseURL/locations/create_sub_account';
//
//   static String get GET_AUTOCOMPLETE_SOV_LIST => '$baseURL/locations/sov';
//
//   static String get SHARE_SOV_LIST => '$baseURL/locations/share_sov';
//
//   static String get sendConnectionRequest => '$baseURL/user_management';
//
//   static String get GET_SUB_ACCOUNT_LIST => '$baseURL/locations';
//
//   static String get CANCEL_SOV_UPLOAD_PROCESS =>
//       '$baseURL/user_management_new/my_last_process/cancel';
//
//   static String get GET_SOV_LIST_BY_SOV => '$baseURL/locations/accessible_sov';
//
//   static String get GET_EVENET_SOV_LIST_BY_SOV =>
//       '$baseURL/vendor_management/event_based_on_monitoring_sov';
//
//   static String get CHANGE_CORPORATE_STATUS => '$baseURL/companies';
//
//   static String get CHANGE_COLUMN_VISIBILITY => '$baseURL/accounts';
//
//   static String get GET_WILDFIRE_IMPACTS =>
//       '$baseURL/vendor_management/wildfire_impacts';
// }

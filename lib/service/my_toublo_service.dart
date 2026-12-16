// import 'dart:convert';
// import 'package:firebase_auth/firebase_auth.dart';
// import 'package:flutter/material.dart';
// import 'package:http/http.dart' as http;
// import '../models/my_toublo_models.dart';
// import '../utils/api_constants.dart';
//
// class MyToubloService {
//   static Future<Map<String, String>> _getAuthHeaders() async {
//     final Map<String, String> headers = {'Content-Type': 'application/json'};
//     try {
//       final user = FirebaseAuth.instance.currentUser;
//       if (user != null) {
//         final idToken = await user.getIdToken();
//         if (idToken != null && idToken.isNotEmpty) {
//           headers['Authorization'] = 'Bearer $idToken';
//         }
//       }
//     } catch (e) {
//       debugPrint('Error getting auth headers for MyToubloService: $e');
//     }
//     return headers;
//   }
//
//   /// Fetch Coupons: GET /api/v1/me/coupons
//   static Future<List<CouponModel>> fetchMyCoupons() async {
//     try {
//       final url = Uri.parse(AppConstant.GET_MY_COUPONS);
//       debugPrint('Fetching My Coupons API: $url');
//       final headers = await _getAuthHeaders();
//       final response = await http.get(url, headers: headers);
//
//       if (response.statusCode == 200) {
//         final Map<String, dynamic> body = jsonDecode(response.body);
//         final rawList = (body['coupons'] ??
//             body['data'] ??
//             body['result'] ??
//             (body is List ? body : [])) as List<dynamic>?;
//
//         if (rawList != null && rawList.isNotEmpty) {
//           return rawList
//               .asMap()
//               .entries
//               .where((e) => e.value is Map)
//               .map((e) => CouponModel.fromJson(
//                   Map<String, dynamic>.from(e.value), e.key))
//               .toList();
//         }
//       } else {
//         debugPrint('fetchMyCoupons status: ${response.statusCode} ${response.body}');
//       }
//     } catch (e) {
//       debugPrint('Error fetchMyCoupons: $e');
//     }
//
//     // Default sample coupons matching the pastel theme spec
//     return getFallbackCoupons();
//   }
//
//   /// Fetch Brands: GET /api/v1/me/brands
//   static Future<List<BrandModel>> fetchMyBrands() async {
//     try {
//       final url = Uri.parse(AppConstant.GET_MY_BRANDS);
//       debugPrint('Fetching My Brands API: $url');
//       final headers = await _getAuthHeaders();
//       final response = await http.get(url, headers: headers);
//
//       if (response.statusCode == 200) {
//         final Map<String, dynamic> body = jsonDecode(response.body);
//         final rawList = (body['brands'] ??
//             body['data'] ??
//             body['result'] ??
//             (body is List ? body : [])) as List<dynamic>?;
//
//         if (rawList != null && rawList.isNotEmpty) {
//           return rawList
//               .asMap()
//               .entries
//               .where((e) => e.value is Map)
//               .map((e) => BrandModel.fromJson(
//                   Map<String, dynamic>.from(e.value), e.key))
//               .toList();
//         }
//       }
//     } catch (e) {
//       debugPrint('Error fetchMyBrands: $e');
//     }
//
//     return getFallbackBrands();
//   }
//
//   /// Fetch Designs: GET /api/v1/me/designs
//   static Future<List<DesignModel>> fetchMyDesigns() async {
//     try {
//       final url = Uri.parse(AppConstant.GET_MY_DESIGNS);
//       debugPrint('Fetching My Designs API: $url');
//       final headers = await _getAuthHeaders();
//       final response = await http.get(url, headers: headers);
//
//       if (response.statusCode == 200) {
//         final Map<String, dynamic> body = jsonDecode(response.body);
//         final rawList = (body['designs'] ??
//             body['data'] ??
//             body['result'] ??
//             (body is List ? body : [])) as List<dynamic>?;
//
//         if (rawList != null && rawList.isNotEmpty) {
//           return rawList
//               .asMap()
//               .entries
//               .where((e) => e.value is Map)
//               .map((e) => DesignModel.fromJson(
//                   Map<String, dynamic>.from(e.value), e.key))
//               .toList();
//         }
//       }
//     } catch (e) {
//       debugPrint('Error fetchMyDesigns: $e');
//     }
//
//     return getFallbackDesigns();
//   }
//
//   static List<CouponModel> getFallbackCoupons() {
//     return const [
//       CouponModel(
//         id: 'c1',
//         title: '20% OFF Summer Furniture Collection',
//         description: 'Valid on all handcrafted wooden living room furniture.',
//         code: 'SUMMER20',
//         brandName: 'Nordic Home Studio',
//         category: 'Living Room',
//         discount: '20% OFF',
//         formattedExpiry: 'Valid till Nov 30',
//       ),
//       CouponModel(
//         id: 'c2',
//         title: '\$25 OFF Orders Over \$150',
//         description: 'Applicable to designer lighting and accent lamps.',
//         code: 'LUX25',
//         brandName: 'Lumina Design Lab',
//         category: 'Lighting',
//         discount: '\$25 OFF',
//         formattedExpiry: 'Valid till Dec 15',
//       ),
//       CouponModel(
//         id: 'c3',
//         title: '15% OFF Member Exclusive Discount',
//         description: 'Special coupon pushed by followed artisan partners.',
//         code: 'TOUBLO15',
//         brandName: 'Artisan Crafters',
//         category: 'Decor',
//         discount: '15% OFF',
//         formattedExpiry: 'Valid till Dec 31',
//       ),
//     ];
//   }
//
//   static List<BrandModel> getFallbackBrands() {
//     return const [
//       BrandModel(
//         id: 'b1',
//         name: 'Nordic Home Studio',
//         category: 'Furniture & Living',
//         followerCount: 2450,
//         description: 'Scandinavian minimalist furniture and home accents.',
//       ),
//       BrandModel(
//         id: 'b2',
//         name: 'Lumina Design Lab',
//         category: 'Lighting & Decor',
//         followerCount: 1890,
//         description: 'Modern architectural lighting and smart fixtures.',
//       ),
//       BrandModel(
//         id: 'b3',
//         name: 'Artisan Crafters',
//         category: 'Handmade & Ceramics',
//         followerCount: 3120,
//         description: 'Handcrafted ceramic ceramics, pottery, and textiles.',
//       ),
//     ];
//   }
//
//   static List<DesignModel> getFallbackDesigns() {
//     return const [
//       DesignModel(
//         id: 'd1',
//         title: 'Minimalist Oak Living Lounge',
//         category: 'Living Room',
//         brandName: 'Nordic Home Studio',
//         likesCount: 128,
//         price: 499.00,
//       ),
//       DesignModel(
//         id: 'd2',
//         title: 'Warm Amber Pendant Lamp',
//         category: 'Lighting',
//         brandName: 'Lumina Design Lab',
//         likesCount: 94,
//         price: 185.00,
//       ),
//       DesignModel(
//         id: 'd3',
//         title: 'Handcrafted Ceramic Vessel Set',
//         category: 'Decor & Ceramics',
//         brandName: 'Artisan Crafters',
//         likesCount: 215,
//         price: 120.00,
//       ),
//     ];
//   }
// }

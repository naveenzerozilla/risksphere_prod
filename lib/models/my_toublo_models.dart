class CouponModel {
  final String id;
  final String title;
  final String description;
  final String code;
  final String brandName;
  final String? brandLogo;
  final String category;
  final String discount;
  final DateTime? expiryDate;
  final String? formattedExpiry;

  const CouponModel({
    required this.id,
    required this.title,
    required this.description,
    required this.code,
    required this.brandName,
    this.brandLogo,
    required this.category,
    required this.discount,
    this.expiryDate,
    this.formattedExpiry,
  });

  factory CouponModel.fromJson(Map<String, dynamic> json, [int index = 0]) {
    final String cCode =
        (json['code'] ?? json['coupon_code'] ?? 'TOUBLO20').toString();
    final String cDiscount =
        (json['discount'] ?? json['discount_text'] ?? '15% OFF').toString();
    final String bName =
        (json['brand_name'] ?? json['brand'] ?? 'Brand Partner').toString();
    final String cTitle =
        (json['title'] ?? json['name'] ?? '$cDiscount at $bName').toString();
    final String cDesc = (json['description'] ??
            json['details'] ??
            'Exclusive offer for Toublo members')
        .toString();
    final String cCat =
        (json['category'] ?? json['type'] ?? 'Offers').toString();

    DateTime? exp;
    if (json['expiry_date'] != null) {
      exp = DateTime.tryParse(json['expiry_date'].toString());
    }

    return CouponModel(
      id: (json['id'] ?? json['_id'] ?? 'coupon_$index').toString(),
      title: cTitle,
      description: cDesc,
      code: cCode,
      brandName: bName,
      brandLogo: (json['brand_logo'] ?? json['logo_url'])?.toString(),
      category: cCat,
      discount: cDiscount,
      expiryDate: exp,
      formattedExpiry: (json['formatted_expiry'] ??
              json['valid_till'] ??
              'Limited Time')
          .toString(),
    );
  }
}

class BrandModel {
  final String id;
  final String name;
  final String? logoUrl;
  final String category;
  final int followerCount;
  final String description;

  const BrandModel({
    required this.id,
    required this.name,
    this.logoUrl,
    required this.category,
    this.followerCount = 0,
    required this.description,
  });

  factory BrandModel.fromJson(Map<String, dynamic> json, [int index = 0]) {
    return BrandModel(
      id: (json['id'] ?? json['_id'] ?? 'brand_$index').toString(),
      name: (json['name'] ?? json['brand_name'] ?? 'Partner Brand').toString(),
      logoUrl: (json['logo_url'] ?? json['logo'] ?? json['image'])?.toString(),
      category: (json['category'] ?? 'Design & Lifestyle').toString(),
      followerCount: (json['followers'] as num?)?.toInt() ?? 1250,
      description:
          (json['description'] ?? 'Exclusive Toublo partner brand').toString(),
    );
  }
}

class DesignModel {
  final String id;
  final String title;
  final String category;
  final String? imageUrl;
  final String brandName;
  final int likesCount;
  final double? price;

  const DesignModel({
    required this.id,
    required this.title,
    required this.category,
    this.imageUrl,
    required this.brandName,
    this.likesCount = 0,
    this.price,
  });

  factory DesignModel.fromJson(Map<String, dynamic> json, [int index = 0]) {
    return DesignModel(
      id: (json['id'] ?? json['_id'] ?? 'design_$index').toString(),
      title: (json['title'] ?? json['name'] ?? 'Member Design').toString(),
      category: (json['category'] ?? 'Interior & Living').toString(),
      imageUrl:
          (json['image_url'] ?? json['image'] ?? json['photo'])?.toString(),
      brandName:
          (json['brand_name'] ?? json['brand'] ?? 'Toublo Studio').toString(),
      likesCount: (json['likes_count'] ?? json['likes'] as num?)?.toInt() ?? 42,
      price: (json['price'] as num?)?.toDouble(),
    );
  }
}

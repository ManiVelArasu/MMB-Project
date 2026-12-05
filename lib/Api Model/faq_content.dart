

class FaqContentModel {
  final bool success;
  final List<FaqContent> data;

  FaqContentModel({
    required this.success,
    required this.data,
  });

  factory FaqContentModel.fromJson(Map<String, dynamic> json) => FaqContentModel(
    success: json["success"],
    data:json["data"]==null?[]: List<FaqContent>.from(json["data"].map((x) => FaqContent.fromJson(x))),
  );

  Map<String, dynamic> toJson() => {
    "success": success,
    "data": List<dynamic>.from(data.map((x) => x.toJson())),
  };
}

class FaqContent {
  final String? id;
  final String? uid;
  final String? name;
  final String? slug;
  final String? displayOrder;
  final String? status;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<Faq> faqs;

  FaqContent({
    required this.id,
    required this.uid,
    required this.name,
    required this.slug,
    required this.displayOrder,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.faqs,
  });

  factory FaqContent.fromJson(Map<String, dynamic> json) => FaqContent(
    id: json["id"]?.toString(),
    uid: json["uid"]?.toString(),
    name: json["name"]?.toString(),
    slug: json["slug"]?.toString(),
    displayOrder: json["display_order"]?.toString(),
    status: json["status"]?.toString(),
    createdAt: json["created_at"]==null?null:DateTime.parse(json["created_at"]),
    updatedAt:json["updated_at"]==null?null: DateTime.parse(json["updated_at"]),
    faqs:json["Faqs"]==null?[]: List<Faq>.from(json["Faqs"].map((x) => Faq.fromJson(x))),
  );

  Map<String, dynamic> toJson() => {
    "id": id,
    "uid": uid,
    "name": name,
    "slug": slug,
    "display_order": displayOrder,
    "status": status,
    "created_at": createdAt?.toIso8601String(),
    "updated_at": updatedAt?.toIso8601String(),
    "Faqs": List<dynamic>.from(faqs.map((x) => x.toJson())),
  };
}

class Faq {
  final String? id;
  final String? uid;
  final String? categoryId;
  final String? question;
  final String? answer;
  final String? displayOrder;
  final String? status;
  final String? createdBy;
  final String? updatedBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Faq({
    required this.id,
    required this.uid,
    required this.categoryId,
    required this.question,
    required this.answer,
    required this.displayOrder,
    required this.status,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Faq.fromJson(Map<String, dynamic> json) => Faq(
    id: json["id"]?.toString(),
    uid: json["uid"]?.toString(),
    categoryId: json["category_id"]?.toString(),
    question: json["question"]?.toString(),
    answer: json["answer"]?.toString(),
    displayOrder: json["display_order"]?.toString(),
    status: json["status"]?.toString(),
    createdBy: json["created_by"]?.toString(),
    updatedBy: json["updated_by"]?.toString(),
    createdAt:json["created_at"]==null?null: DateTime.parse(json["created_at"]),
    updatedAt:json["updated_at"]==null?null: DateTime.parse(json["updated_at"]),
  );

  Map<String, dynamic> toJson() => {
    "id": id,
    "uid": uid,
    "category_id": categoryId,
    "question": question,
    "answer": answer,
    "display_order": displayOrder,
    "status": status,
    "created_by": createdBy,
    "updated_by": updatedBy,
    "created_at": createdAt?.toIso8601String(),
    "updated_at": updatedAt?.toIso8601String(),
  };
}


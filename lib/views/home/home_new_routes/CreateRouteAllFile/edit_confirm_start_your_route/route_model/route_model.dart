import '../waypoints_models/waypoints_model.dart';
class RouteModel {
  final String id;
  final String name;
  final List<WaypointModel> waypoints;
  final double? distanceInMiles;
  final String? permitType;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final bool? isActive;

  RouteModel({
    required this.id,
    required this.name,
    required this.waypoints,
    this.distanceInMiles,
    this.permitType,
    this.createdAt,
    this.updatedAt,
    this.isActive,
  });

  // Convert to JSON for API
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'waypoints': waypoints.map((w) => w.toJson()).toList(),
      'distanceInMiles': distanceInMiles,
      'permitType': permitType,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'isActive': isActive,
    };
  }

  // Create from JSON
  factory RouteModel.fromJson(Map<String, dynamic> json) {
    return RouteModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      waypoints: (json['waypoints'] as List?)
          ?.map((w) => WaypointModel.fromJson(w))
          .toList() ??
          [],
      distanceInMiles: json['distanceInMiles']?.toDouble(),
      permitType: json['permitType'],
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'])
          : null,
      isActive: json['isActive'],
    );
  }

  // Create a copy with modified fields
  RouteModel copyWith({
    String? id,
    String? name,
    List<WaypointModel>? waypoints,
    double? distanceInMiles,
    String? permitType,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isActive,
  }) {
    return RouteModel(
      id: id ?? this.id,
      name: name ?? this.name,
      waypoints: waypoints ?? this.waypoints,
      distanceInMiles: distanceInMiles ?? this.distanceInMiles,
      permitType: permitType ?? this.permitType,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isActive: isActive ?? this.isActive,
    );
  }

  // Helper getters
  WaypointModel? get startPoint => waypoints.isNotEmpty ? waypoints.first : null;
  WaypointModel? get endPoint => waypoints.length > 1 ? waypoints.last : null;
  int get waypointCount => waypoints.length;

  // Get waypoints between start and end (middle waypoints)
  List<WaypointModel> get middleWaypoints {
    if (waypoints.length <= 2) return [];
    return waypoints.sublist(1, waypoints.length - 1);
  }

  @override
  String toString() {
    return 'RouteModel(id: $id, name: $name, waypoints: ${waypoints.length}, distance: $distanceInMiles miles)';
  }
}
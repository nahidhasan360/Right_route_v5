import 'package:maplibre_gl/maplibre_gl.dart';

class WaypointModel {
  final String id;
  final String name;
  final LatLng position;
  final String? address;
  final DateTime? createdAt;

  WaypointModel({
    required this.id,
    required this.name,
    required this.position,
    this.address,
    this.createdAt,
  });

  // Convert to JSON for API
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'latitude': position.latitude,
      'longitude': position.longitude,
      'address': address,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  // Create from JSON
  factory WaypointModel.fromJson(Map<String, dynamic> json) {
    return WaypointModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      position: LatLng(
        json['latitude'] ?? 0.0,
        json['longitude'] ?? 0.0,
      ),
      address: json['address'],
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : null,
    );
  }

  // Create a copy with modified fields
  WaypointModel copyWith({
    String? id,
    String? name,
    LatLng? position,
    String? address,
    DateTime? createdAt,
  }) {
    return WaypointModel(
      id: id ?? this.id,
      name: name ?? this.name,
      position: position ?? this.position,
      address: address ?? this.address,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() {
    return 'WaypointModel(id: $id, name: $name, position: $position, address: $address)';
  }
}
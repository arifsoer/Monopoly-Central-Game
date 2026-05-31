class UserModel {
  final String id;
  final String name;
  final bool isActive;
  final String? activeGameId;

  UserModel({
    required this.id,
    required this.name,
    required this.isActive,
    this.activeGameId,
  });

  factory UserModel.fromMap(Map<String, dynamic> data) {
    return UserModel(
      id: data['id'] ?? '',
      name: data['name'] ?? 'Unknown',
      isActive: data['isActive'] ?? false,
      activeGameId: data['activeGameId'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'isActive': isActive,
      'activeGameId': activeGameId,
    };
  }

  UserModel copyWith({
    String? id,
    String? name,
    bool? isActive,
    String? activeGameId,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      isActive: isActive ?? this.isActive,
      activeGameId: activeGameId ?? this.activeGameId,
    );
  }
}

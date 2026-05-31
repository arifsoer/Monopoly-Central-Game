class Player {
  final String id;
  final String name;
  final int balance;
  final String role; // "Banker" or "Player"
  final int assetValue;

  int get netWorth => balance + assetValue;

  Player({
    required this.id,
    required this.name,
    required this.balance,
    required this.role,
    this.assetValue = 0,
  });

  factory Player.fromMap(Map<String, dynamic> data) {
    return Player(
      id: data['id'] ?? '',
      name: data['name'] ?? 'Unknown',
      balance: data['balance'] ?? 0,
      role: data['role'] ?? 'Player',
      assetValue: data['assetValue'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'balance': balance,
      'role': role,
      'assetValue': assetValue,
    };
  }

  Player copyWith({
    String? id,
    String? name,
    int? balance,
    String? role,
    int? assetValue,
  }) {
    return Player(
      id: id ?? this.id,
      name: name ?? this.name,
      balance: balance ?? this.balance,
      role: role ?? this.role,
      assetValue: assetValue ?? this.assetValue,
    );
  }
}

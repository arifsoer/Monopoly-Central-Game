class OwnedProperty {
  final String propertyId;
  final String name;
  final String ownerId;
  final int upgrades; // 0 = none, 1-4 = houses, 5 = hotel
  final int? purchasePrice;

  OwnedProperty({
    required this.propertyId,
    required this.name,
    required this.ownerId,
    required this.upgrades,
    this.purchasePrice,
  });

  factory OwnedProperty.fromMap(Map<String, dynamic> map, String docId) {
    return OwnedProperty(
      propertyId: docId,
      name: map['name'] as String? ?? 'Unnamed Property',
      ownerId: map['ownerId'] as String? ?? '',
      upgrades: (map['upgrades'] as num? ?? 0).toInt(),
      purchasePrice: map['purchasePrice'] as int?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'ownerId': ownerId,
      'upgrades': upgrades,
      if (purchasePrice != null) 'purchasePrice': purchasePrice,
    };
  }
}

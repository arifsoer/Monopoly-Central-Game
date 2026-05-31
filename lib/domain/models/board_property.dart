class BoardProperty {
  final String id;
  final String name;
  final int price;
  final int assetValue;
  final int rent;
  final int rentColorSet;
  final int rentUpgrade1;
  final int rentUpgrade2;
  final int rentUpgrade3;
  final int rentUpgrade4;
  final int rentUpgradeAchievement;
  final int upgradeCost;
  final String type;

  BoardProperty({
    required this.id,
    required this.name,
    required this.price,
    required this.assetValue,
    required this.rent,
    required this.rentColorSet,
    required this.rentUpgrade1,
    required this.rentUpgrade2,
    required this.rentUpgrade3,
    required this.rentUpgrade4,
    required this.rentUpgradeAchievement,
    required this.upgradeCost,
    this.type = 'standard',
  });

  factory BoardProperty.fromMap(Map<String, dynamic> map, String docId) {
    return BoardProperty(
      id: docId,
      name: map['name'] as String? ?? 'Unnamed Property',
      price: (map['price'] as num? ?? 0).toInt(),
      assetValue: (map['assetValue'] as num? ?? 0).toInt(),
      rent: (map['rent'] as num? ?? 0).toInt(),
      rentColorSet: (map['rentColorSet'] as num? ?? 0).toInt(),
      rentUpgrade1: (map['rentUpgrade1'] as num? ?? 0).toInt(),
      rentUpgrade2: (map['rentUpgrade2'] as num? ?? 0).toInt(),
      rentUpgrade3: (map['rentUpgrade3'] as num? ?? 0).toInt(),
      rentUpgrade4: (map['rentUpgrade4'] as num? ?? 0).toInt(),
      rentUpgradeAchievement: (map['rentUpgradeAchievement'] as num? ?? 0).toInt(),
      upgradeCost: (map['upgradeCost'] as num? ?? 0).toInt(),
      type: map['type'] as String? ?? 'standard',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'price': price,
      'assetValue': assetValue,
      'rent': rent,
      'rentColorSet': rentColorSet,
      'rentUpgrade1': rentUpgrade1,
      'rentUpgrade2': rentUpgrade2,
      'rentUpgrade3': rentUpgrade3,
      'rentUpgrade4': rentUpgrade4,
      'rentUpgradeAchievement': rentUpgradeAchievement,
      'upgradeCost': upgradeCost,
      'type': type,
    };
  }

  bool get isUpgradable => type == 'standard';

  int getRailroadRent(int ownedCount) {
    switch (ownedCount) {
      case 1:
        return rent;
      case 2:
        return rentUpgrade1;
      case 3:
        return rentUpgrade2;
      case 4:
        return rentUpgrade3;
      default:
        return rent;
    }
  }

  int getUtilityMultiplier(int ownedCount) {
    switch (ownedCount) {
      case 1:
        return rent;
      case 2:
        return rentUpgrade1;
      default:
        return rent;
    }
  }

  int getRentForUpgradeLevel(int upgrades) {
    switch (upgrades) {
      case 0:
        return rent;
      case 1:
        return rentUpgrade1;
      case 2:
        return rentUpgrade2;
      case 3:
        return rentUpgrade3;
      case 4:
        return rentUpgrade4;
      case 5:
        return rentUpgradeAchievement;
      default:
        return rent;
    }
  }

  String getUpgradeLevelName(int upgrades) {
    if (type == 'railroad') {
      return 'Railroad (No upgrades)';
    }
    if (type == 'utility') {
      return 'Utility (No upgrades)';
    }
    switch (upgrades) {
      case 0:
        return 'Default Rent';
      case 1:
        return '1 House';
      case 2:
        return '2 Houses';
      case 3:
        return '3 Houses';
      case 4:
        return '4 Houses';
      case 5:
        return 'Hotel';
      default:
        return 'Rent';
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/services/game_service.dart';
import '../../domain/models/player.dart';
import '../../domain/models/board_property.dart';
import '../../domain/models/owned_property.dart';
import '../components/nfc_auth_dialog.dart';
import '../components/transaction_history_list.dart';
import 'leaderboard_page.dart';

class CardModeDashboardPage extends ConsumerStatefulWidget {
  final String roomId;
  final String? boardThemeId;

  const CardModeDashboardPage({
    super.key,
    required this.roomId,
    this.boardThemeId,
  });

  @override
  ConsumerState<CardModeDashboardPage> createState() =>
      _CardModeDashboardPageState();
}

class _CardModeDashboardPageState extends ConsumerState<CardModeDashboardPage> {
  Future<void> _checkPlayer() async {
    final uid = await NfcAuthDialog.show(
      context,
      title: 'Check Player',
      instruction: 'Tap Player\'s Card...',
    );
    if (uid == null) return;

    if (!mounted) return;

    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final player = playersList.where((p) => p.id == uid).firstOrNull;

    if (player == null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Unregistered card!')));
      }
      return;
    }

    // Fetch owned properties for this player
    final allOwned =
        ref.read(ownedPropertiesProvider(widget.roomId)).value ?? [];
    final playerProperties = allOwned.where((p) => p.ownerId == uid).toList();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('${player.name}\'s Details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Balance: \$${player.balance}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'Asset Value: \$${player.assetValue}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 16),
            const Text(
              'Owned Properties:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (playerProperties.isEmpty)
              const Text('None')
            else
              ...playerProperties.map(
                (p) => Text('- ${p.name} (Lvl ${p.upgrades})'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _buyProperty() async {
    final themeId = widget.boardThemeId;
    BoardProperty? selectedProperty;

    if (themeId == null) {
      String manualName = '';
      int manualPrice = 0;
      await showDialog(
        context: context,
        builder: (context) {
          final nameController = TextEditingController();
          final priceController = TextEditingController();
          return AlertDialog(
            title: const Text('Buy Property (Manual)'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Property Name'),
                ),
                TextField(
                  controller: priceController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Purchase Price'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  manualName = nameController.text.trim();
                  manualPrice = int.tryParse(priceController.text) ?? 0;
                  if (manualName.isNotEmpty && manualPrice > 0) {
                    selectedProperty = BoardProperty(
                      id: 'manual_${DateTime.now().millisecondsSinceEpoch}',
                      name: manualName,
                      type: 'manual',
                      price: manualPrice,
                      assetValue: (manualPrice * 0.5).round(),
                      rent: 0,
                      rentColorSet: 0,
                      rentUpgrade1: 0,
                      rentUpgrade2: 0,
                      rentUpgrade3: 0,
                      rentUpgrade4: 0,
                      rentUpgradeAchievement: 0,
                      upgradeCost: 0,
                    );
                    Navigator.pop(context);
                  }
                },
                child: const Text('Next'),
              ),
            ],
          );
        }
      );
    } else {
      final allProperties =
          ref.read(boardPropertiesProvider(themeId)).value ?? [];
      final allOwned =
          ref.read(ownedPropertiesProvider(widget.roomId)).value ?? [];
      final ownedIds = allOwned.map((p) => p.propertyId).toSet();
      final unownedProperties = allProperties
          .where((p) => !ownedIds.contains(p.id))
          .toList();

    await showDialog(
      context: context,
      builder: (context) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (context, setState) {
            final filtered = unownedProperties
                .where(
                  (p) =>
                      p.name.toLowerCase().contains(searchQuery.toLowerCase()),
                )
                .toList();
            return AlertDialog(
              title: const Text('Select Property to Buy'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'Search Property',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (val) => setState(() => searchQuery = val),
                    ),
                    const SizedBox(height: 16),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final prop = filtered[index];
                          return ListTile(
                            title: Text(prop.name),
                            subtitle: Text('Price: \$${prop.price}'),
                            onTap: () {
                              selectedProperty = prop;
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    );
    }

    if (selectedProperty == null) return;

    // 2. Tap buyer's card
    final uid = await NfcAuthDialog.show(
      context,
      title: 'Buy ${selectedProperty!.name}',
      instruction: 'Tap Buyer\'s Card to pay \$${selectedProperty!.price}...',
    );
    if (uid == null) return;

    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final player = playersList.where((p) => p.id == uid).firstOrNull;

    if (player == null) return _showError('Unregistered card!');

    if (player.balance < selectedProperty!.price) {
      return _showError('Insufficient funds!');
    }

    try {
      await ref
          .read(gameServiceProvider)
          .buyProperty(
            roomId: widget.roomId,
            playerId: player.id,
            property: selectedProperty!,
          );
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Purchase Successful!')));
    } catch (e) {
      _showError('Error: $e');
    }
  }

  Future<void> _chargeRent() async {
    final themeId = widget.boardThemeId;

    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final regularPlayers = playersList
        .where((p) => p.role != 'Banker')
        .toList();
    final allOwned =
        ref.read(ownedPropertiesProvider(widget.roomId)).value ?? [];
    final allProperties = themeId != null ?
        (ref.read(boardPropertiesProvider(themeId)).value ?? []) : <BoardProperty>[];

    Player? landlord;
    OwnedProperty? selectedOwnedProperty;
    int? finalAmount;
    String note = 'Rent Payment';

    await showDialog(
      context: context,
      builder: (context) {
        final amountController = TextEditingController();

        return StatefulBuilder(
          builder: (context, setState) {
            final landlordProps = landlord == null
                ? <OwnedProperty>[]
                : allOwned.where((p) => p.ownerId == landlord!.id).toList();

            return AlertDialog(
              title: const Text('Charge Rent'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Player>(
                      decoration: const InputDecoration(
                        labelText: 'Select Landlord',
                      ),
                      items: regularPlayers
                          .map(
                            (p) =>
                                DropdownMenuItem(value: p, child: Text(p.name)),
                          )
                          .toList(),
                      onChanged: (val) {
                        setState(() {
                          landlord = val;
                          selectedOwnedProperty = null;
                        });
                      },
                    ),
                    if (landlord != null && themeId != null) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<OwnedProperty>(
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select Property',
                        ),
                        initialValue: selectedOwnedProperty,
                        items: landlordProps
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text(
                                  '${p.name} (Lv. ${p.upgrades})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          setState(() {
                            selectedOwnedProperty = val;
                            if (val != null) {
                              final bp = allProperties
                                  .where((p) => p.id == val.propertyId)
                                  .firstOrNull;
                              if (bp != null) {
                                int amt = 0;
                                if (bp.type == 'railroad') {
                                  final railroadsOwned = landlordProps
                                      .where(
                                        (p) => allProperties.any(
                                          (ap) =>
                                              ap.id == p.propertyId &&
                                              ap.type == 'railroad',
                                        ),
                                      )
                                      .length;
                                  amt = bp.getRailroadRent(railroadsOwned);
                                } else if (bp.type == 'utility') {
                                  amt = bp.getUtilityMultiplier(1);
                                } else {
                                  amt = bp.getRentForUpgradeLevel(val.upgrades);
                                }
                                amountController.text = amt.toString();
                              }
                            }
                          });
                        },
                      ),
                    ],
                    if ((landlord != null && themeId == null) || selectedOwnedProperty != null) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: amountController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Rent Amount to Charge',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: (themeId != null && selectedOwnedProperty == null)
                      ? null
                      : () {
                          finalAmount = int.tryParse(amountController.text);
                          if (selectedOwnedProperty != null) {
                            note = 'Rent for ${selectedOwnedProperty!.name}';
                          }
                          Navigator.pop(context);
                        },
                  child: const Text('Next'),
                ),
              ],
            );
          },
        );
      },
    );

    if (landlord == null ||
        (themeId != null && selectedOwnedProperty == null) ||
        finalAmount == null ||
        finalAmount! <= 0)
      return;

    // 3. Tap Tenant's Card
    final uid = await NfcAuthDialog.show(
      context,
      title: 'Pay Rent',
      instruction:
          'Tap Tenant\'s Card to pay \$$finalAmount to ${landlord!.name}...',
    );
    if (uid == null) return;

    final tenant = playersList.where((p) => p.id == uid).firstOrNull;
    if (tenant == null) return _showError('Unregistered card!');
    if (tenant.id == landlord!.id)
      return _showError('Cannot pay rent to yourself!');

    if (tenant.balance < finalAmount!) return _showError('Insufficient funds!');

    try {
      await ref
          .read(gameServiceProvider)
          .executeTransaction(
            roomId: widget.roomId,
            fromId: tenant.id,
            toId: landlord!.id,
            amount: finalAmount!,
            type: 'RENT',
            note: note,
          );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rent Paid Successfully!')),
        );
    } catch (e) {
      _showError('Error: $e');
    }
  }

  Future<void> _upgradeProperty() async {
    final themeId = widget.boardThemeId;
    if (themeId == null) return _showError('No board theme selected');

    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final regularPlayers = playersList
        .where((p) => p.role != 'Banker')
        .toList();
    final allOwned =
        ref.read(ownedPropertiesProvider(widget.roomId)).value ?? [];
    final allProperties =
        ref.read(boardPropertiesProvider(themeId)).value ?? [];

    Player? selectedPlayer;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final playerOwnedProps = selectedPlayer == null
                ? <OwnedProperty>[]
                : allOwned
                      .where((p) => p.ownerId == selectedPlayer!.id)
                      .toList();

            return AlertDialog(
              title: const Text('Manage Upgrades'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Player>(
                      decoration: const InputDecoration(
                        labelText: 'Select Player',
                      ),
                      items: regularPlayers
                          .map(
                            (p) =>
                                DropdownMenuItem(value: p, child: Text(p.name)),
                          )
                          .toList(),
                      onChanged: (val) {
                        setState(() {
                          selectedPlayer = val;
                        });
                      },
                    ),
                    if (selectedPlayer != null) ...[
                      const SizedBox(height: 16),
                      if (playerOwnedProps.isEmpty)
                        const Text(
                          'This player owns no properties.',
                          style: TextStyle(color: Colors.grey),
                        )
                      else
                        Flexible(
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: playerOwnedProps.length,
                            itemBuilder: (context, index) {
                              final ownedProp = playerOwnedProps[index];
                              final bp = allProperties
                                  .where((p) => p.id == ownedProp.propertyId)
                                  .firstOrNull;
                              if (bp == null) return const SizedBox.shrink();

                              final isFullyUpgraded = ownedProp.upgrades >= 5;
                              final isUpgradable = bp.isUpgradable;

                              return Card(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                child: ListTile(
                                  title: Text(ownedProp.name),
                                  subtitle: Text(
                                    isUpgradable
                                        ? 'Lvl: ${ownedProp.upgrades} | Cost: \$${bp.upgradeCost}'
                                        : 'Type: ${bp.type.toUpperCase()}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: !isUpgradable
                                      ? const Chip(
                                          label: Text(
                                            'N/A',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                          backgroundColor: Colors.grey,
                                        )
                                      : isFullyUpgraded
                                      ? const Chip(label: Text('MAX'))
                                      : ElevatedButton.icon(
                                          icon: const Icon(
                                            Icons.arrow_upward,
                                            size: 16,
                                          ),
                                          label: const Text('Upgrade'),
                                          style: ElevatedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            backgroundColor:
                                                AppTheme.accentGold,
                                            foregroundColor: Colors.black,
                                          ),
                                          onPressed: () {
                                            Navigator.pop(context, ownedProp);
                                          },
                                        ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    ).then((selectedPropToUpgrade) async {
      if (selectedPropToUpgrade == null ||
          selectedPropToUpgrade is! OwnedProperty)
        return;

      final bp = allProperties.firstWhere(
        (p) => p.id == selectedPropToUpgrade.propertyId,
      );

      // Tap owner's card to confirm upgrade
      final uid = await NfcAuthDialog.show(
        context,
        title: 'Confirm Upgrade',
        instruction:
            'Tap ${selectedPlayer!.name}\'s Card to pay \$${bp.upgradeCost}...',
      );
      if (uid == null) return;
      if (uid != selectedPlayer!.id)
        return _showError('Card does not belong to ${selectedPlayer!.name}!');

      if (selectedPlayer!.balance < bp.upgradeCost) {
        return _showError('Insufficient funds!');
      }

      try {
        await ref
            .read(gameServiceProvider)
            .upgradeProperty(
              roomId: widget.roomId,
              playerId: selectedPlayer!.id,
              propertyId: selectedPropToUpgrade.propertyId,
              propertyName: selectedPropToUpgrade.name,
              cost: bp.upgradeCost,
              currentUpgrades: selectedPropToUpgrade.upgrades,
            );
        if (mounted)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Upgrade Successful!')));
      } catch (e) {
        _showError('Error: $e');
      }
    });
  }

  Future<void> _customTax() async {
    int? amount;
    String? note;
    await showDialog(
      context: context,
      builder: (context) {
        final amountController = TextEditingController();
        final noteController = TextEditingController();
        return AlertDialog(
          title: const Text('Tax / Deduction'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: 'Amount'),
                autofocus: true,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(hintText: 'Note (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                amount = int.tryParse(amountController.text);
                note = noteController.text.trim();
                Navigator.pop(context);
              },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (amount == null || amount! <= 0) return;

    final uid = await NfcAuthDialog.show(
      context,
      title: 'Tax Deduction',
      instruction: 'Tap Payer\'s Card to deduct \$$amount...',
    );
    if (uid == null) return;

    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final payer = playersList.where((p) => p.id == uid).firstOrNull;
    if (payer == null) return _showError('Unregistered card!');

    try {
      await ref
          .read(gameServiceProvider)
          .executeTransaction(
            roomId: widget.roomId,
            fromId: payer.id,
            toId: 'BANK',
            amount: amount!,
            type: 'TAX',
            note: note != null && note!.isNotEmpty ? note! : 'Tax Deduction',
          );
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Deduction Successful!')));
    } catch (e) {
      _showError('Error: $e');
    }
  }

  Future<void> _passGo() async {
    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final regularPlayers = playersList
        .where((p) => p.role != 'Banker')
        .toList();

    if (regularPlayers.isEmpty) {
      return _showError('No active players to receive Pass GO reward!');
    }

    Player? selectedPlayer;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Pass GO'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select the player to receive the Pass GO reward:'),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<Player>(
                    decoration: const InputDecoration(
                      labelText: 'Select Player',
                    ),
                    items: regularPlayers
                        .map(
                          (p) =>
                              DropdownMenuItem(value: p, child: Text(p.name)),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => selectedPlayer = val),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: selectedPlayer == null
                      ? null
                      : () => Navigator.pop(context),
                  child: const Text('Send'),
                ),
              ],
            );
          },
        );
      },
    );

    if (selectedPlayer == null) return;

    try {
      await ref.read(gameServiceProvider).passGo(widget.roomId, selectedPlayer!.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Pass GO Reward Sent to ${selectedPlayer!.name}!')));
      }
    } catch (e) {
      _showError('Error: $e');
    }
  }

  Future<void> _transferMoney() async {
    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final regularPlayers = playersList
        .where((p) => p.role != 'Banker')
        .toList();

    Player? receiver;
    int? amount;
    String? note;

    await showDialog(
      context: context,
      builder: (context) {
        final amountController = TextEditingController();
        final noteController = TextEditingController();
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Transfer Money'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<Player>(
                    decoration: const InputDecoration(
                      labelText: 'Select Receiver',
                    ),
                    items: regularPlayers
                        .map(
                          (p) =>
                              DropdownMenuItem(value: p, child: Text(p.name)),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => receiver = val),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'Amount'),
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(hintText: 'Note (optional)'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    amount = int.tryParse(amountController.text);
                    note = noteController.text.trim();
                    Navigator.pop(context);
                  },
                  child: const Text('Next'),
                ),
              ],
            );
          },
        );
      },
    );

    if (receiver == null || amount == null || amount! <= 0) return;

    final uid = await NfcAuthDialog.show(
      context,
      title: 'Transfer Money',
      instruction:
          'Tap Sender\'s Card to send \$$amount to ${receiver!.name}...',
    );
    if (uid == null) return;

    final sender = playersList.where((p) => p.id == uid).firstOrNull;
    if (sender == null) return _showError('Unregistered card!');

    if (sender.id == receiver!.id)
      return _showError('Cannot transfer to self!');

    if (sender.balance < amount!) {
      return _showError('Insufficient funds!');
    }

    try {
      await ref
          .read(gameServiceProvider)
          .executeTransaction(
            roomId: widget.roomId,
            fromId: sender.id,
            toId: receiver!.id,
            amount: amount!,
            type: 'TRANSFER',
            note: note != null && note!.isNotEmpty ? note! : 'Player Transfer',
          );
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Transfer Successful!')));
    } catch (e) {
      _showError('Error: $e');
    }
  }

  Future<void> _bankTransferToPlayer() async {
    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final regularPlayers = playersList
        .where((p) => p.role != 'Banker')
        .toList();

    Player? receiver;
    int? amount;
    String? note;

    await showDialog(
      context: context,
      builder: (context) {
        final amountController = TextEditingController();
        final noteController = TextEditingController();
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Bank Transfer (Manual)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<Player>(
                    decoration: const InputDecoration(
                      labelText: 'Select Receiver',
                    ),
                    items: regularPlayers
                        .map(
                          (p) =>
                              DropdownMenuItem(value: p, child: Text(p.name)),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => receiver = val),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'Amount'),
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(hintText: 'Note (optional)'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    amount = int.tryParse(amountController.text);
                    note = noteController.text.trim();
                    Navigator.pop(context);
                  },
                  child: const Text('Transfer'),
                ),
              ],
            );
          },
        );
      },
    );

    if (receiver == null || amount == null || amount! <= 0) return;

    try {
      await ref
          .read(gameServiceProvider)
          .executeTransaction(
            roomId: widget.roomId,
            fromId: 'BANK',
            toId: receiver!.id,
            amount: amount!,
            type: 'BANK_TRANSFER',
            note: note != null && note!.isNotEmpty ? note! : 'Bank Transfer',
          );
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Bank Transfer Successful!')));
    } catch (e) {
      _showError('Error: $e');
    }
  }

  Future<void> _sellProperty() async {
    final themeId = widget.boardThemeId;
    final playersList = ref.read(playersProvider(widget.roomId)).value ?? [];
    final regularPlayers = playersList
        .where((p) => p.role != 'Banker')
        .toList();
    final allOwned =
        ref.read(ownedPropertiesProvider(widget.roomId)).value ?? [];
    final allProperties = themeId != null ?
        (ref.read(boardPropertiesProvider(themeId)).value ?? []) : <BoardProperty>[];

    Player? selectedPlayer;
    OwnedProperty? selectedOwnedProperty;
    int? refundVal;
    int? assetVal;

    await showDialog(
      context: context,
      builder: (context) {
        final refundController = TextEditingController();
        final assetController = TextEditingController();

        return StatefulBuilder(
          builder: (context, setState) {
            final playerOwnedProps = selectedPlayer == null
                ? <OwnedProperty>[]
                : allOwned.where((p) => p.ownerId == selectedPlayer!.id).toList();

            return AlertDialog(
              title: const Text('Sell Property'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Player>(
                      decoration: const InputDecoration(
                        labelText: 'Select Player',
                      ),
                      items: regularPlayers
                          .map(
                            (p) =>
                                DropdownMenuItem(value: p, child: Text(p.name)),
                          )
                          .toList(),
                      onChanged: (val) {
                        setState(() {
                          selectedPlayer = val;
                          selectedOwnedProperty = null;
                        });
                      },
                    ),
                    if (selectedPlayer != null) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<OwnedProperty>(
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select Owned Property',
                        ),
                        initialValue: selectedOwnedProperty,
                        items: playerOwnedProps
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text(
                                  '${p.name} (Lv. ${p.upgrades})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          setState(() {
                            selectedOwnedProperty = val;
                            if (val != null) {
                              if (val.purchasePrice != null) {
                                refundVal = (val.purchasePrice! / 2).round();
                                assetVal = (val.purchasePrice! / 2).round(); // approximation if no theme, for theme we can pull exact asset value
                              }

                              final bp = allProperties
                                  .where((p) => p.id == val.propertyId)
                                  .firstOrNull;
                              if (bp != null) {
                                refundVal = (bp.price / 2).round();
                                assetVal = bp.assetValue;
                              }

                              if (refundVal != null) {
                                refundController.text = refundVal.toString();
                              }
                              if (assetVal != null) {
                                assetController.text = assetVal.toString();
                              }
                            }
                          });
                        },
                      ),
                    ],
                    if (selectedOwnedProperty != null) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: refundController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Refund Amount',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: assetController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Asset Value to Deduct',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: selectedOwnedProperty == null
                      ? null
                      : () {
                          refundVal = int.tryParse(refundController.text);
                          assetVal = int.tryParse(assetController.text);
                          Navigator.pop(context);
                        },
                  child: const Text('Next'),
                ),
              ],
            );
          },
        );
      },
    );

    if (selectedPlayer == null ||
        selectedOwnedProperty == null ||
        refundVal == null ||
        assetVal == null)
      return;

    // Tap Owner's Card
    final uid = await NfcAuthDialog.show(
      context,
      title: 'Confirm Sale',
      instruction: 'Tap ${selectedPlayer!.name}\'s Card to confirm selling ${selectedOwnedProperty!.name} for \$$refundVal...',
    );
    if (uid == null) return;
    if (uid != selectedPlayer!.id) return _showError('Card does not belong to ${selectedPlayer!.name}!');

    try {
      await ref
          .read(gameServiceProvider)
          .sellProperty(
            roomId: widget.roomId,
            playerId: selectedPlayer!.id,
            propertyId: selectedOwnedProperty!.propertyId,
            propertyName: selectedOwnedProperty!.name,
            refundAmount: refundVal!,
            assetValueToDeduct: assetVal!,
          );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Property Sold Successfully!')),
        );
    } catch (e) {
      _showError('Error: $e');
    }
  }

  void _confirmEndGame(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End Game?'),
        content: const Text(
          'This will end the game for all players. This action cannot be undone. You will be redirected to the leaderboard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(context); // close the confirm dialog
              try {
                await ref.read(gameServiceProvider).endGame(widget.roomId);
              } catch (e) {
                _showError('Error ending game: $e');
              }
            },
            child: const Text('End Game'),
          ),
        ],
      ),
    );
  }

  void _showGameEndedDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Game Ended'),
          content: const Text('The banker has ended this game session.'),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => LeaderboardPage(
                      roomId: widget.roomId,
                      currency:
                          ref
                              .read(gameSessionProvider(widget.roomId))
                              .value
                              ?.currency ??
                          '\$',
                    ),
                  ),
                  (route) => false,
                );
              },
              child: const Text('View Leaderboard'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(gameSessionProvider(widget.roomId), (previous, next) {
      final session = next.value;
      final prevStatus = previous?.value?.status;
      if (session != null && session.status == 'END' && prevStatus != 'END') {
        _showGameEndedDialog(context, ref);
      }
    });

    // Active-watch these providers so that Riverpod initializes and maintains
    // the Firestore streams, pre-caching the values synchronously for the NFC transaction buttons.
    ref.watch(gameSessionProvider(widget.roomId));
    ref.watch(playersProvider(widget.roomId));
    ref.watch(ownedPropertiesProvider(widget.roomId));
    if (widget.boardThemeId != null) {
      ref.watch(boardPropertiesProvider(widget.boardThemeId!));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Banker Terminal (Card Mode)'),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.exit_to_app),
            tooltip: 'End Game',
            onPressed: () => _confirmEndGame(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 7,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  const Text(
                    'NFC Actions',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                  const SizedBox(height: 32),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 1.2,
                    children: [
                      _buildActionCard(
                        icon: Icons.person_search,
                        label: 'Check Player',
                        color: Colors.blueAccent,
                        onTap: _checkPlayer,
                      ),
                      _buildActionCard(
                        icon: Icons.real_estate_agent,
                        label: 'Buy Property',
                        color: Colors.green,
                        onTap: _buyProperty,
                      ),
                      _buildActionCard(
                        icon: Icons.payments,
                        label: 'Charge Rent',
                        color: Colors.orange,
                        onTap: _chargeRent,
                      ),
                      _buildActionCard(
                        icon: Icons.upgrade,
                        label: 'Upgrade Property',
                        color: Colors.purple,
                        onTap: _upgradeProperty,
                      ),
                      _buildActionCard(
                        icon: Icons.money_off,
                        label: 'Tax / Deduct',
                        color: Colors.red,
                        onTap: _customTax,
                      ),
                      _buildActionCard(
                        icon: Icons.monetization_on,
                        label: 'Pass GO',
                        color: Colors.amber,
                        onTap: _passGo,
                      ),
                      _buildActionCard(
                        icon: Icons.send_to_mobile,
                        label: 'Transfer Money',
                        color: Colors.teal,
                        onTap: _transferMoney,
                      ),
                      _buildActionCard(
                        icon: Icons.account_balance,
                        label: 'Bank Transfer',
                        color: Colors.indigo,
                        onTap: _bankTransferToPlayer,
                      ),
                      _buildActionCard(
                        icon: Icons.sell,
                        label: 'Sell Property',
                        color: Colors.deepOrange,
                        onTap: _sellProperty,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 12.0,
            ),
            alignment: Alignment.centerLeft,
            child: const Text(
              'Recent Transactions',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryBlue,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: TransactionHistoryList(roomId: widget.roomId, limit: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 48, color: color),
              const SizedBox(height: 12),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

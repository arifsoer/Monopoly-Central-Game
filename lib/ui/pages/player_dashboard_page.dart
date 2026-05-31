import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/services/game_service.dart';
import '../components/responsive_wrapper.dart';
import '../components/transaction_history_list.dart';
import 'qr_scan_page.dart';
import 'home_page.dart';
import '../../domain/models/owned_property.dart';
import 'leaderboard_page.dart';
import '../../domain/models/board_property.dart';

class PlayerDashboardPage extends ConsumerStatefulWidget {
  final String roomId;

  const PlayerDashboardPage({super.key, required this.roomId});

  @override
  ConsumerState<PlayerDashboardPage> createState() =>
      _PlayerDashboardPageState();
}

class _PlayerDashboardPageState extends ConsumerState<PlayerDashboardPage> {
  bool _isBalanceVisible = false;

  void _showOwnedPropertiesDialog(
    BuildContext context,
    String? themeId,
    String currency,
    String playerId,
  ) {
    showDialog(
      context: context,
      builder: (context) {
        return Consumer(
          builder: (context, ref, child) {
            final propertiesAsync = themeId != null ? ref.watch(boardPropertiesProvider(themeId)) : const AsyncValue.data(<BoardProperty>[]);
            final ownedPropsAsync = ref.watch(
              ownedPropertiesProvider(widget.roomId),
            );

            return propertiesAsync.when(
              data: (allProps) {
                return ownedPropsAsync.when(
                  data: (ownedProps) {
                    final myProperties = ownedProps
                        .where((p) => p.ownerId == playerId)
                        .toList();

                    return AlertDialog(
                      title: const Text('My Owned Properties'),
                      content: SizedBox(
                        width: MediaQuery.of(context).size.width > 600
                            ? 450
                            : double.maxFinite,
                        child: myProperties.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24.0),
                                child: Center(
                                  child: Text(
                                    'You do not own any properties yet.',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                ),
                              )
                            : ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight:
                                      MediaQuery.of(context).size.height * 0.5,
                                ),
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: myProperties.length,
                                  itemBuilder: (context, index) {
                                    final owned = myProperties[index];
                                    final staticProp = allProps
                                        .where((p) => p.id == owned.propertyId)
                                        .firstOrNull;

                                    int rent = 0;
                                    String rentStr = '';
                                    String upgradeName = '';

                                    if (staticProp != null) {
                                      final isRailroad =
                                          staticProp.type == 'railroad';
                                      final isUtility =
                                          staticProp.type == 'utility';

                                      if (isRailroad) {
                                        final ownedRailroadsCount = myProperties
                                            .where((p) {
                                              final s = allProps
                                                  .where(
                                                    (prop) =>
                                                        prop.id == p.propertyId,
                                                  )
                                                  .firstOrNull;
                                              return s?.type == 'railroad';
                                            })
                                            .length;
                                        rent = staticProp.getRailroadRent(
                                          ownedRailroadsCount,
                                        );
                                        rentStr = '$currency$rent';
                                        upgradeName =
                                            '$ownedRailroadsCount Owned';
                                      } else if (isUtility) {
                                        final ownedUtilitiesCount = myProperties
                                            .where((p) {
                                              final s = allProps
                                                  .where(
                                                    (prop) =>
                                                        prop.id == p.propertyId,
                                                  )
                                                  .firstOrNull;
                                              return s?.type == 'utility';
                                            })
                                            .length;
                                        final multiplier = staticProp
                                            .getUtilityMultiplier(
                                              ownedUtilitiesCount,
                                            );
                                        rentStr = '${multiplier}x Dice';
                                        upgradeName =
                                            '$ownedUtilitiesCount Owned';
                                      } else {
                                        rent = staticProp.getRentForUpgradeLevel(
                                          owned.upgrades,
                                        );
                                        rentStr = '$currency$rent';
                                        upgradeName = staticProp
                                            .getUpgradeLevelName(owned.upgrades);
                                      }
                                    }

                                    return Card(
                                      margin: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: ListTile(
                                        title: Text(owned.name),
                                        subtitle: Text(
                                          'Purchase Price: $currency${owned.purchasePrice ?? staticProp?.price ?? 0}\nAsset Value: $currency${staticProp?.assetValue ?? (owned.purchasePrice != null ? (owned.purchasePrice!/2).round() : 0)}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: staticProp == null ? null : Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              'Rent: $rentStr',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Text(
                                              upgradeName,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: owned.upgrades == 5
                                                    ? Colors.red
                                                    : Colors.grey,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ],
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, st) => Text('Error loading owned props: $e'),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => Text('Error loading static properties: $e'),
            );
          },
        );
      },
    );
  }

  void _showReceiveRentDialog(
    BuildContext context,
    String? themeId,
    String currency,
    String playerId,
  ) {
    OwnedProperty? selectedOwnedProperty;
    int? diceRoll;
    int? customUtilityAmount;
    final diceController = TextEditingController();
    final customAmountController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Consumer(
              builder: (context, ref, child) {
                final propertiesAsync = themeId != null ? ref.watch(
                  boardPropertiesProvider(themeId),
                ) : const AsyncValue.data(<BoardProperty>[]);
                final ownedPropsAsync = ref.watch(
                  ownedPropertiesProvider(widget.roomId),
                );

                return propertiesAsync.when(
                  data: (allProps) {
                    return ownedPropsAsync.when(
                      data: (ownedProps) {
                        final myProperties = ownedProps
                            .where((p) => p.ownerId == playerId)
                            .toList();

                        final isSelectedUtility =
                            selectedOwnedProperty != null &&
                            allProps
                                    .where(
                                      (p) =>
                                          p.id ==
                                          selectedOwnedProperty!.propertyId,
                                    )
                                    .firstOrNull
                                    ?.type ==
                                'utility';

                        return AlertDialog(
                          title: const Text('Receive Rent'),
                          content: SizedBox(
                            width: MediaQuery.of(context).size.width > 600
                                ? 400
                                : double.maxFinite,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (myProperties.isEmpty && themeId != null)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      vertical: 24.0,
                                    ),
                                    child: Text(
                                      'You do not own any properties to charge rent on.',
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                  )
                                else if (themeId != null) ...[
                                  DropdownButtonFormField<OwnedProperty>(
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Select Your Property',
                                    ),
                                    value: selectedOwnedProperty,
                                    items: myProperties.map((p) {
                                      final staticProp = allProps
                                          .where(
                                            (prop) => prop.id == p.propertyId,
                                          )
                                          .firstOrNull;
                                      final typeLabel =
                                          staticProp?.type == 'standard'
                                          ? 'Lv. ${p.upgrades}'
                                          : staticProp?.type.toUpperCase() ??
                                                '';
                                      return DropdownMenuItem(
                                        value: p,
                                        child: Text(
                                          '${p.name} ($typeLabel)',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (val) {
                                      setState(() {
                                        selectedOwnedProperty = val;
                                        diceRoll = null;
                                        customUtilityAmount = null;
                                        diceController.clear();
                                        customAmountController.clear();
                                      });
                                    },
                                  ),
                                  if (selectedOwnedProperty != null) ...[
                                    const SizedBox(height: 16),
                                    Builder(
                                      builder: (context) {
                                        final staticProp = allProps
                                            .where(
                                              (p) =>
                                                  p.id ==
                                                  selectedOwnedProperty!
                                                      .propertyId,
                                            )
                                            .firstOrNull;
                                        if (staticProp == null) {
                                          return const SizedBox.shrink();
                                        }

                                        final isRailroad =
                                            staticProp.type == 'railroad';
                                        final isUtility =
                                            staticProp.type == 'utility';

                                        if (isUtility) {
                                          final ownedUtilitiesCount =
                                              myProperties.where((p) {
                                                final s = allProps
                                                    .where(
                                                      (prop) =>
                                                          prop.id ==
                                                          p.propertyId,
                                                    )
                                                    .firstOrNull;
                                                return s?.type == 'utility';
                                              }).length;
                                          final multiplier = staticProp
                                              .getUtilityMultiplier(
                                                ownedUtilitiesCount,
                                              );

                                          return Column(
                                            children: [
                                              TextField(
                                                controller: diceController,
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration: InputDecoration(
                                                  labelText:
                                                      'Dice Roll (Multiplier: ${multiplier}x)',
                                                  hintText: 'e.g. 7 or 8',
                                                ),
                                                onChanged: (val) {
                                                  setState(() {
                                                    final dice = int.tryParse(
                                                      val,
                                                    );
                                                    diceRoll = dice;
                                                    if (dice != null) {
                                                      customUtilityAmount =
                                                          dice * multiplier;
                                                      customAmountController
                                                              .text =
                                                          customUtilityAmount
                                                              .toString();
                                                    } else {
                                                      customUtilityAmount =
                                                          null;
                                                      customAmountController
                                                          .clear();
                                                    }
                                                  });
                                                },
                                              ),
                                              const SizedBox(height: 12),
                                              TextField(
                                                controller:
                                                    customAmountController,
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration: const InputDecoration(
                                                  labelText:
                                                      'Or Enter Exact Rent Amount',
                                                  hintText: 'e.g. 70',
                                                ),
                                                onChanged: (val) {
                                                  setState(() {
                                                    customUtilityAmount =
                                                        int.tryParse(val);
                                                  });
                                                },
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'Calculated Rent: $currency${customUtilityAmount ?? 0}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 20,
                                                  color: Colors.green,
                                                ),
                                              ),
                                            ],
                                          );
                                        }

                                        if (isRailroad) {
                                          final ownedRailroadsCount =
                                              myProperties.where((p) {
                                                final s = allProps
                                                    .where(
                                                      (prop) =>
                                                          prop.id ==
                                                          p.propertyId,
                                                    )
                                                    .firstOrNull;
                                                return s?.type == 'railroad';
                                              }).length;
                                          final rentAmount = staticProp
                                              .getRailroadRent(
                                                ownedRailroadsCount,
                                              );

                                          return Column(
                                            children: [
                                              Text(
                                                'Calculated Rent: $currency$rentAmount',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 20,
                                                  color: Colors.green,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Based on: $ownedRailroadsCount Railroads Owned',
                                                style: const TextStyle(
                                                  color: Colors.grey,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          );
                                        }

                                        final rentAmount = staticProp
                                            .getRentForUpgradeLevel(
                                              selectedOwnedProperty!.upgrades,
                                            );
                                        final upgradeName = staticProp
                                            .getUpgradeLevelName(
                                              selectedOwnedProperty!.upgrades,
                                            );

                                        return Column(
                                          children: [
                                            Text(
                                              'Calculated Rent: $currency$rentAmount',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 20,
                                                color: Colors.green,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Based on upgrade level: $upgradeName',
                                              style: const TextStyle(
                                                color: Colors.grey,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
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
                              onPressed:
                                  (selectedOwnedProperty == null ||
                                      (isSelectedUtility &&
                                          customUtilityAmount == null))
                                  ? null
                                  : () {
                                      final staticProp = allProps
                                          .where(
                                            (p) =>
                                                p.id ==
                                                selectedOwnedProperty!
                                                    .propertyId,
                                          )
                                          .firstOrNull;
                                      if (staticProp != null) {
                                        int rentAmount = 0;
                                        String note = '';

                                        if (staticProp.type == 'utility') {
                                          final ownedUtilitiesCount =
                                              myProperties.where((p) {
                                                final s = allProps
                                                    .where(
                                                      (prop) =>
                                                          prop.id ==
                                                          p.propertyId,
                                                    )
                                                    .firstOrNull;
                                                return s?.type == 'utility';
                                              }).length;
                                          final multiplier = staticProp
                                              .getUtilityMultiplier(
                                                ownedUtilitiesCount,
                                              );

                                          rentAmount = customUtilityAmount ?? 0;
                                          note =
                                              'Rent for ${selectedOwnedProperty!.name} (Dice: ${diceRoll ?? "Manual"}, ${multiplier}x multiplier)';
                                        } else if (staticProp.type ==
                                            'railroad') {
                                          final ownedRailroadsCount =
                                              myProperties.where((p) {
                                                final s = allProps
                                                    .where(
                                                      (prop) =>
                                                          prop.id ==
                                                          p.propertyId,
                                                    )
                                                    .firstOrNull;
                                                return s?.type == 'railroad';
                                              }).length;
                                          rentAmount = staticProp
                                              .getRailroadRent(
                                                ownedRailroadsCount,
                                              );
                                          note =
                                              'Rent for ${selectedOwnedProperty!.name} ($ownedRailroadsCount Owned)';
                                        } else {
                                          rentAmount = staticProp
                                              .getRentForUpgradeLevel(
                                                selectedOwnedProperty!.upgrades,
                                              );
                                          final upgradeName = staticProp
                                              .getUpgradeLevelName(
                                                selectedOwnedProperty!.upgrades,
                                              );
                                          note =
                                              'Rent for ${selectedOwnedProperty!.name} ($upgradeName)';
                                        }

                                        Navigator.pop(context);
                                        _showQrCodeDialog(
                                          context,
                                          playerId,
                                          rentAmount,
                                          note,
                                        );
                                      }
                                    },
                              child: const Text('Generate Rent QR'),
                            ),
                          ],
                        );
                      },
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, st) => Text('Error loading owned props: $e'),
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, st) => Text('Error loading static properties: $e'),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showReceiveMoneyDialog(
    BuildContext context,
    String playerId,
    String currency,
  ) {
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Receive Money'),
          content: SizedBox(
            width: MediaQuery.of(context).size.width > 600
                ? 400
                : double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    prefixText: currency,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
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
            ElevatedButton(
              onPressed: () {
                final amount = int.tryParse(amountController.text) ?? 0;
                if (amount > 0) {
                  Navigator.pop(context);
                  _showQrCodeDialog(
                    context,
                    playerId,
                    amount,
                    noteController.text,
                  );
                }
              },
              child: const Text('Generate QR'),
            ),
          ],
        );
      },
    );
  }

  void _showQrCodeDialog(
    BuildContext context,
    String playerId,
    int amount,
    String note,
  ) {
    final qrData = jsonEncode({
      'gameId': widget.roomId,
      'to': playerId,
      'amount': amount,
      'type': 'PAY_RENT',
      'note': note,
    });

    final openTime = DateTime.now();

    showDialog(
      context: context,
      builder: (context) {
        return Consumer(
          builder: (context, ref, child) {
            final transactionsAsync = ref.watch(
              transactionsProvider(widget.roomId),
            );

            return transactionsAsync.when(
              data: (logs) {
                bool isSuccess = false;
                for (final log in logs) {
                  final isRecent = log.timestamp.isAfter(
                    openTime.subtract(const Duration(seconds: 10)),
                  );
                  if (isRecent) {
                    if (log.toId == playerId &&
                        log.amount == amount &&
                        log.type == 'PAY_RENT' &&
                        log.note == note) {
                      isSuccess = true;
                      break;
                    }
                  }
                }

                return AlertDialog(
                  title: Text(
                    isSuccess ? 'Payment Successful!' : 'Scan to Pay Me',
                  ),
                  content: SizedBox(
                    width: MediaQuery.of(context).size.width > 600
                        ? 400
                        : double.maxFinite,
                    child: isSuccess
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 80,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Success!',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text('Amount: $amount'),
                              if (note.isNotEmpty) Text('Note: $note'),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Amount: $amount\nNote: $note',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              Container(
                                color: Colors.white,
                                padding: const EdgeInsets.all(16),
                                child: QrImageView(
                                  data: qrData,
                                  version: QrVersions.auto,
                                  size: 200.0,
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Close this once the player has paid.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(isSuccess ? 'Done' : 'Close'),
                    ),
                  ],
                );
              },
              loading: () => const SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, st) => Text('Error: $e'),
            );
          },
        );
      },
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

  void _confirmLeaveGame(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave Game?'),
        content: const Text('You can rejoin later with the same balance.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await ref.read(gameServiceProvider).leaveGame();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const HomePage()),
                  (route) => false,
                );
              }
            },
            child: const Text('Leave'),
          ),
        ],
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

    final sessionAsync = ref.watch(gameSessionProvider(widget.roomId));
    final playersAsync = ref.watch(playersProvider(widget.roomId));

    return ResponsiveWrapper(
      child: Scaffold(
        appBar: AppBar(
          title: Text('Room: ${widget.roomId}'),
          backgroundColor: AppTheme.primaryBlue,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              icon: const Icon(Icons.exit_to_app),
              tooltip: 'Leave Game',
              onPressed: () => _confirmLeaveGame(context, ref),
            ),
          ],
        ),
        body: sessionAsync.when(
          data: (session) {
            if (session == null)
              return const Center(child: Text('Game Session not found'));

            return playersAsync.when(
              data: (players) {
                // Find the current player's data by looking up their device ID
                return FutureBuilder<String>(
                  future: ref.read(authServiceProvider).getDeviceId(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData)
                      return const Center(child: CircularProgressIndicator());
                    final deviceId = snapshot.data!;

                    final player = players.firstWhere(
                      (p) => p.id == deviceId,
                      orElse: () => throw Exception('Player not found in room'),
                    );

                    return Column(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Center(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    player.name,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.displayLarge,
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 32,
                                          vertical: 24,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            50,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppTheme.primaryBlue
                                                  .withValues(alpha: 0.15),
                                              blurRadius: 20,
                                              spreadRadius: 2,
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          children: [
                                            const Text(
                                              'On Hand Cash',
                                              style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              _isBalanceVisible
                                                  ? formatMoney(
                                                      player.balance,
                                                      session.currency,
                                                    )
                                                  : '${session.currency} ***',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .displayLarge
                                                  ?.copyWith(
                                                    color: Colors.green[700],
                                                    fontSize: 56,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      IconButton(
                                        icon: Icon(
                                          _isBalanceVisible
                                              ? Icons.visibility_off
                                              : Icons.visibility,
                                          color: Colors.grey,
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _isBalanceVisible =
                                                !_isBalanceVisible;
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 24),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.primaryBlue
                                              .withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          'Net Worth: ${_isBalanceVisible ? formatMoney(player.netWorth, session.currency) : "***"}',
                                          style: const TextStyle(
                                            color: AppTheme.primaryBlue,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.accentGold.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.cases_rounded,
                                              color: Colors.orange,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _isBalanceVisible
                                                  ? formatMoney(
                                                      player.assetValue,
                                                      session.currency,
                                                    )
                                                  : "***",
                                              style: TextStyle(
                                                color: Colors.orange[900],
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 48),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      ElevatedButton.icon(
                                        onPressed: () =>
                                            _showReceiveMoneyDialog(
                                              context,
                                              player.id,
                                              session.currency,
                                            ),
                                        icon: const Icon(Icons.download),
                                        label: const Text('Receive Money'),
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                            vertical: 14,
                                          ),
                                        ),
                                      ),
                                      ElevatedButton.icon(
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => QrScanPage(
                                                roomId: widget.roomId,
                                                currentUserId: deviceId,
                                              ),
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.qr_code_scanner),
                                        label: const Text('QR Scan'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppTheme.accentGold,
                                          foregroundColor: AppTheme.textDark,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                            vertical: 14,
                                          ),
                                        ),
                                      ),
                                      ElevatedButton.icon(
                                        onPressed: () => _showReceiveRentDialog(
                                          context,
                                          session.boardThemeId,
                                          session.currency,
                                          player.id,
                                        ),
                                        icon: const Icon(Icons.key),
                                        label: const Text('Receive Rent'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                            vertical: 14,
                                          ),
                                        ),
                                      ),
                                      ElevatedButton.icon(
                                        onPressed: () =>
                                            _showOwnedPropertiesDialog(
                                              context,
                                              session.boardThemeId,
                                              session.currency,
                                              player.id,
                                            ),
                                        icon: const Icon(Icons.home_work),
                                        label: const Text('Properties'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.teal,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                            vertical: 14,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: 1, thickness: 1),
                        Expanded(
                          flex: 2,
                          child: Container(
                            color: Colors.grey[50],
                            child: TransactionHistoryList(
                              roomId: widget.roomId,
                              filterPlayerId: deviceId,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => Center(child: Text('Error: $e')),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) => Center(child: Text('Error: $e')),
        ),
      ),
    );
  }
}

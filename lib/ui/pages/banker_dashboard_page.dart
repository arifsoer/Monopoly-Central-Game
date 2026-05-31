import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/services/game_service.dart';
import '../components/player_card.dart';
import '../components/responsive_wrapper.dart';
import '../components/transaction_history_list.dart';
import 'leaderboard_page.dart';
import '../../domain/models/board_property.dart';
import '../../domain/models/owned_property.dart';
import '../../domain/models/player.dart';

class BankerDashboardPage extends ConsumerStatefulWidget {
  final String roomId;

  const BankerDashboardPage({super.key, required this.roomId});

  @override
  ConsumerState<BankerDashboardPage> createState() =>
      _BankerDashboardPageState();
}

class _BankerDashboardPageState extends ConsumerState<BankerDashboardPage> {
  bool _isBalanceVisible = false;

  void _showPayDialog(
    BuildContext context,
    WidgetRef ref,
    String toId,
    String playerName,
    String currency,
  ) {
    final amountController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Pay $playerName'),
          content: SizedBox(
            width: MediaQuery.of(context).size.width > 600
                ? 400
                : double.maxFinite,
            child: TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: currency,
              ),
              autofocus: true,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final amount = int.tryParse(amountController.text) ?? 0;
                if (amount > 0) {
                  final authService = ref.read(authServiceProvider);
                  final deviceId = await authService.getDeviceId();

                  await ref
                      .read(gameServiceProvider)
                      .executeTransaction(
                        roomId: widget.roomId,
                        fromId: deviceId, // Banker's ID
                        toId: toId,
                        amount: amount,
                        type: 'BANK_TRANSFER',
                      );
                  HapticFeedback.mediumImpact();
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Pay'),
            ),
          ],
        );
      },
    );
  }

  void _showTransactionDialog(
    BuildContext context,
    String type,
    String currency,
  ) {
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    String title = 'Request Payment';
    if (type == 'BUY_PROPERTY') title = 'Buy Property';
    if (type == 'SELL_PROPERTY') title = 'Sell Property';
    if (type == 'PAY_TAX') title = 'Tax Payment';

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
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
                    labelText: 'Property Name / Note',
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
                  _showQrCodeDialog(context, amount, type, noteController.text);
                }
              },
              child: const Text('Generate QR'),
            ),
          ],
        );
      },
    );
  }

  void _showBuyPropertyDialog(
    BuildContext context,
    String? themeId,
    String currency,
  ) {
    BoardProperty? selectedProperty;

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
                        // Exclude owned properties from other players
                        final ownedIds = ownedProps
                            .map((p) => p.propertyId)
                            .toSet();
                        final availableProps = allProps
                            .where((p) => !ownedIds.contains(p.id))
                            .toList();

                        return AlertDialog(
                          title: const Text('Buy Property'),
                          content: SizedBox(
                            width: MediaQuery.of(context).size.width > 600
                                ? 400
                                : double.maxFinite,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Autocomplete<BoardProperty>(
                                  displayStringForOption: (prop) =>
                                      '${prop.name} ($currency${prop.price})',
                                  optionsBuilder: (textEditingValue) {
                                    if (textEditingValue.text.isEmpty) {
                                      return availableProps;
                                    }
                                    return availableProps.where(
                                      (prop) =>
                                          prop.name.toLowerCase().contains(
                                            textEditingValue.text.toLowerCase(),
                                          ),
                                    );
                                  },
                                  onSelected: (prop) =>
                                      setState(() => selectedProperty = prop),
                                  fieldViewBuilder:
                                      (
                                        context,
                                        textEditingController,
                                        focusNode,
                                        onFieldSubmitted,
                                      ) {
                                        return TextField(
                                          controller: textEditingController,
                                          focusNode: focusNode,
                                          decoration: const InputDecoration(
                                            labelText: 'Search Property Name',
                                            hintText: 'Type to filter...',
                                          ),
                                        );
                                      },
                                ),
                                if (selectedProperty != null) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    'Purchase Price: $currency${selectedProperty!.price}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    'Asset Value: $currency${selectedProperty!.assetValue}',
                                    style: const TextStyle(color: Colors.grey),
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
                              onPressed:
                                  (selectedProperty == null ||
                                      selectedProperty!.name.isEmpty ||
                                      selectedProperty!.price <= 0)
                                  ? null
                                  : () {
                                      Navigator.pop(context);
                                      _showQrCodeDialog(
                                        context,
                                        selectedProperty!.price,
                                        'BUY_PROPERTY',
                                        'Bought ${selectedProperty!.name}',
                                        property: selectedProperty,
                                      );
                                    },
                              child: const Text('Generate QR'),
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
                  error: (e, st) => Text('Error loading theme properties: $e'),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showSellPropertyDialog(
    BuildContext pageContext,
    String? themeId,
    String currency,
    List<Player> players,
  ) {
    String? selectedPlayerId;
    OwnedProperty? selectedOwnedProperty;

    showDialog(
      context: pageContext,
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
                        // Properties owned by the selected player
                        final playerOwnedProps = ownedProps
                            .where((p) => p.ownerId == selectedPlayerId)
                            .toList();

                        return AlertDialog(
                          title: const Text('Sell Property'),
                          content: SizedBox(
                            width: MediaQuery.of(context).size.width > 600
                                ? 400
                                : double.maxFinite,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DropdownButtonFormField<String>(
                                  decoration: const InputDecoration(
                                    labelText: 'Select Player',
                                  ),
                                  initialValue: selectedPlayerId,
                                  items: players
                                      .map(
                                        (p) => DropdownMenuItem(
                                          value: p.id,
                                          child: Text(p.name),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (val) {
                                    setState(() {
                                      selectedPlayerId = val;
                                      selectedOwnedProperty = null;
                                    });
                                  },
                                ),
                                if (selectedPlayerId != null) ...[
                                  const SizedBox(height: 16),
                                  DropdownButtonFormField<OwnedProperty>(
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Select Owned Property',
                                    ),
                                    initialValue: selectedOwnedProperty,
                                    items: playerOwnedProps.map((p) {
                                      return DropdownMenuItem(
                                        value: p,
                                        child: Text(
                                          '${p.name} (Lv. ${p.upgrades})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (val) => setState(
                                      () => selectedOwnedProperty = val,
                                    ),
                                  ),
                                ],
                                if (selectedOwnedProperty != null) ...[
                                  const SizedBox(height: 16),
                                  Builder(
                                    builder: (context) {
                                      int refundVal = 0;
                                      int assetVal = 0;

                                      if (selectedOwnedProperty!
                                              .purchasePrice !=
                                          null) {
                                        refundVal =
                                            (selectedOwnedProperty!
                                                        .purchasePrice! /
                                                    2)
                                                .round();
                                        assetVal =
                                            (selectedOwnedProperty!
                                                        .purchasePrice! /
                                                    2)
                                                .round(); // approximation
                                      }

                                      final staticProp = allProps
                                          .where(
                                            (p) =>
                                                p.id ==
                                                selectedOwnedProperty!
                                                    .propertyId,
                                          )
                                          .firstOrNull;

                                      if (staticProp != null) {
                                        refundVal = (staticProp.price / 2)
                                            .round();
                                        assetVal = staticProp.assetValue;
                                      }

                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Refund Amount (50%): $currency$refundVal',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                          ),
                                          Text(
                                            'Deduct Asset Value: $currency$assetVal',
                                            style: const TextStyle(
                                              color: Colors.red,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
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
                              onPressed:
                                  (selectedPlayerId == null ||
                                      selectedOwnedProperty == null)
                                  ? null
                                  : () {
                                      int refundVal = 0;
                                      int assetVal = 0;

                                      if (selectedOwnedProperty!
                                              .purchasePrice !=
                                          null) {
                                        refundVal =
                                            (selectedOwnedProperty!
                                                        .purchasePrice! /
                                                    2)
                                                .round();
                                        assetVal =
                                            (selectedOwnedProperty!
                                                        .purchasePrice! /
                                                    2)
                                                .round();
                                      }

                                      final staticProp = allProps
                                          .where(
                                            (p) =>
                                                p.id ==
                                                selectedOwnedProperty!
                                                    .propertyId,
                                          )
                                          .firstOrNull;
                                      if (staticProp != null) {
                                        refundVal = (staticProp.price / 2)
                                            .round();
                                        assetVal = staticProp.assetValue;
                                      }

                                      final qrPayload = jsonEncode({
                                        'gameId': widget.roomId,
                                        'roomId': widget.roomId,
                                        'type': 'SELL_PROPERTY',
                                        'playerId': selectedPlayerId!,
                                        'propertyId':
                                            selectedOwnedProperty!.propertyId,
                                        'propertyName':
                                            selectedOwnedProperty!.name,
                                        'amount': refundVal,
                                        'assetValue': assetVal,
                                      });

                                      Navigator.pop(
                                        context,
                                      ); // Close the selector dialog

                                      showDialog(
                                        context: pageContext,
                                        builder: (qrContext) {
                                          return Consumer(
                                            builder: (dialogCtx, ref, child) {
                                              final ownedPropsAsync = ref.watch(
                                                ownedPropertiesProvider(
                                                  widget.roomId,
                                                ),
                                              );

                                              return ownedPropsAsync.when(
                                                data: (ownedProps) {
                                                  final hasProperty = ownedProps
                                                      .any(
                                                        (p) =>
                                                            p.propertyId ==
                                                            selectedOwnedProperty!
                                                                .propertyId,
                                                      );
                                                  final isSuccess =
                                                      !hasProperty;

                                                  return AlertDialog(
                                                    title: Text(
                                                      isSuccess
                                                          ? 'Sale Successful!'
                                                          : 'Sell ${selectedOwnedProperty!.name}',
                                                    ),
                                                    content: SizedBox(
                                                      width: 280,
                                                      child: isSuccess
                                                          ? Column(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                const Icon(
                                                                  Icons
                                                                      .check_circle,
                                                                  color: Colors
                                                                      .green,
                                                                  size: 80,
                                                                ),
                                                                const SizedBox(
                                                                  height: 16,
                                                                ),
                                                                Text(
                                                                  'Success!',
                                                                  style: Theme.of(dialogCtx)
                                                                      .textTheme
                                                                      .titleLarge
                                                                      ?.copyWith(
                                                                        fontWeight:
                                                                            FontWeight.bold,
                                                                        color: Colors
                                                                            .green,
                                                                      ),
                                                                ),
                                                                const SizedBox(
                                                                  height: 8,
                                                                ),
                                                                Text(
                                                                  'Successfully sold ${selectedOwnedProperty!.name}!',
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                ),
                                                                const SizedBox(
                                                                  height: 8,
                                                                ),
                                                                Text(
                                                                  'Refund Amount: $currency$refundVal',
                                                                ),
                                                              ],
                                                            )
                                                          : Column(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Text(
                                                                  'Ask the owner to scan this QR code to confirm and receive $currency$refundVal refund.',
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                ),
                                                                const SizedBox(
                                                                  height: 16,
                                                                ),
                                                                Container(
                                                                  color: Colors
                                                                      .white,
                                                                  padding:
                                                                      const EdgeInsets.all(
                                                                        16,
                                                                      ),
                                                                  child: SizedBox(
                                                                    width: 180,
                                                                    height: 180,
                                                                    child: QrImageView(
                                                                      data:
                                                                          qrPayload,
                                                                      version:
                                                                          QrVersions
                                                                              .auto,
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  height: 16,
                                                                ),
                                                                const Text(
                                                                  'Only the property owner can scan and sell.',
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        12,
                                                                    color: Colors
                                                                        .grey,
                                                                    fontStyle:
                                                                        FontStyle
                                                                            .italic,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                    ),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              qrContext,
                                                            ),
                                                        child: Text(
                                                          isSuccess
                                                              ? 'Done'
                                                              : 'Close',
                                                        ),
                                                      ),
                                                    ],
                                                  );
                                                },
                                                loading: () => const SizedBox(
                                                  height: 100,
                                                  child: Center(
                                                    child:
                                                        CircularProgressIndicator(),
                                                  ),
                                                ),
                                                error: (e, st) => Center(
                                                  child: Text('Error: $e'),
                                                ),
                                              );
                                            },
                                          );
                                        },
                                      );
                                    },
                              child: const Text('Sell'),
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
                  error: (e, st) => Text('Error loading theme properties: $e'),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showManagePropertiesDialog(
    BuildContext context,
    String? themeId,
    String currency,
    List<Player> players,
  ) {
    String? selectedPlayerId;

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
                        final playerOwnedProps = ownedProps
                            .where((p) => p.ownerId == selectedPlayerId)
                            .toList();

                        return AlertDialog(
                          title: const Text('Manage Upgrades'),
                          content: SizedBox(
                            width: MediaQuery.of(context).size.width > 600
                                ? 450
                                : double.maxFinite,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DropdownButtonFormField<String>(
                                  decoration: const InputDecoration(
                                    labelText: 'Select Player',
                                  ),
                                  initialValue: selectedPlayerId,
                                  items: players
                                      .map(
                                        (p) => DropdownMenuItem(
                                          value: p.id,
                                          child: Text(p.name),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (val) =>
                                      setState(() => selectedPlayerId = val),
                                ),
                                if (selectedPlayerId != null) ...[
                                  const SizedBox(height: 16),
                                  if (playerOwnedProps.isEmpty)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 24.0,
                                      ),
                                      child: Text(
                                        'This player owns no properties.',
                                        style: TextStyle(color: Colors.grey),
                                      ),
                                    )
                                  else
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxHeight:
                                            MediaQuery.of(context).size.height *
                                            0.4,
                                      ),
                                      child: ListView.builder(
                                        shrinkWrap: true,
                                        itemCount: playerOwnedProps.length,
                                        itemBuilder: (context, index) {
                                          final ownedProp =
                                              playerOwnedProps[index];
                                          final staticProp = allProps
                                              .where(
                                                (p) =>
                                                    p.id ==
                                                    ownedProp.propertyId,
                                              )
                                              .firstOrNull;

                                          final upgradeCost =
                                              staticProp?.upgradeCost ?? 0;
                                          final isFullyUpgraded =
                                              ownedProp.upgrades >= 5;
                                          final isUpgradable =
                                              staticProp?.isUpgradable ?? true;

                                          return Card(
                                            margin: const EdgeInsets.symmetric(
                                              vertical: 4,
                                            ),
                                            child: ListTile(
                                              title: Text(ownedProp.name),
                                              subtitle: Text(
                                                staticProp?.type == 'standard'
                                                    ? 'Level: ${staticProp?.getUpgradeLevelName(ownedProp.upgrades) ?? ownedProp.upgrades}\nUpgrade Cost: $currency$upgradeCost'
                                                    : 'Type: ${staticProp?.type.toUpperCase()}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                              trailing: !isUpgradable
                                                  ? Chip(
                                                      label: Text(
                                                        staticProp?.type ==
                                                                'railroad'
                                                            ? 'RAILROAD'
                                                            : 'UTILITY',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                      backgroundColor:
                                                          Colors.grey,
                                                    )
                                                  : isFullyUpgraded
                                                  ? const Chip(
                                                      label: Text('MAX'),
                                                    )
                                                  : ElevatedButton.icon(
                                                      icon: const Icon(
                                                        Icons.arrow_upward,
                                                        size: 16,
                                                      ),
                                                      label: const Text(
                                                        'Upgrade',
                                                      ),
                                                      style: ElevatedButton.styleFrom(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 8,
                                                            ),
                                                        backgroundColor:
                                                            AppTheme.accentGold,
                                                        foregroundColor:
                                                            Colors.black,
                                                      ),
                                                      onPressed: () {
                                                        final qrPayload = jsonEncode({
                                                          'gameId':
                                                              widget.roomId,
                                                          'roomId':
                                                              widget.roomId,
                                                          'type':
                                                              'UPGRADE_PROPERTY',
                                                          'playerId':
                                                              selectedPlayerId!,
                                                          'propertyId':
                                                              ownedProp
                                                                  .propertyId,
                                                          'propertyName':
                                                              ownedProp.name,
                                                          'amount': upgradeCost,
                                                          'cost': upgradeCost,
                                                          'currentUpgrades':
                                                              ownedProp
                                                                  .upgrades,
                                                        });

                                                        showDialog(
                                                          context: context,
                                                          builder: (qrContext) {
                                                            final parentContext =
                                                                context;
                                                            return Consumer(
                                                              builder:
                                                                  (
                                                                    dialogCtx,
                                                                    ref,
                                                                    child,
                                                                  ) {
                                                                    final ownedPropsAsync = ref.watch(
                                                                      ownedPropertiesProvider(
                                                                        widget
                                                                            .roomId,
                                                                      ),
                                                                    );
                                                                    ownedPropsAsync.whenData((
                                                                      ownedProps,
                                                                    ) {
                                                                      final currentProp = ownedProps.firstWhere(
                                                                        (p) =>
                                                                            p.propertyId ==
                                                                            ownedProp.propertyId,
                                                                        orElse: () =>
                                                                            ownedProp,
                                                                      );
                                                                      if (currentProp
                                                                              .upgrades >
                                                                          ownedProp
                                                                              .upgrades) {
                                                                        WidgetsBinding.instance.addPostFrameCallback((
                                                                          _,
                                                                        ) {
                                                                          if (qrContext
                                                                              .mounted) {
                                                                            Navigator.pop(
                                                                              qrContext,
                                                                            );
                                                                          }
                                                                          if (parentContext
                                                                              .mounted) {
                                                                            Navigator.pop(
                                                                              parentContext,
                                                                            );
                                                                            ScaffoldMessenger.of(
                                                                              parentContext,
                                                                            ).showSnackBar(
                                                                              SnackBar(
                                                                                content: Text(
                                                                                  'Successfully upgraded ${ownedProp.name}!',
                                                                                ),
                                                                                backgroundColor: Colors.green,
                                                                              ),
                                                                            );
                                                                          }
                                                                        });
                                                                      }
                                                                    });

                                                                    return AlertDialog(
                                                                      title: Text(
                                                                        'Upgrade ${ownedProp.name}',
                                                                      ),
                                                                      content: SizedBox(
                                                                        width:
                                                                            280,
                                                                        child: Column(
                                                                          mainAxisSize:
                                                                              MainAxisSize.min,
                                                                          children: [
                                                                            Text(
                                                                              'Ask the owner to scan this QR code to confirm and pay $currency$upgradeCost for the upgrade.',
                                                                              textAlign: TextAlign.center,
                                                                            ),
                                                                            const SizedBox(
                                                                              height: 16,
                                                                            ),
                                                                            Container(
                                                                              color: Colors.white,
                                                                              padding: const EdgeInsets.all(
                                                                                16,
                                                                              ),
                                                                              child: SizedBox(
                                                                                width: 180,
                                                                                height: 180,
                                                                                child: QrImageView(
                                                                                  data: qrPayload,
                                                                                  version: QrVersions.auto,
                                                                                ),
                                                                              ),
                                                                            ),
                                                                            const SizedBox(
                                                                              height: 16,
                                                                            ),
                                                                            const Text(
                                                                              'Only the property owner can scan and pay.',
                                                                              style: TextStyle(
                                                                                fontSize: 12,
                                                                                color: Colors.grey,
                                                                                fontStyle: FontStyle.italic,
                                                                              ),
                                                                            ),
                                                                          ],
                                                                        ),
                                                                      ),
                                                                      actions: [
                                                                        TextButton(
                                                                          onPressed: () => Navigator.pop(
                                                                            qrContext,
                                                                          ),
                                                                          child: const Text(
                                                                            'Close',
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    );
                                                                  },
                                                            );
                                                          },
                                                        );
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
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, st) => Text('Error loading theme properties: $e'),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showQrCodeDialog(
    BuildContext context,
    int amount,
    String type,
    String note, {
    BoardProperty? property,
  }) {
    final Map<String, dynamic> qrMap = {
      'gameId': widget.roomId,
      'to': 'BANK',
      'amount': amount,
      'type': type,
      'note': note,
    };
    if (property != null) {
      qrMap['property'] = {
        'id': property.id,
        'name': property.name,
        'price': property.price,
        'assetValue': property.assetValue,
        'type': property.type,
      };
    }
    final qrData = jsonEncode(qrMap);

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
                    if (type == 'SELL_PROPERTY') {
                      if (log.fromId == 'BANK' &&
                          log.amount == amount &&
                          log.type == type &&
                          log.note == note) {
                        isSuccess = true;
                        break;
                      }
                    } else {
                      if (log.toId == 'BANK' &&
                          log.amount == amount &&
                          log.type == type &&
                          log.note == note) {
                        isSuccess = true;
                        break;
                      }
                    }
                  }
                }

                return AlertDialog(
                  title: Text(
                    isSuccess ? 'Payment Successful!' : 'Scan to Pay Bank',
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
                              Text('Type: $type'),
                              if (note.isNotEmpty) Text('Note: $note'),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Amount: $amount\nType: $type\nNote: $note',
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

  void _confirmEndGame(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End Game?'),
        content: const Text(
          'This will end the game for all players. This action cannot be undone. You will be automatically redirected to the home page.',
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
              await ref.read(gameServiceProvider).endGame(widget.roomId);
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

    final sessionAsync = ref.watch(gameSessionProvider(widget.roomId));
    final playersAsync = ref.watch(playersProvider(widget.roomId));

    return ResponsiveWrapper(
      child: Scaffold(
        appBar: AppBar(
          title: Text('Banker - Room: ${widget.roomId}'),
          backgroundColor: AppTheme.primaryBlue,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              icon: Icon(
                _isBalanceVisible ? Icons.visibility_off : Icons.visibility,
              ),
              tooltip: 'Toggle Values',
              onPressed: () {
                setState(() {
                  _isBalanceVisible = !_isBalanceVisible;
                });
              },
            ),
            IconButton(
              icon: const Icon(Icons.undo),
              tooltip: 'Undo Last Transaction',
              onPressed: () async {
                await ref
                    .read(gameServiceProvider)
                    .undoLastTransaction(widget.roomId);
                HapticFeedback.lightImpact();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Last transaction undone')),
                  );
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.exit_to_app),
              tooltip: 'End Game',
              onPressed: () => _confirmEndGame(context, ref),
            ),
          ],
        ),
        body: sessionAsync.when(
          data: (session) {
            if (session == null) {
              return const Center(child: Text('Game Session not found'));
            }

            return Column(
              children: [
                Expanded(
                  flex: 2,
                  child: playersAsync.when(
                    data: (players) {
                      final regularPlayers = players
                          .where((p) => p.role != 'Banker')
                          .take(8)
                          .toList();

                      final isMobile = MediaQuery.of(context).size.width < 600;
                      return GridView.builder(
                        padding: const EdgeInsets.all(8),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: isMobile ? 1 : 2,
                          childAspectRatio: isMobile ? 4.2 : 2.2,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: regularPlayers.length,
                        itemBuilder: (context, index) {
                          final player = regularPlayers[index];
                          return PlayerCard(
                            player: player,
                            currency: session.currency,
                            isBalanceVisible: _isBalanceVisible,
                            onPassGo: () async {
                              await ref
                                  .read(gameServiceProvider)
                                  .passGo(widget.roomId, player.id);
                              HapticFeedback.heavyImpact();
                            },
                            onPay: () => _showPayDialog(
                              context,
                              ref,
                              player.id,
                              player.name,
                              session.currency,
                            ),
                          );
                        },
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, st) => Center(child: Text('Error: $e')),
                  ),
                ),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 8,
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          _showBuyPropertyDialog(
                            context,
                            session.boardThemeId,
                            session.currency,
                          );
                        },
                        icon: const Icon(Icons.add_home),
                        label: const Text('Buy'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          playersAsync.whenData((players) {
                            final regularPlayers = players
                                .where((p) => p.role != 'Banker')
                                .toList();
                            _showSellPropertyDialog(
                              context,
                              session.boardThemeId,
                              session.currency,
                              regularPlayers,
                            );
                          });
                        },
                        icon: const Icon(Icons.sell),
                        label: const Text('Sell'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentGold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          playersAsync.whenData((players) {
                            final regularPlayers = players
                                .where((p) => p.role != 'Banker')
                                .toList();
                            _showManagePropertiesDialog(
                              context,
                              session.boardThemeId,
                              session.currency,
                              regularPlayers,
                            );
                          });
                        },
                        icon: const Icon(Icons.upgrade),
                        label: const Text('Upgrades'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showTransactionDialog(
                          context,
                          'PAY_TAX',
                          session.currency,
                        ),
                        icon: const Icon(Icons.money_off),
                        label: const Text('Tax'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 1),
                Expanded(
                  flex: 3,
                  child: Container(
                    color: Colors.grey[50],
                    child: TransactionHistoryList(roomId: widget.roomId),
                  ),
                ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) => Center(child: Text('Error: $e')),
        ),
      ),
    );
  }
}

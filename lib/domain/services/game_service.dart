import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/game_session.dart';
import '../models/player.dart';
import '../models/transaction_log.dart';
import '../models/user_model.dart';
import '../models/board_theme.dart';
import '../models/board_property.dart';
import '../models/owned_property.dart';
import 'auth_service.dart';

final authServiceProvider = Provider((ref) => AuthService());

final gameServiceProvider = Provider(
  (ref) => GameService(ref.read(authServiceProvider)),
);

// Stream providers
final gameSessionProvider = StreamProvider.family<GameSession?, String>((
  ref,
  roomId,
) {
  return FirebaseFirestore.instance
      .collection('Games')
      .doc(roomId)
      .snapshots()
      .map((snap) => snap.exists ? GameSession.fromMap(snap.data()!) : null);
});

final playersProvider = StreamProvider.family<List<Player>, String>((
  ref,
  roomId,
) {
  return FirebaseFirestore.instance
      .collection('Games')
      .doc(roomId)
      .collection('Players')
      .snapshots()
      .map(
        (snap) => snap.docs.map((doc) => Player.fromMap(doc.data())).toList(),
      );
});

final transactionsProvider =
    StreamProvider.family<List<TransactionLog>, String>((ref, roomId) {
      return FirebaseFirestore.instance
          .collection('Games')
          .doc(roomId)
          .collection('Transactions')
          .orderBy('timestamp', descending: true)
          .limit(30)
          .snapshots()
          .map(
            (snap) => snap.docs
                .map((doc) => TransactionLog.fromMap(doc.data(), doc.id))
                .toList(),
          );
    });

final boardThemesProvider = StreamProvider<List<BoardTheme>>((ref) {
  return FirebaseFirestore.instance
      .collection('BoardThemes')
      .snapshots()
      .map((snap) => snap.docs
          .map((doc) => BoardTheme.fromMap(doc.data(), doc.id))
          .toList());
});

final boardPropertiesProvider =
    StreamProvider.family<List<BoardProperty>, String>((ref, themeId) {
  return FirebaseFirestore.instance
      .collection('BoardThemes')
      .doc(themeId)
      .collection('Properties')
      .snapshots()
      .map((snap) => snap.docs
          .map((doc) => BoardProperty.fromMap(doc.data(), doc.id))
          .toList());
});

final ownedPropertiesProvider =
    StreamProvider.family<List<OwnedProperty>, String>((ref, roomId) {
  return FirebaseFirestore.instance
      .collection('Games')
      .doc(roomId)
      .collection('Properties')
      .snapshots()
      .map((snap) => snap.docs
          .map((doc) => OwnedProperty.fromMap(doc.data(), doc.id))
          .toList());
});

class GameService {
  final AuthService _authService;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  GameService(this._authService);

  Future<String> createGame({
    required String currency,
    required int passGoAmount,
    required String mode,
    required String bankerName,
    required int startingAmount,
    String? boardThemeId,
  }) async {
    await _authService.signInAnonymously();
    final deviceId = await _authService.getDeviceId();

    // Generate simple room code (e.g., 4-6 chars)
    final roomId = DateTime.now().millisecondsSinceEpoch.toString().substring(
      7,
    );

    final session = GameSession(
      roomId: roomId,
      currency: currency,
      passGoAmount: passGoAmount,
      mode: mode,
      status: 'WAITING',
      startingAmount: startingAmount,
      boardThemeId: boardThemeId,
    );

    final banker = Player(
      id: deviceId,
      name: bankerName,
      balance:
          1500, // Not really used for Banker, but kept for model consistency
      role: 'Banker',
    );

    final user = UserModel(
      id: deviceId,
      name: bankerName,
      isActive: true,
      activeGameId: roomId,
    );

    final batch = _db.batch();

    // 1. Create Room
    final roomRef = _db.collection('Games').doc(roomId);
    batch.set(roomRef, session.toMap());

    // 2. Add Banker to room (though hidden from UI lists usually)
    final playerRef = roomRef.collection('Players').doc(deviceId);
    batch.set(playerRef, banker.toMap());

    // 3. Update global Users collection
    final userRef = _db.collection('Users').doc(deviceId);
    batch.set(userRef, user.toMap());

    await batch.commit();

    return roomId;
  }

  Future<void> joinGame(String roomId, String playerName) async {
    await _authService.signInAnonymously();
    final deviceId = await _authService.getDeviceId();

    final roomRef = _db.collection('Games').doc(roomId);
    final roomSnap = await roomRef.get();

    if (!roomSnap.exists) {
      throw Exception("Room not found");
    }

    final playerRef = roomRef.collection('Players').doc(deviceId);
    final playerSnap = await playerRef.get();

    final batch = _db.batch();

    if (!playerSnap.exists) {
      final startingAmount = roomSnap.data()?['startingAmount'] as int? ?? 1500;
      final player = Player(
        id: deviceId,
        name: playerName,
        balance: startingAmount,
        role: 'Player',
      );
      batch.set(playerRef, player.toMap());
    }

    // Update global Users collection
    final user = UserModel(
      id: deviceId,
      name: playerName,
      isActive: true,
      activeGameId: roomId,
    );
    final userRef = _db.collection('Users').doc(deviceId);
    batch.set(userRef, user.toMap());

    await batch.commit();
  }

  Future<void> registerNfcPlayer(String roomId, String playerName, String nfcUid) async {
    final roomRef = _db.collection('Games').doc(roomId);
    final roomSnap = await roomRef.get();

    if (!roomSnap.exists) {
      throw Exception("Room not found");
    }

    final startingAmount = roomSnap.data()?['startingAmount'] as int? ?? 1500;
    
    // We use the NFC UID as the document ID for the player
    final playerRef = roomRef.collection('Players').doc(nfcUid);
    final playerSnap = await playerRef.get();

    if (playerSnap.exists) {
      throw Exception("Card already registered to a player.");
    }

    final player = Player(
      id: nfcUid,
      name: playerName,
      balance: startingAmount,
      role: 'Player',
    );
    
    await playerRef.set(player.toMap());
  }

  Future<void> startGame(String roomId) async {
    await _db.collection('Games').doc(roomId).update({'status': 'IN_PROGRESS'});
  }

  Future<void> endGame(String roomId) async {
    await _db.collection('Games').doc(roomId).update({'status': 'END'});
  }

  Future<UserModel?> getCurrentUser() async {
    final deviceId = await _authService.getDeviceId();
    final doc = await _db.collection('Users').doc(deviceId).get();
    if (doc.exists) {
      return UserModel.fromMap(doc.data()!);
    }
    return null;
  }

  Future<GameSession?> getGameSession(String roomId) async {
    final doc = await _db.collection('Games').doc(roomId).get();
    if (doc.exists && doc.data() != null) {
      return GameSession.fromMap(doc.data()!);
    }
    return null;
  }

  Future<String?> getPlayerRole(String roomId) async {
    final deviceId = await _authService.getDeviceId();
    final doc = await _db.collection('Games').doc(roomId).collection('Players').doc(deviceId).get();
    if (doc.exists) {
      return doc.data()?['role'] as String?;
    }
    return null;
  }

  Future<void> leaveGame() async {
    final deviceId = await _authService.getDeviceId();
    await _db.collection('Users').doc(deviceId).update({
      'activeGameId': null,
      'isActive': false,
    });
  }

  Future<void> executeTransaction({
    required String roomId,
    required String fromId,
    required String toId,
    required int amount,
    String type = 'TRANSFER',
    String? note,
  }) async {
    if (amount <= 0) return;

    final roomRef = _db.collection('Games').doc(roomId);

    await _db.runTransaction((transaction) async {
      DocumentSnapshot<Map<String, dynamic>>? senderSnap;
      DocumentSnapshot<Map<String, dynamic>>? receiverSnap;
      DocumentReference<Map<String, dynamic>>? senderRef;
      DocumentReference<Map<String, dynamic>>? receiverRef;

      // 1. PERFORM ALL READS FIRST
      if (fromId != 'BANK') {
        senderRef = roomRef.collection('Players').doc(fromId);
        senderSnap = await transaction.get(senderRef);
        if (!senderSnap.exists) {
          throw Exception("Sender not found");
        }
      }

      if (toId != 'BANK') {
        receiverRef = roomRef.collection('Players').doc(toId);
        receiverSnap = await transaction.get(receiverRef);
        if (!receiverSnap.exists) {
          throw Exception("Receiver not found");
        }
      }

      // 2. VALIDATE & CALCULATE
      int? newSenderBalance;
      int? newSenderAsset;
      if (senderSnap != null) {
        final senderBalance = senderSnap.data()?['balance'] as int? ?? 0;
        final senderAsset = senderSnap.data()?['assetValue'] as int? ?? 0;
        
        // Allow banker to have negative balance if needed, but not regular players.
        if (senderBalance < amount && senderSnap.data()?['role'] != 'Banker') {
          throw Exception("Insufficient funds");
        }

        newSenderAsset = senderAsset;
        if (type == 'BUY_PROPERTY') {
          newSenderAsset += (amount / 2).round();
        }
        newSenderBalance = senderBalance - amount;
      }

      int? newReceiverBalance;
      int? newReceiverAsset;
      if (receiverSnap != null) {
        final receiverBalance = receiverSnap.data()?['balance'] as int? ?? 0;
        final receiverAsset = receiverSnap.data()?['assetValue'] as int? ?? 0;

        newReceiverAsset = receiverAsset;
        if (type == 'SELL_PROPERTY') {
          newReceiverAsset -= amount;
        }
        newReceiverBalance = receiverBalance + amount;
      }

      // 3. PERFORM ALL WRITES
      if (senderRef != null && newSenderBalance != null && newSenderAsset != null) {
        transaction.update(senderRef, {
          'balance': newSenderBalance,
          'assetValue': newSenderAsset,
        });
      }

      if (receiverRef != null && newReceiverBalance != null && newReceiverAsset != null) {
        transaction.update(receiverRef, {
          'balance': newReceiverBalance,
          'assetValue': newReceiverAsset,
        });
      }

      final logRef = roomRef.collection('Transactions').doc();
      final log = TransactionLog(
        fromId: fromId,
        toId: toId,
        amount: amount,
        type: type,
        note: note,
        timestamp: DateTime.now(),
      );
      transaction.set(logRef, log.toMap());
    });
  }

  Future<void> passGo(String roomId, String playerId) async {
    final roomRef = _db.collection('Games').doc(roomId);
    final roomSnap = await roomRef.get();

    if (!roomSnap.exists) return;
    final passGoAmount = roomSnap.data()?['passGoAmount'] as int? ?? 200;

    await _db.runTransaction((transaction) async {
      final playerRef = roomRef.collection('Players').doc(playerId);
      final playerSnap = await transaction.get(playerRef);

      if (!playerSnap.exists) return;

      final currentBalance = playerSnap.data()?['balance'] as int? ?? 0;
      transaction.update(playerRef, {'balance': currentBalance + passGoAmount});

      final logRef = roomRef.collection('Transactions').doc();
      final log = TransactionLog(
        fromId: 'BANK',
        toId: playerId,
        amount: passGoAmount,
        type: 'PASS_GO',
        note: 'Pass GO Reward',
        timestamp: DateTime.now(),
      );
      transaction.set(logRef, log.toMap());
    });
  }

  Future<void> undoLastTransaction(String roomId) async {
    final roomRef = _db.collection('Games').doc(roomId);

    // Find the latest transaction
    final logsSnap = await roomRef
        .collection('Transactions')
        .orderBy('timestamp', descending: true)
        .limit(1)
        .get();

    if (logsSnap.docs.isEmpty) return;

    final lastLogDoc = logsSnap.docs.first;
    final lastLog = TransactionLog.fromMap(lastLogDoc.data(), lastLogDoc.id);

    await _db.runTransaction((transaction) async {
      // Delete the log
      transaction.delete(roomRef.collection('Transactions').doc(lastLogDoc.id));

      // Reverse amounts
      if (lastLog.fromId != 'BANK') {
        final senderRef = roomRef.collection('Players').doc(lastLog.fromId);
        final senderSnap = await transaction.get(senderRef);
        if (senderSnap.exists) {
          final senderBalance = senderSnap.data()?['balance'] as int? ?? 0;
          transaction.update(senderRef, {
            'balance': senderBalance + lastLog.amount,
          });
        }
      }

      if (lastLog.toId != 'BANK') {
        final receiverRef = roomRef.collection('Players').doc(lastLog.toId);
        final receiverSnap = await transaction.get(receiverRef);
        if (receiverSnap.exists) {
          final receiverBalance = receiverSnap.data()?['balance'] as int? ?? 0;
          transaction.update(receiverRef, {
            'balance': receiverBalance - lastLog.amount,
          });
        }
      }
    });
  }

  Future<void> buyProperty({
    required String roomId,
    required String playerId,
    required BoardProperty property,
  }) async {
    final roomRef = _db.collection('Games').doc(roomId);

    await _db.runTransaction((transaction) async {
      final playerRef = roomRef.collection('Players').doc(playerId);
      final playerSnap = await transaction.get(playerRef);

      if (!playerSnap.exists) {
        throw Exception('Player not found.');
      }

      final balance = playerSnap.data()?['balance'] as int? ?? 0;
      final assetValue = playerSnap.data()?['assetValue'] as int? ?? 0;

      if (balance < property.price) {
        throw Exception('Insufficient balance to buy property.');
      }

      // Deduct balance, increase assetValue
      transaction.update(playerRef, {
        'balance': balance - property.price,
        'assetValue': assetValue + property.assetValue,
      });

      // Write owned property document
      final propRef = roomRef.collection('Properties').doc(property.id);
      transaction.set(propRef, {
        'name': property.name,
        'ownerId': playerId,
        'upgrades': 0,
        'purchasePrice': property.price,
      });

      // Write Transaction Log
      final logRef = roomRef.collection('Transactions').doc();
      final log = TransactionLog(
        fromId: playerId,
        toId: 'BANK',
        amount: property.price,
        type: 'BUY_PROPERTY',
        note: 'Bought ${property.name}',
        timestamp: DateTime.now(),
      );
      transaction.set(logRef, log.toMap());
    });
  }

  Future<void> sellProperty({
    required String roomId,
    required String playerId,
    required String propertyId,
    required String propertyName,
    required int refundAmount,
    required int assetValueToDeduct,
  }) async {
    final roomRef = _db.collection('Games').doc(roomId);

    await _db.runTransaction((transaction) async {
      final playerRef = roomRef.collection('Players').doc(playerId);
      final playerSnap = await transaction.get(playerRef);

      if (!playerSnap.exists) {
        throw Exception('Player not found.');
      }

      final balance = playerSnap.data()?['balance'] as int? ?? 0;
      final assetValue = playerSnap.data()?['assetValue'] as int? ?? 0;

      // Add refund to balance, deduct assetValue
      transaction.update(playerRef, {
        'balance': balance + refundAmount,
        'assetValue': (assetValue - assetValueToDeduct).clamp(0, double.infinity).toInt(),
      });

      // Delete owned property document
      final propRef = roomRef.collection('Properties').doc(propertyId);
      transaction.delete(propRef);

      // Write Transaction Log
      final logRef = roomRef.collection('Transactions').doc();
      final log = TransactionLog(
        fromId: 'BANK',
        toId: playerId,
        amount: refundAmount,
        type: 'SELL_PROPERTY',
        note: 'Sold ${propertyName}',
        timestamp: DateTime.now(),
      );
      transaction.set(logRef, log.toMap());
    });
  }

  Future<void> upgradeProperty({
    required String roomId,
    required String playerId,
    required String propertyId,
    required String propertyName,
    required int cost,
    required int currentUpgrades,
  }) async {
    final roomRef = _db.collection('Games').doc(roomId);

    await _db.runTransaction((transaction) async {
      final playerRef = roomRef.collection('Players').doc(playerId);
      final playerSnap = await transaction.get(playerRef);

      if (!playerSnap.exists) {
        throw Exception('Player not found.');
      }

      final balance = playerSnap.data()?['balance'] as int? ?? 0;
      final assetValue = playerSnap.data()?['assetValue'] as int? ?? 0;

      if (balance < cost) {
        throw Exception('Insufficient balance to upgrade property.');
      }

      final nextUpgrades = currentUpgrades + 1;
      if (nextUpgrades > 5) {
        throw Exception('Property already fully upgraded.');
      }

      // Deduct balance, increase assetValue by half the upgrade cost
      transaction.update(playerRef, {
        'balance': balance - cost,
        'assetValue': assetValue + (cost / 2).round(),
      });

      // Update property upgrades
      final propRef = roomRef.collection('Properties').doc(propertyId);
      transaction.update(propRef, {
        'upgrades': nextUpgrades,
      });

      // Write Transaction Log
      final logRef = roomRef.collection('Transactions').doc();
      final log = TransactionLog(
        fromId: playerId,
        toId: 'BANK',
        amount: cost,
        type: 'UPGRADE_PROPERTY',
        note: 'Upgraded ${propertyName} to Level ${nextUpgrades}',
        timestamp: DateTime.now(),
      );
      transaction.set(logRef, log.toMap());
    });
  }
}

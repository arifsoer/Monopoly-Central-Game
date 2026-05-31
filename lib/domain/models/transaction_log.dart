import 'package:cloud_firestore/cloud_firestore.dart';

class TransactionLog {
  final String? id;
  final String fromId;
  final String toId;
  final int amount;
  final String type;
  final String? note;
  final DateTime timestamp;

  TransactionLog({
    this.id,
    required this.fromId,
    required this.toId,
    required this.amount,
    required this.type,
    this.note,
    required this.timestamp,
  });

  factory TransactionLog.fromMap(Map<String, dynamic> data, String docId) {
    return TransactionLog(
      id: docId,
      fromId: data['fromId'] ?? '',
      toId: data['toId'] ?? '',
      amount: data['amount'] ?? 0,
      type: data['type'] ?? 'TRANSFER',
      note: data['note'],
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'fromId': fromId,
      'toId': toId,
      'amount': amount,
      'type': type,
      'note': note,
      'timestamp': FieldValue.serverTimestamp(),
    };
  }
}

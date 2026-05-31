import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/player.dart';
import '../../domain/services/game_service.dart';

class TransactionHistoryList extends ConsumerWidget {
  final String roomId;
  final String? filterPlayerId;
  final int? limit;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  const TransactionHistoryList({
    super.key,
    required this.roomId,
    this.filterPlayerId,
    this.limit,
    this.shrinkWrap = false,
    this.physics,
  });

  String _getPlayerName(String id, List<Player> players) {
    if (id == 'BANK') return 'Bank';
    final player = players.where((p) => p.id == id).firstOrNull;
    if (player != null) {
      if (player.role == 'Banker') return 'Bank';
      return player.name;
    }
    return 'Player';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactionsAsync = ref.watch(transactionsProvider(roomId));
    final playersAsync = ref.watch(playersProvider(roomId));

    return playersAsync.when(
      data: (players) {
        return transactionsAsync.when(
          data: (logs) {
            // Filter transactions if filterPlayerId is provided
            var displayLogs = filterPlayerId == null
                ? logs
                : logs
                    .where(
                      (log) =>
                          log.fromId == filterPlayerId ||
                          log.toId == filterPlayerId,
                    )
                    .toList();

            if (limit != null && displayLogs.length > limit!) {
               displayLogs = displayLogs.sublist(0, limit!);
            }

            if (displayLogs.isEmpty) {
              return const Center(
                child: Text(
                  'No transactions yet.',
                  style: TextStyle(color: Colors.grey),
                ),
              );
            }

            return ListView.builder(
              shrinkWrap: shrinkWrap,
              physics: physics,
              itemCount: displayLogs.length,
              itemBuilder: (context, index) {
                final log = displayLogs[index];
                final time =
                    "${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')}";

                final fromText = _getPlayerName(log.fromId, players);
                final toText = _getPlayerName(log.toId, players);

                return ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.receipt_long,
                    color: AppTheme.primaryBlue,
                  ),
                  title: Text('$fromText paid $toText ${log.amount}'),
                  subtitle: Text(
                    '${log.type}${log.note != null && log.note!.isNotEmpty ? " - ${log.note}" : ""}',
                  ),
                  trailing: Text(
                    time,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) => Center(child: Text('Error loading transactions: $e')),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) => Center(child: Text('Error loading players: $e')),
    );
  }
}

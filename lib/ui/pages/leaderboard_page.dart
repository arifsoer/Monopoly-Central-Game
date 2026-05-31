import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/services/game_service.dart';
import '../components/responsive_wrapper.dart';
import 'home_page.dart';

class LeaderboardPage extends ConsumerWidget {
  final String roomId;
  final String currency;

  const LeaderboardPage({
    super.key,
    required this.roomId,
    required this.currency,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playersAsync = ref.watch(playersProvider(roomId));

    return ResponsiveWrapper(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Final Leaderboard'),
          backgroundColor: AppTheme.primaryBlue,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: false, // Prevent going back
        ),
        body: playersAsync.when(
          data: (players) {
            if (players.isEmpty) {
              return const Center(child: Text('No players found.'));
            }

            // Filter out banker and sort players by Net Worth descending
            final sortedPlayers = players
                .where((p) => p.role != 'Banker')
                .toList()
              ..sort((a, b) => b.netWorth.compareTo(a.netWorth));

            return Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  width: double.infinity,
                  color: AppTheme.primaryBlue.withValues(alpha: 0.1),
                  child: Column(
                    children: [
                      const Icon(Icons.emoji_events, size: 64, color: AppTheme.accentGold),
                      const SizedBox(height: 16),
                      Text(
                        'Winner: ${sortedPlayers.first.name}!',
                        style: Theme.of(context).textTheme.displayLarge?.copyWith(
                              color: AppTheme.primaryBlue,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: sortedPlayers.length,
                    itemBuilder: (context, index) {
                      final player = sortedPlayers[index];
                      final isWinner = index == 0;

                      return Card(
                        color: isWinner ? AppTheme.accentGold.withValues(alpha: 0.2) : Colors.white,
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isWinner ? AppTheme.accentGold : AppTheme.primaryBlue.withValues(alpha: 0.1),
                            child: Text(
                              '#${index + 1}',
                              style: TextStyle(
                                color: isWinner ? Colors.black : AppTheme.primaryBlue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            player.name,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                          ),
                          subtitle: Text('Cash: ${formatMoney(player.balance, currency)} | Assets: ${formatMoney(player.assetValue, currency)}'),
                          trailing: Text(
                            formatMoney(player.netWorth, currency),
                            style: const TextStyle(
                              color: AppTheme.primaryBlue,
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.home),
                      label: const Text('Return to Home'),
                      onPressed: () async {
                        await ref.read(gameServiceProvider).leaveGame();
                        if (context.mounted) {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const HomePage()),
                            (route) => false,
                          );
                        }
                      },
                    ),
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

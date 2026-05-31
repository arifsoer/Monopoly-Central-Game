import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/models/player.dart';

class PlayerCard extends StatelessWidget {
  final Player player;
  final String currency;
  final VoidCallback onPassGo;
  final VoidCallback onPay;
  final bool isBalanceVisible;

  const PlayerCard({
    super.key,
    required this.player,
    required this.currency,
    required this.onPassGo,
    required this.onPay,
    this.isBalanceVisible = true,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppTheme.primaryBlue.withValues(alpha: 0.1),
              child: Text(
                player.name.isNotEmpty ? player.name[0].toUpperCase() : '',
                style: const TextStyle(
                  color: AppTheme.primaryBlue,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.emoji_events_rounded,
                        color: AppTheme.accentGold,
                        size: 20,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          isBalanceVisible ? formatMoney(player.netWorth, currency) : "***",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: AppTheme.primaryBlue,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '\$: ${isBalanceVisible ? formatMoney(player.balance, currency) : "***"} | A: ${isBalanceVisible ? formatMoney(player.assetValue, currency) : "***"}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                  ),
                ],
              ),
            ),
            if (player.role != 'Banker') ...[
              IconButton(
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                icon: const Icon(Icons.forward, color: AppTheme.accentGold, size: 24),
                tooltip: 'Pass GO',
                onPressed: onPassGo,
              ),
              IconButton(
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                icon: const Icon(Icons.payment, color: AppTheme.primaryBlue, size: 24),
                tooltip: 'Pay Player',
                onPressed: onPay,
              ),
            ]
          ],
        ),
      ),
    );
  }
}

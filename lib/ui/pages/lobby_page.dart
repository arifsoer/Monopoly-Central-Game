import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/services/game_service.dart';
import '../components/responsive_wrapper.dart';
import 'banker_dashboard_page.dart';
import 'player_dashboard_page.dart';
import 'home_page.dart';
import 'card_mode_dashboard_page.dart';
import '../components/nfc_auth_dialog.dart';

class LobbyPage extends ConsumerStatefulWidget {
  final String roomId;
  final bool isBanker;

  const LobbyPage({
    super.key,
    required this.roomId,
    required this.isBanker,
  });

  @override
  ConsumerState<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends ConsumerState<LobbyPage> {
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
              onPressed: () async {
                await ref.read(gameServiceProvider).leaveGame();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const HomePage()),
                    (route) => false,
                  );
                }
              },
              child: const Text('Go Home'),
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
        content: Text(widget.isBanker 
            ? 'This will not end the game, but you will leave the lobby.' 
            : 'You can rejoin later if the game hasn\'t started.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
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

  void _registerNfcPlayer(BuildContext context, WidgetRef ref) async {
    final uid = await NfcAuthDialog.show(
      context,
      title: 'Register Player',
      instruction: 'Tap a new NFC Card to register...',
    );

    if (uid == null) return;

    final playersAsync = ref.read(playersProvider(widget.roomId));
    final players = playersAsync.value;
    if (players != null && players.any((p) => p.id == uid)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Card is already registered to a player!')),
        );
      }
      return;
    }

    if (!context.mounted) return;

    String? playerName;
    await showDialog(
      context: context,
      builder: (context) {
        final _nameController = TextEditingController();
        return AlertDialog(
          title: const Text('Enter Player Name'),
          content: TextField(
            controller: _nameController,
            decoration: const InputDecoration(hintText: 'Player Name'),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                playerName = _nameController.text.trim();
                Navigator.pop(context);
              },
              child: const Text('Register'),
            ),
          ],
        );
      },
    );

    if (playerName != null && playerName!.isNotEmpty) {
      try {
        await ref.read(gameServiceProvider).registerNfcPlayer(widget.roomId, playerName!, uid);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Player $playerName registered successfully!')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error registering player: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(gameSessionProvider(widget.roomId), (previous, next) {
      final session = next.value;
      if (session != null) {
        if (session.status == 'IN_PROGRESS') {
          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) {
                if (session.mode == 'CARD') {
                  // In card mode, only Banker plays
                  return CardModeDashboardPage(
                    roomId: widget.roomId, 
                    boardThemeId: session.boardThemeId
                  );
                }
                return widget.isBanker 
                    ? BankerDashboardPage(roomId: widget.roomId)
                    : PlayerDashboardPage(roomId: widget.roomId);
              },
            ),
          );
        } else if (session.status == 'END' && previous?.value?.status != 'END') {
          _showGameEndedDialog(context, ref);
        }
      }
    });

    final sessionAsync = ref.watch(gameSessionProvider(widget.roomId));
    final playersAsync = ref.watch(playersProvider(widget.roomId));

    final baseUrl = kIsWeb ? Uri.base.origin : 'https://monopolypay.web.app';
    final qrData = '$baseUrl/?roomId=${widget.roomId}';

    return ResponsiveWrapper(
      child: Scaffold(
        appBar: AppBar(
        title: const Text('Waiting Room'),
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
          if (session == null) return const Center(child: Text('Game not found'));
          final isCardMode = session.mode == 'CARD';

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Room Code',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.roomId,
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                          letterSpacing: 8,
                          color: AppTheme.primaryBlue,
                        ),
                  ),
                  const SizedBox(height: 32),
                  
                  if (widget.isBanker) ...[
                    if (!isCardMode) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: QrImageView(
                          data: qrData,
                          version: QrVersions.auto,
                          size: 200.0,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('Players can scan this QR code to join.'),
                      const SizedBox(height: 32),
                    ],
                    if (isCardMode) ...[
                      ElevatedButton.icon(
                        icon: const Icon(Icons.nfc),
                        label: const Text('Register NFC Player'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(250, 60),
                          backgroundColor: AppTheme.primaryBlue,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _registerNfcPlayer(context, ref),
                      ),
                      const SizedBox(height: 32),
                    ],
                  ],

                  if (!widget.isBanker) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    const Text('Waiting for Banker to start the game...'),
                    const SizedBox(height: 32),
                  ],

                  Text(
                    'Joined Players',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),

                  playersAsync.when(
                    data: (players) {
                      final regularPlayers = players.where((p) => p.role != 'Banker').toList();
                      if (regularPlayers.isEmpty) {
                        return const Text('No players joined yet.');
                      }

                      return ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: regularPlayers.length,
                        itemBuilder: (context, index) {
                          final player = regularPlayers[index];
                          return Card(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            child: ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.person),
                              ),
                              title: Text(player.name),
                            ),
                          );
                        },
                      );
                    },
                    loading: () => const CircularProgressIndicator(),
                    error: (e, st) => Text('Error: $e'),
                  ),

                  const SizedBox(height: 48),
                  
                  if (widget.isBanker)
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      onPressed: () async {
                        await ref.read(gameServiceProvider).startGame(widget.roomId);
                      },
                      child: const Text('Start Game'),
                    ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
      ),
    ));
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/services/game_service.dart';
import '../../domain/services/auth_service.dart';
import '../../domain/models/board_theme.dart';
import '../components/responsive_wrapper.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'lobby_page.dart';

enum HomeStep { landing, createMode, createSettings, joinDetails }

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  HomeStep _currentStep = HomeStep.landing;

  final _createFormKey = GlobalKey<FormState>();
  final _joinFormKey = GlobalKey<FormState>();

  String _mode = 'QR';
  String _currency = '\$';
  int _passGoAmount = 200;
  int _startingAmount = 1500;
  String? _selectedBoardThemeId;

  String _playerName = '';
  String _roomId = '';

  String? _rejoinRoomId;
  bool _rejoinAsBanker = false;

  bool _isLoading = false;
  bool _isInitializing = false;

  @override
  void initState() {
    super.initState();
    _checkActiveGame();
  }

  Future<void> _checkActiveGame() async {
    setState(() => _isInitializing = true);
    try {
      // Ensure the user is signed in anonymously before attempting Firestore operations
      final AuthService authService = ref.read(authServiceProvider);
      await authService.signInAnonymously();

      // 1. Prioritize check for persistence
      try {
        final gameService = ref.read(gameServiceProvider);
        final user = await gameService.getCurrentUser().timeout(
          const Duration(seconds: 10),
        );
        if (user != null && user.activeGameId != null) {
          // Check if the game is still active (not END status)
          final session = await gameService
              .getGameSession(user.activeGameId!)
              .timeout(const Duration(seconds: 10));

          if (session != null && session.status != 'END') {
            final role = await gameService
                .getPlayerRole(user.activeGameId!)
                .timeout(const Duration(seconds: 10));
            if (role != null) {
              setState(() {
                _rejoinRoomId = user.activeGameId;
                _rejoinAsBanker = role == 'Banker';
              });
              return; // Stop here and show confirmation UI
            }
          }
        }
      } catch (e) {
        debugPrint('Persistence check failed, proceeding to URI check: $e');
      }

      // 2. Fallback to URI check
      final uri = Uri.base;
      if (uri.queryParameters.containsKey('roomId')) {
        setState(() {
          _roomId = uri.queryParameters['roomId']!;
          _currentStep = HomeStep.joinDetails;
        });
      }
    } catch (e) {
      debugPrint('Error checking active game: $e');
    } finally {
      if (mounted) setState(() => _isInitializing = false);
    }
  }

  void _rejoinGame() {
    if (_rejoinRoomId == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LobbyPage(roomId: _rejoinRoomId!, isBanker: _rejoinAsBanker),
      ),
    );
  }

  void _dismissRejoin() {
    setState(() {
      _rejoinRoomId = null;
      // After dismissing, check if we should apply URI roomId
      final uri = Uri.base;
      if (uri.queryParameters.containsKey('roomId')) {
        _roomId = uri.queryParameters['roomId']!;
        _currentStep = HomeStep.joinDetails;
      }
    });
  }

  void _goToStep(HomeStep step) {
    setState(() => _currentStep = step);
  }

  Future<void> _createGame() async {
    if (!_createFormKey.currentState!.validate()) return;
    _createFormKey.currentState!.save();

    setState(() => _isLoading = true);
    try {
      final roomId = await ref
          .read(gameServiceProvider)
          .createGame(
            currency: _currency,
            passGoAmount: _passGoAmount,
            startingAmount: _startingAmount,
            mode: _mode,
            bankerName: 'Banker', // Hidden identity
            boardThemeId: _selectedBoardThemeId == 'none' ? null : _selectedBoardThemeId,
          );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => LobbyPage(roomId: roomId, isBanker: true),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _joinGame() async {
    if (!_joinFormKey.currentState!.validate()) return;
    _joinFormKey.currentState!.save();

    setState(() => _isLoading = true);
    try {
      await ref.read(gameServiceProvider).joinGame(_roomId, _playerName);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => LobbyPage(roomId: _roomId, isBanker: false),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildLanding() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (_rejoinRoomId != null) ...[
          Card(
            color: AppTheme.primaryBlue.withValues(alpha: 0.1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppTheme.primaryBlue, width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  const Icon(
                    Icons.history,
                    size: 48,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Active Game Found',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Room: $_rejoinRoomId',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  Text(
                    'Role: ${_rejoinAsBanker ? 'Banker' : 'Player'}',
                    style: const TextStyle(
                      color: AppTheme.primaryBlue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _dismissRejoin,
                          child: const Text('Start New'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _rejoinGame,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryBlue,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Rejoin'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 48),
        ],
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(250, 60),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: () => _goToStep(HomeStep.createMode),
          child: const Text('Create Game (Banker)'),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.accentGold,
            foregroundColor: AppTheme.textDark,
            minimumSize: const Size(250, 60),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: () => _goToStep(HomeStep.joinDetails),
          child: const Text('Join Game (Player)'),
        ),
      ],
    );
  }

  Widget _buildCreateMode() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('Select Game Mode', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 32),
        ElevatedButton.icon(
          icon: const Icon(Icons.qr_code),
          label: const Text('QR Mode (Multi-device)'),
          style: ElevatedButton.styleFrom(minimumSize: const Size(250, 60)),
          onPressed: () {
            _mode = 'QR';
            _goToStep(HomeStep.createSettings);
          },
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          icon: const Icon(Icons.nfc),
          label: const Text('Card Mode (Single-device)'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(250, 60),
            backgroundColor: kIsWeb ? Colors.grey : AppTheme.primaryBlue,
          ),
          onPressed: kIsWeb
              ? null
              : () async {
                  try {
                    bool isAvailable = (await NfcManager.instance.checkAvailability()) == NfcAvailability.enabled;
                    if (!isAvailable) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('NFC is not available or disabled on this device.')),
                      );
                      return;
                    }
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error checking NFC: $e')),
                    );
                    return;
                  }
                  _mode = 'CARD';
                  _goToStep(HomeStep.createSettings);
                },
        ),
        if (kIsWeb)
          const Padding(
            padding: EdgeInsets.only(top: 16.0),
            child: Text(
              'Card Mode is only available on Mobile App versions.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        const SizedBox(height: 32),
        TextButton(
          onPressed: () => _goToStep(HomeStep.landing),
          child: const Text('Back'),
        ),
      ],
    );
  }

  Widget _buildCreateSettings() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _createFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Game Settings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Currency Symbol'),
                initialValue: _currency,
                onSaved: (val) => _currency = val ?? '\$',
              ),
              const SizedBox(height: 16),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Pass GO Amount'),
                initialValue: _passGoAmount.toString(),
                keyboardType: TextInputType.number,
                onSaved: (val) =>
                    _passGoAmount = int.tryParse(val ?? '200') ?? 200,
              ),
              const SizedBox(height: 16),
              ref
                  .watch(boardThemesProvider)
                  .when(
                    data: (List<BoardTheme> themes) {
                      if (themes.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.0),
                          child: Text(
                            'No board themes found. Please seed themes in Firestore.',
                            style: TextStyle(color: Colors.red),
                          ),
                        );
                      }

                      // Auto-select first if not set
                      if (_selectedBoardThemeId == null && themes.isNotEmpty) {
                        _selectedBoardThemeId = themes.first.id;
                      }

                      final themeItems = themes.map((theme) {
                        return DropdownMenuItem<String>(
                          value: theme.id,
                          child: Text(theme.name),
                        );
                      }).toList();

                      themeItems.insert(0, const DropdownMenuItem<String>(
                        value: 'none',
                        child: Text('None (Manual Input)'),
                      ));

                      return DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                          labelText: 'Game Board Theme',
                        ),
                        initialValue: _selectedBoardThemeId,
                        items: themeItems,
                        onChanged: (val) {
                          setState(() {
                            _selectedBoardThemeId = val;
                          });
                        },
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, st) => Text('Error loading themes: $e'),
                  ),
              const SizedBox(height: 16),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Starting Amount'),
                initialValue: _startingAmount.toString(),
                keyboardType: TextInputType.number,
                onSaved: (val) =>
                    _startingAmount = int.tryParse(val ?? '1500') ?? 1500,
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _isLoading ? null : _createGame,
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Create Game'),
              ),
              TextButton(
                onPressed: () => _goToStep(HomeStep.createMode),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJoinDetails() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _joinFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Join Game', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Room Code'),
                initialValue: _roomId,
                validator: (val) =>
                    val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => _roomId = val ?? '',
              ),
              const SizedBox(height: 16),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Player Name'),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => _playerName = val ?? '',
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _isLoading ? null : _joinGame,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentGold,
                  foregroundColor: AppTheme.textDark,
                ),
                child: _isLoading
                    ? const CircularProgressIndicator()
                    : const Text('Join Room'),
              ),
              TextButton(
                onPressed: () => _goToStep(HomeStep.landing),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (_isInitializing) {
      content = Column(
        key: const ValueKey('initializing'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 24),
          Text(
            'Initializing game...',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: Colors.grey),
          ),
        ],
      );
    } else {
      switch (_currentStep) {
        case HomeStep.landing:
          content = _buildLanding();
          break;
        case HomeStep.createMode:
          content = _buildCreateMode();
          break;
        case HomeStep.createSettings:
          content = _buildCreateSettings();
          break;
        case HomeStep.joinDetails:
          content = _buildJoinDetails();
          break;
      }
    }

    return ResponsiveWrapper(
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Monopoly Central Bank',
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: AppTheme.primaryBlue,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 48),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: content,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

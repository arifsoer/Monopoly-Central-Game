import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/services/game_service.dart';
import '../../domain/models/board_property.dart';
import '../components/responsive_wrapper.dart';

class QrScanPage extends ConsumerStatefulWidget {
  final String roomId;
  final String currentUserId;

  const QrScanPage({
    super.key,
    required this.roomId,
    required this.currentUserId,
  });

  @override
  ConsumerState<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends ConsumerState<QrScanPage> {
  bool _isProcessing = false;
  late final MobileScannerController _scannerController;
  double _baseZoomScale = 0.0;
  double _currentZoomScale = 0.0;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      autoZoom: false, // Disable autoZoom to prevent focus hunting on some devices
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: [BarcodeFormat.qrCode],
    );
  }

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;

    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String? rawValue = barcodes.first.rawValue;
    if (rawValue == null) return;

    setState(() => _isProcessing = true);

    try {
      final data = jsonDecode(rawValue) as Map<String, dynamic>;
      final targetRoomId =
          data['gameId'] as String? ?? data['roomId'] as String?;

      if (targetRoomId != widget.roomId) {
        throw Exception("Scanned QR is for a different room!");
      }

      final type = data['type'] as String? ?? 'TRANSFER';
      if (type == 'UPGRADE_PROPERTY') {
        final expectedPayerId = data['playerId'] as String;
        final propertyId = data['propertyId'] as String;
        final propertyName = data['propertyName'] as String;
        final cost = data['amount'] as int? ?? data['cost'] as int;
        final currentUpgrades = data['currentUpgrades'] as int;

        if (expectedPayerId != widget.currentUserId) {
          throw Exception("Only the owner of the property can pay for this upgrade!");
        }

        HapticFeedback.lightImpact();
        if (!mounted) {
          return;
        }
        await _showUpgradePropertyDialog(
          propertyId,
          propertyName,
          cost,
          currentUpgrades,
        );
      } else if (type == 'SELL_PROPERTY') {
        final expectedPayerId = data['playerId'] as String;
        final propertyId = data['propertyId'] as String;
        final propertyName = data['propertyName'] as String;
        final refundAmount = data['amount'] as int;
        final assetValueToDeduct = data['assetValue'] as int;

        if (expectedPayerId != widget.currentUserId) {
          throw Exception("Only the owner of the property can confirm this sale!");
        }

        HapticFeedback.lightImpact();
        if (!mounted) {
          return;
        }
        await _showSellPropertyConfirmDialog(
          propertyId,
          propertyName,
          refundAmount,
          assetValueToDeduct,
        );
      } else if (data.containsKey('amount')) {
        // Dynamic Payment Request
        final targetId = data['to'] as String;
        final amount = data['amount'] as int;
        final innerType = data['type'] as String? ?? 'TRANSFER';
        final note = data['note'] as String?;
        final propertyData = data['property'] as Map<String, dynamic>?;

        if (targetId == widget.currentUserId) {
          throw Exception("You cannot pay yourself!");
        }

        HapticFeedback.lightImpact();
        if (!mounted) {
          return;
        }
        await _showDynamicPaymentDialog(
          targetId,
          amount,
          innerType,
          note,
          propertyData: propertyData,
        );
      } else {
        // Old static flow
        final targetId = data['id'] as String;
        final targetName = data['name'] as String;
        if (targetId == widget.currentUserId) {
          throw Exception("You cannot pay yourself!");
        }

        HapticFeedback.lightImpact();
        if (!mounted) {
          return;
        }
        await _showPaymentDialog(targetId, targetName);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Invalid QR: $e')));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _showPaymentDialog(String toId, String toName) async {
    final parentContext = context;
    final amountController = TextEditingController();

    await showDialog(
      context: parentContext,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text('Pay $toName'),
        content: TextField(
          controller: amountController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount to pay'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount = int.tryParse(amountController.text) ?? 0;
              if (amount > 0) {
                try {
                  await ref
                      .read(gameServiceProvider)
                      .executeTransaction(
                        roomId: widget.roomId,
                        fromId: widget.currentUserId,
                        toId: toId,
                        amount: amount,
                      );
                  HapticFeedback.heavyImpact();

                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext); // Close dialog first
                  }
                  if (parentContext.mounted) {
                    ScaffoldMessenger.of(parentContext).showSnackBar(
                      const SnackBar(content: Text('Payment Successful!')),
                    );
                    Navigator.pop(parentContext); // Close scanner
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext); // Close dialog first
                  }
                  if (parentContext.mounted) {
                    ScaffoldMessenger.of(parentContext).showSnackBar(
                      SnackBar(content: Text('Payment Failed: $e')),
                    );
                  }
                }
              }
            },
            child: const Text('Confirm Payment'),
          ),
        ],
      ),
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _showDynamicPaymentDialog(
    String toId,
    int amount,
    String type,
    String? note, {
    Map<String, dynamic>? propertyData,
  }) async {
    final parentContext = context;
    final isSelling = type == 'SELL_PROPERTY';
    final targetName = isSelling
        ? 'Bank'
        : (toId == 'BANK' ? 'Bank' : 'Player');

    String dialogTitle = isSelling ? 'Sell Property' : 'Confirm Payment';
    String dialogContent = isSelling
        ? 'Receive $amount from $targetName for selling property?\n\nProperty: ${note ?? "Unknown"}'
        : 'Pay $targetName $amount?\n\nType: $type\nNote: ${note ?? "None"}';

    if (type == 'BUY_PROPERTY') {
      dialogTitle = 'Buy Property';
      final propertyName = propertyData?['name'] as String? ?? 'Unknown Property';
      dialogContent = 'Buy $propertyName for $amount?\n\nThis will deduct $amount from your balance and register the property to your name.';
    }

    await showDialog(
      context: parentContext,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogTitle),
        content: Text(dialogContent),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final txFromId = isSelling ? 'BANK' : widget.currentUserId;
                final txToId = isSelling ? widget.currentUserId : toId;

                if (type == 'BUY_PROPERTY' && propertyData != null) {
                  final property = BoardProperty.fromMap(
                    propertyData,
                    propertyData['id'] as String? ?? '',
                  );
                  await ref.read(gameServiceProvider).buyProperty(
                        roomId: widget.roomId,
                        playerId: widget.currentUserId,
                        property: property,
                      );
                } else {
                  await ref
                      .read(gameServiceProvider)
                      .executeTransaction(
                        roomId: widget.roomId,
                        fromId: txFromId,
                        toId: txToId,
                        amount: amount,
                        type: type,
                        note: note,
                      );
                }
                HapticFeedback.heavyImpact();

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext); // Close dialog first
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    const SnackBar(content: Text('Transaction Successful!')),
                  );
                  Navigator.pop(parentContext); // Close scanner
                }
              } catch (e) {
                debugPrint('Transaction Failed: $e');
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext); // Close dialog first
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(content: Text('Transaction Failed: $e')),
                  );
                }
              }
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _showUpgradePropertyDialog(
    String propertyId,
    String propertyName,
    int cost,
    int currentUpgrades,
  ) async {
    final parentContext = context;
    final nextUpgrades = currentUpgrades + 1;
    final levelName = nextUpgrades == 5 ? 'Hotel' : 'House $nextUpgrades';

    await showDialog(
      context: parentContext,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Property Upgrade'),
        content: Text(
          'Do you want to pay $cost to upgrade $propertyName?\n\n'
          'This will upgrade the property to a $levelName.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(gameServiceProvider).upgradeProperty(
                      roomId: widget.roomId,
                      playerId: widget.currentUserId,
                      propertyId: propertyId,
                      propertyName: propertyName,
                      cost: cost,
                      currentUpgrades: currentUpgrades,
                    );

                HapticFeedback.heavyImpact();

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext); // Close dialog first
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    const SnackBar(content: Text('Property Upgraded Successfully!')),
                  );
                  Navigator.pop(parentContext); // Close scanner
                }
              } catch (e) {
                debugPrint('Upgrade Failed: $e');
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext); // Close dialog first
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(content: Text('Upgrade Failed: $e')),
                  );
                }
              }
            },
            child: const Text('Confirm & Pay'),
          ),
        ],
      ),
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _showSellPropertyConfirmDialog(
    String propertyId,
    String propertyName,
    int refundAmount,
    int assetValueToDeduct,
  ) async {
    final parentContext = context;

    await showDialog(
      context: parentContext,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Sell Property'),
        content: Text(
          'Do you want to sell $propertyName back to the bank?\n\n'
          'You will receive a refund of $refundAmount, and $assetValueToDeduct asset value will be deducted.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(gameServiceProvider).sellProperty(
                      roomId: widget.roomId,
                      playerId: widget.currentUserId,
                      propertyId: propertyId,
                      propertyName: propertyName,
                      refundAmount: refundAmount,
                      assetValueToDeduct: assetValueToDeduct,
                    );

                HapticFeedback.heavyImpact();

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext); // Close dialog first
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    const SnackBar(content: Text('Property Sold Successfully!')),
                  );
                  Navigator.pop(parentContext); // Close scanner
                }
              } catch (e) {
                debugPrint('Sell Failed: $e');
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext); // Close dialog first
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(content: Text('Sell Failed: $e')),
                  );
                }
              }
            },
            child: const Text('Confirm & Sell'),
          ),
        ],
      ),
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Widget _buildZoomPill(String label, double scale) {
    final isSelected = (_currentZoomScale - scale).abs() < 0.1;
    return GestureDetector(
      onTap: () {
        setState(() {
          _currentZoomScale = scale;
        });
        _scannerController.setZoomScale(scale);
        HapticFeedback.selectionClick();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryBlue : Colors.white10,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? Colors.transparent : Colors.white24,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveWrapper(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Scan QR Code'),
          backgroundColor: AppTheme.primaryBlue,
          foregroundColor: Colors.white,
          actions: [
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: _scannerController,
              builder: (context, state, child) {
                if (!state.isInitialized) {
                  return const SizedBox.shrink();
                }
                final torchState = state.torchState;
                if (torchState == TorchState.unavailable) {
                  return const SizedBox.shrink();
                }
                final isTorchOn = torchState == TorchState.on;
                return IconButton(
                  icon: Icon(
                    isTorchOn ? Icons.flash_on : Icons.flash_off,
                    color: isTorchOn ? Colors.yellow : Colors.white,
                  ),
                  onPressed: () async {
                    await _scannerController.toggleTorch();
                  },
                );
              },
            ),
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: _scannerController,
              builder: (context, state, child) {
                if (!state.isInitialized) {
                  return const SizedBox.shrink();
                }
                return IconButton(
                  icon: const Icon(
                    Icons.flip_camera_ios,
                    color: Colors.white,
                  ),
                  onPressed: () async {
                    await _scannerController.switchCamera();
                  },
                );
              },
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final scanWindowWidth = constraints.maxWidth * 0.7;
            final scanWindowHeight = scanWindowWidth; // square
            final scanWindow = Rect.fromCenter(
              center: Offset(constraints.maxWidth / 2, (constraints.maxHeight - 120) / 2),
              width: scanWindowWidth,
              height: scanWindowHeight,
            );

            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onScaleStart: (details) {
                _baseZoomScale = _currentZoomScale;
              },
              onScaleUpdate: (details) {
                final double newScale = (_baseZoomScale + (details.scale - 1.0) * 0.5).clamp(0.0, 1.0);
                setState(() {
                  _currentZoomScale = newScale;
                });
                _scannerController.setZoomScale(newScale);
              },
              onDoubleTap: () {
                final double targetScale = _currentZoomScale < 0.15 ? 0.3 : 0.0;
                setState(() {
                  _currentZoomScale = targetScale;
                });
                _scannerController.setZoomScale(targetScale);
              },
              child: Stack(
                children: [
                  MobileScanner(
                    controller: _scannerController,
                    scanWindow: scanWindow,
                    onDetect: _onDetect,
                  ),
                  CustomPaint(
                    size: Size(constraints.maxWidth, constraints.maxHeight),
                    painter: ScannerOverlayPainter(scanWindow: scanWindow),
                  ),
                  // Bottom controls overlay
                  Positioned(
                    bottom: 24,
                    left: 16,
                    right: 16,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15),
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Align QR code within the frame to scan',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.5,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'If blurry (esp. on Samsung), hold device 15-20cm away and use 2x zoom.',
                                style: TextStyle(
                                  color: Colors.yellow.shade100,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.zoom_out,
                                    color: Colors.white70,
                                    size: 20,
                                  ),
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        activeTrackColor: AppTheme.primaryBlue,
                                        inactiveTrackColor: Colors.white24,
                                        thumbColor: Colors.white,
                                        overlayColor: AppTheme.primaryBlue.withValues(alpha: 0.2),
                                        valueIndicatorColor: AppTheme.primaryBlue,
                                      ),
                                      child: Slider(
                                        value: _currentZoomScale,
                                        min: 0.0,
                                        max: 1.0,
                                        onChanged: (value) {
                                          setState(() {
                                            _currentZoomScale = value;
                                          });
                                          _scannerController.setZoomScale(value);
                                        },
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.zoom_in,
                                    color: Colors.white70,
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  _buildZoomPill('1x', 0.0),
                                  _buildZoomPill('2x', 0.3),
                                  _buildZoomPill('4x', 0.7),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class ScannerOverlayPainter extends CustomPainter {
  final Rect scanWindow;

  ScannerOverlayPainter({required this.scanWindow});

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.5)
      ..style = PaintingStyle.fill;

    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(scanWindow, const Radius.circular(16)));

    backgroundPath.fillType = PathFillType.evenOdd;
    canvas.drawPath(backgroundPath, backgroundPaint);

    final borderPaint = Paint()
      ..color = AppTheme.primaryBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;

    final rect = scanWindow;
    const cornerLength = 20.0;

    // Top-left corner
    canvas.drawPath(
      Path()
        ..moveTo(rect.left + cornerLength, rect.top)
        ..lineTo(rect.left, rect.top)
        ..lineTo(rect.left, rect.top + cornerLength),
      borderPaint,
    );

    // Top-right corner
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - cornerLength, rect.top)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.top + cornerLength),
      borderPaint,
    );

    // Bottom-left corner
    canvas.drawPath(
      Path()
        ..moveTo(rect.left + cornerLength, rect.bottom)
        ..lineTo(rect.left, rect.bottom)
        ..lineTo(rect.left, rect.bottom - cornerLength),
      borderPaint,
    );

    // Bottom-right corner
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - cornerLength, rect.bottom)
        ..lineTo(rect.right, rect.bottom)
        ..lineTo(rect.right, rect.bottom - cornerLength),
      borderPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

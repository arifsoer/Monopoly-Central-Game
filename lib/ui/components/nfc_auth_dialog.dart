import 'package:flutter/material.dart';
import 'package:nfc_manager/nfc_manager.dart';
import '../../core/theme/app_theme.dart';

class NfcAuthDialog extends StatefulWidget {
  final String title;
  final String instruction;

  const NfcAuthDialog({
    super.key,
    required this.title,
    required this.instruction,
  });

  static Future<String?> show(
    BuildContext context, {
    String title = 'NFC Authorization',
    String instruction = 'Wait for Tap...',
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          NfcAuthDialog(title: title, instruction: instruction),
    );
  }

  @override
  State<NfcAuthDialog> createState() => _NfcAuthDialogState();
}

class _NfcAuthDialogState extends State<NfcAuthDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  String? _error;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _startNfcSession();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    if (_isScanning) {
      NfcManager.instance.stopSession();
    }
    super.dispose();
  }

  Future<void> _startNfcSession() async {
    try {
      bool isAvailable =
          (await NfcManager.instance.checkAvailability()) ==
          NfcAvailability.enabled;
      if (!isAvailable) {
        setState(() {
          _error = 'NFC is not available.';
        });
        return;
      }

      setState(() {
        _isScanning = true;
      });

      await NfcManager.instance.startSession(
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        onDiscovered: (NfcTag tag) async {
          try {
            // ignore: invalid_use_of_protected_member
            final tagData = tag.data;
            final uid = _extractUid(tagData);
            
            // Mark scanning as false so that dispose() doesn't immediately stop the session,
            // allowing us to keep reader mode active for a brief moment to swallow duplicate taps.
            _isScanning = false;

            if (mounted) {
              Navigator.of(context).pop(uid);
            }

            // Delay stopping the session for 1.5 seconds to give the user enough time
            // to move the card away from the device, preventing native Android popups.
            Future.delayed(const Duration(milliseconds: 1500), () async {
              try {
                await NfcManager.instance.stopSession();
              } catch (_) {}
            });
          } catch (e) {
            debugPrint('Error in NFC onDiscovered: $e');
            _isScanning = false;
            if (mounted) {
              Navigator.of(context).pop(null);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Error reading card: $e')),
              );
            }
            try {
              await NfcManager.instance.stopSession();
            } catch (_) {}
          }
        },
      );
    } catch (e) {
      setState(() {
        _error = 'Error starting NFC session: $e';
      });
      _isScanning = false;
    }
  }

  String _extractUid(dynamic data) {
    try {
      if (data == null) {
        return DateTime.now().millisecondsSinceEpoch.toString();
      }

      // 1. Backward compatibility: if data is a Map
      if (data is Map) {
        List<dynamic>? identifier;
        for (final key in data.keys) {
          final techData = data[key];
          if (techData is Map && techData.containsKey('identifier')) {
            final idData = techData['identifier'];
            if (idData is List) {
              identifier = idData;
              break;
            }
          }
        }
        if (identifier != null) {
          return identifier
              .map((e) {
                final val = int.tryParse(e.toString()) ?? 0;
                return val.toRadixString(16).padLeft(2, '0');
              })
              .join('')
              .toUpperCase();
        }
      }

      // 2. Modern strongly typed Pigeon objects (nfc_manager 4.0.0+)
      // Check if 'id' exists directly on the Pigeon object (Android)
      try {
        final dynamic id = data.id;
        if (id is List<int> && id.isNotEmpty) {
          return id.map((e) => e.toRadixString(16).padLeft(2, '0')).join('').toUpperCase();
        }
      } catch (_) {}

      // Check technology-specific properties on the Pigeon object (iOS)
      try {
        final dynamic techSources = [
          data.miFare,
          data.iso7816,
          data.iso15693,
          data.feliCa,
        ];

        for (final tech in techSources) {
          if (tech == null) continue;
          try {
            final dynamic identifier = tech.identifier;
            if (identifier is List<int> && identifier.isNotEmpty) {
              return identifier.map((e) => e.toRadixString(16).padLeft(2, '0')).join('').toUpperCase();
            }
          } catch (_) {}

          try {
            final dynamic currentIDm = tech.currentIDm;
            if (currentIDm is List<int> && currentIDm.isNotEmpty) {
              return currentIDm.map((e) => e.toRadixString(16).padLeft(2, '0')).join('').toUpperCase();
            }
          } catch (_) {}
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('Error extracting NFC identifier: $e');
    }

    // Fallback if unable to parse properly
    return data.toString().hashCode.toString();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        widget.title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            )
          else ...[
            ScaleTransition(
              scale: _pulseAnimation,
              child: const Icon(
                Icons.nfc,
                size: 80,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 32),
            Text(
              widget.instruction,
              style: const TextStyle(fontSize: 18, color: AppTheme.textDark),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (_isScanning) {
              NfcManager.instance.stopSession();
            }
            Navigator.of(context).pop(null);
          },
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
      ],
    );
  }
}

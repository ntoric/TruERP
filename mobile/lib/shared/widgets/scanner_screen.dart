import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/tokens.dart';

/// Result of handling one scanned code in continuous mode.
typedef ScanResult = ({bool ok, String message});

/// Full-screen camera for barcodes and QR codes.
///
/// Single-shot (default): pops with the first code it reads.
///
/// Continuous: pass [onCode]. The camera stays open and every code is handed
/// to [onCode]; its result is shown as a banner so the user can keep scanning
/// item after item, then tap Done. Scanning the same code again (after a short
/// pause) is allowed, so scanning an item twice adds it twice.
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, this.onCode, this.title = 'Scan barcode'});

  final Future<ScanResult> Function(String code)? onCode;
  final String title;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  /// Same code is ignored for this long, so one physical scan adds one item.
  static const _repeatGap = Duration(milliseconds: 1800);

  late final _controller = MobileScannerController(
    detectionSpeed: widget.onCode == null
        ? DetectionSpeed.noDuplicates
        : DetectionSpeed.normal,
  );
  bool _done = false;
  bool _busy = false;
  String? _lastCode;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  ScanResult? _feedback;
  int _added = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_done || _busy) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .firstOrNull;
    if (code == null) return;

    final onCode = widget.onCode;
    if (onCode == null) {
      _done = true;
      Navigator.pop(context, code);
      return;
    }

    final now = DateTime.now();
    if (code == _lastCode && now.difference(_lastAt) < _repeatGap) return;
    _busy = true;
    try {
      final r = await onCode(code);
      if (!mounted) return;
      if (r.ok) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.heavyImpact();
      }
      setState(() {
        _feedback = r;
        if (r.ok) _added++;
      });
    } finally {
      _lastCode = code;
      _lastAt = DateTime.now();
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final continuous = widget.onCode != null;
    final fb = _feedback;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Torch',
            icon: const Icon(Icons.flash_on_rounded),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Switch camera',
            icon: const Icon(Icons.cameraswitch_rounded),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.xl),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Camera permission is off. Allow camera access for TruERP in Settings to scan barcodes.'
                      : 'The camera couldn\'t start (${error.errorCode.name}).',
                  style: const TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 260,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(Radii.card),
              ),
            ),
          ),
          if (continuous && fb != null)
            Positioned(
              left: Spacing.lg,
              right: Spacing.lg,
              top: Spacing.lg,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Material(
                  key: ValueKey(Object.hash(fb, _lastAt)),
                  color: fb.ok
                      ? const Color(0xFF15803D)
                      : const Color(0xFFB91C1C),
                  borderRadius: BorderRadius.circular(Radii.card),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.md,
                      vertical: Spacing.sm,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          fb.ok
                              ? Icons.check_circle_rounded
                              : Icons.error_outline_rounded,
                          color: Colors.white,
                        ),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            fb.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: Spacing.lg,
            right: Spacing.lg,
            bottom: 32,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    continuous
                        ? 'Scan items one after another'
                        : 'Point at a barcode or QR code',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  if (continuous) ...[
                    const SizedBox(height: Spacing.md),
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.done_rounded),
                      label: Text(
                        _added == 0
                            ? 'Done'
                            : 'Done · $_added item${_added == 1 ? '' : 's'} added',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

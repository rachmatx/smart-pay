import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../config/app_theme.dart';
import '../services/api_client.dart';
import '../services/payment_service.dart';
import '../services/qr_parser.dart';
import 'payment_confirmation_screen.dart';
import 'settings/import_config.dart';
import 'settings/server_settings_screen.dart';

/// Scanner QR Smart Pay.
///
/// Sumber QR: kamera, gambar dari galeri/file (unggah screenshot QR),
/// teks yang disalin, atau input ID manual. QR tagihan diteruskan ke
/// konfirmasi bayar; QR konfigurasi server (`smartpay://config`) diimpor.
///
/// Dengan [pickOnly] layar hanya mengembalikan isi QR mentah (dipakai
/// "Impor dari QR" di pengaturan).
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key, this.pickOnly = false, this.imagePicker});

  final bool pickOnly;

  /// Untuk pengujian.
  final ImagePicker? imagePicker;

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen>
    with SingleTickerProviderStateMixin {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
    returnImage: false,
  );
  late final ImagePicker _picker = widget.imagePicker ?? ImagePicker();

  bool _isProcessing = false;
  bool _showManual = false;
  Object? _error;
  final TextEditingController _manualController = TextEditingController();

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _scannerController.dispose();
    _pulseController.dispose();
    _manualController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ Handling ---

  Future<void> _handleRaw(String raw) async {
    if (_isProcessing) return;
    if (widget.pickOnly) {
      Navigator.pop(context, raw);
      return;
    }
    final result = QrParser.parse(raw);
    switch (result) {
      case PaymentScan(:final transactionId):
        await _openBill(transactionId);
      case ConfigScan():
        await _scannerController.stop();
        if (!mounted) return;
        final imported = await confirmImportConfig(context, result);
        if (!mounted) return;
        if (imported) {
          Navigator.pop(context);
        } else {
          _resume();
        }
      case UnknownScan():
        _fail(Exception('QR tidak dikenali sebagai tagihan Smart Pay.'));
    }
  }

  Future<void> _openBill(String id) async {
    setState(() {
      _isProcessing = true;
      _error = null;
    });
    await _scannerController.stop();
    try {
      final transaction = await PaymentService().checkStatus(transactionId: id);
      if (!mounted) return;
      if (transaction.status != 'PENDING') {
        throw Exception(transaction.status == 'SUCCESS'
            ? 'Tagihan ini sudah lunas.'
            : 'Tagihan tidak bisa dibayar (status: ${transaction.status}).');
      }
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentConfirmationScreen(transaction: transaction),
        ),
      );
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isProcessing = false;
      _error = e;
    });
  }

  void _resume() {
    setState(() {
      _error = null;
      _isProcessing = false;
    });
    if (!_showManual) _scannerController.start();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isProcessing || _error != null) return;
    final value = capture.barcodes
        .map((b) => b.rawValue)
        .firstWhere((v) => v != null && v.isNotEmpty, orElse: () => null);
    if (value == null) return;
    _handleRaw(value);
  }

  Future<void> _pickFromGallery() async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      setState(() {
        _isProcessing = true;
        _error = null;
      });
      final capture = await _scannerController.analyzeImage(
        file.path,
        formats: const [BarcodeFormat.qrCode],
      );
      final value = capture?.barcodes
          .map((b) => b.rawValue)
          .firstWhere((v) => v != null && v.isNotEmpty, orElse: () => null);
      if (!mounted) return;
      setState(() => _isProcessing = false);
      if (value == null) {
        _fail(Exception(
            'Tidak ada QR yang terbaca di gambar itu. Pastikan QR terlihat jelas dan tidak terpotong.'));
        return;
      }
      await _handleRaw(value);
    } on PlatformException catch (e) {
      _fail(Exception('Gagal membuka galeri: ${e.message ?? e.code}'));
    } catch (e) {
      _fail(Exception('Gagal membaca gambar: $e'));
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Clipboard kosong')));
      return;
    }
    if (_showManual) {
      _manualController.text = text;
    } else {
      await _handleRaw(text);
    }
  }

  // ----------------------------------------------------------------- UI ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.pickOnly ? 'Scan QR Konfigurasi' : 'Scan QR',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (!widget.pickOnly)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _showManual = !_showManual;
                  _error = null;
                });
                if (_showManual) {
                  _scannerController.stop();
                } else {
                  _scannerController.start();
                }
              },
              icon: Icon(
                _showManual ? Icons.qr_code_scanner : Icons.keyboard,
                color: Colors.white70,
                size: 18,
              ),
              label: Text(
                _showManual ? 'Scan QR' : 'Input ID',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
        ],
      ),
      body: _showManual ? _buildManualInput() : _buildScanner(),
    );
  }

  Widget _buildScanner() {
    return Stack(
      children: [
        MobileScanner(
          controller: _scannerController,
          onDetect: _onDetect,
          fit: BoxFit.cover,
          errorBuilder: (context, error) => _CameraError(
            error: error,
            onGallery: _pickFromGallery,
          ),
        ),
        CustomPaint(
          painter: _ScannerOverlayPainter(),
          child: const SizedBox.expand(),
        ),
        Center(
          child: AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) =>
                Transform.scale(scale: _pulseAnimation.value, child: child),
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(
                  color: _error != null
                      ? AppTheme.error
                      : _isProcessing
                          ? AppTheme.success
                          : AppTheme.primaryColor,
                  width: 4,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: _buildCameraControls(),
        ),
        Positioned(left: 0, right: 0, bottom: 0, child: _buildBottomPanel()),
      ],
    );
  }

  Widget _buildCameraControls() {
    return ValueListenableBuilder<MobileScannerState>(
      valueListenable: _scannerController,
      builder: (context, state, _) {
        final torchOn = state.torchState == TorchState.on;
        final torchAvailable = state.torchState != TorchState.unavailable;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _RoundIconButton(
              icon: torchOn ? Icons.flash_on : Icons.flash_off,
              tooltip: 'Senter',
              onPressed: torchAvailable ? _scannerController.toggleTorch : null,
            ),
            const SizedBox(width: 16),
            _RoundIconButton(
              icon: Icons.cameraswitch_outlined,
              tooltip: 'Ganti kamera',
              onPressed: () => _scannerController.switchCamera(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBottomPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black.withValues(alpha: 0.9), Colors.transparent],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildStatus(),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SourceButton(
                    icon: Icons.photo_library_outlined,
                    label: 'Dari Galeri',
                    onPressed: _isProcessing ? null : _pickFromGallery,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SourceButton(
                    icon: Icons.content_paste_rounded,
                    label: 'Tempel',
                    onPressed: _isProcessing ? null : _pasteFromClipboard,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatus() {
    final error = _error;
    if (_isProcessing) {
      return const Column(
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 12),
          Text('Memproses…',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ],
      );
    }
    if (error != null) {
      final config = error is ApiException && error.isConfigProblem;
      return Column(
        children: [
          const Icon(Icons.error_outline, color: AppTheme.error, size: 36),
          const SizedBox(height: 8),
          Text(
            friendlyError(error),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _resume,
                icon: const Icon(Icons.refresh),
                label: const Text('Scan lagi'),
              ),
              if (config)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ServerSettingsScreen()),
                    );
                    if (mounted) _resume();
                  },
                  icon: const Icon(Icons.settings_ethernet),
                  label: const Text('Server'),
                ),
            ],
          ),
        ],
      );
    }
    return Column(
      children: [
        Text(
          widget.pickOnly
              ? 'Arahkan kamera ke QR konfigurasi'
              : 'Arahkan kamera ke QR tagihan',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.pickOnly
              ? 'QR dicetak payment-api saat npm start, atau dari menu Bagikan.'
              : 'Atau pilih screenshot QR dari galeri.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildManualInput() {
    final error = _error;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Input ID Transaksi',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Masukkan ID transaksi (kode tagihan) dari Sparkleen atau kasir.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 14),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _manualController,
            style: const TextStyle(color: Colors.white),
            autocorrect: false,
            textInputAction: TextInputAction.go,
            onSubmitted: (v) => _handleRaw(v.trim()),
            decoration: InputDecoration(
              hintText: 'Contoh: 3f2a9c1e-1b2c-…',
              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4)),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.1),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppTheme.primaryColor, width: 2),
              ),
              suffixIcon: IconButton(
                tooltip: 'Tempel',
                icon: Icon(Icons.content_paste, color: Colors.white.withValues(alpha: 0.7)),
                onPressed: _pasteFromClipboard,
              ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.error.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
              ),
              child: Text(
                friendlyError(error),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isProcessing
                ? null
                : () => _handleRaw(_manualController.text.trim()),
            child: _isProcessing
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text('Cari & Bayar',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.tooltip, this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.45),
        foregroundColor: Colors.white,
        disabledBackgroundColor: Colors.black26,
      ),
      icon: Icon(icon),
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({required this.icon, required this.label, this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.error, required this.onGallery});
  final MobileScannerException error;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, color: Colors.white54, size: 48),
              const SizedBox(height: 12),
              Text(
                denied
                    ? 'Izin kamera ditolak. Izinkan kamera di pengaturan HP, atau pilih QR dari galeri.'
                    : 'Kamera tidak bisa dibuka. Pilih QR dari galeri sebagai gantinya.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Overlay gelap dengan lubang transparan di tengah untuk area scanning
class _ScannerOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const holeSize = 250.0;
    final holeRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: holeSize,
      height: holeSize,
    );
    final rrect = RRect.fromRectAndRadius(holeRect, const Radius.circular(16));
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.6);
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ScannerOverlayPainter oldDelegate) => false;
}

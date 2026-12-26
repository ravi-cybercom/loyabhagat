import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// The authenticator setup link as a QR code, for people setting it up on a
/// computer with their phone in hand. Always dark on white, so phones can
/// read it in the dark theme too.
class SetupQr extends StatelessWidget {
  const SetupQr(this.data, {super.key});

  final String data;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: CustomPaint(
        size: const Size.square(200),
        painter: _QrPainter(
          QrImage(
            QrCode(
              payload: QrPayload.fromString(data),
              errorCorrectLevel: QrErrorCorrectLevel.medium,
            ),
          ),
        ),
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / image.moduleCount;
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(col * cell, row * cell, cell, cell),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}

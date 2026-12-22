import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// Renders a high-contrast QR matrix on an opaque white surface regardless of
/// the active theme, with a 4-module quiet zone for reliable scanning.
class StudentCardQrCode extends StatelessWidget {
  const StudentCardQrCode({super.key, required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '학생증 QR 코드',
      image: true,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _QrMatrixPainter(data),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  _QrMatrixPainter(String data)
    : _data = data,
      _qrImage = QrImage(
        QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: QrErrorCorrectLevel.medium,
        ),
      );

  static const _quietZoneModules = 4;

  final String _data;
  final QrImage _qrImage;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final offsetX = (size.width - side) / 2;
    final offsetY = (size.height - side) / 2;
    final bounds = Rect.fromLTWH(offsetX, offsetY, side, side);

    canvas.drawRect(bounds, Paint()..color = Colors.white);

    final count = _qrImage.moduleCount;
    final totalModules = count + _quietZoneModules * 2;
    final moduleSize = side / totalModules;
    final originX = offsetX + _quietZoneModules * moduleSize;
    final originY = offsetY + _quietZoneModules * moduleSize;
    final darkPaint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;

    for (var row = 0; row < count; row++) {
      final top = (originY + row * moduleSize).floorToDouble();
      final bottom = (originY + (row + 1) * moduleSize).ceilToDouble();
      for (var col = 0; col < count; col++) {
        if (!_qrImage.isDark(row, col)) continue;
        final left = (originX + col * moduleSize).floorToDouble();
        final right = (originX + (col + 1) * moduleSize).ceilToDouble();
        canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), darkPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrMatrixPainter oldDelegate) =>
      oldDelegate._data != _data;
}

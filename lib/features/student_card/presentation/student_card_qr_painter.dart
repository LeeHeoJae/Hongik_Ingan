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
          painter: _QrMatrixPainter(
            data,
            MediaQuery.devicePixelRatioOf(context),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  _QrMatrixPainter(String data, this._devicePixelRatio)
    : _data = data,
      _qrImage = QrImage(
        QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: QrErrorCorrectLevel.medium,
        ),
      );

  static const _quietZoneModules = 4;

  final String _data;
  final double _devicePixelRatio;
  final QrImage _qrImage;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final offsetX = (size.width - side) / 2;
    final offsetY = (size.height - side) / 2;
    final bounds = Rect.fromLTWH(offsetX, offsetY, side, side);

    canvas.drawRect(bounds, Paint()..color = Colors.white);

    // Every module spans the same whole number of physical pixels. Rounding each
    // edge separately would thicken dark modules and squeeze light ones, which
    // weak scanners misread. Leftover pixels widen the quiet zone.
    final count = _qrImage.moduleCount;
    final totalModules = count + _quietZoneModules * 2;
    final moduleSize =
        (side * _devicePixelRatio / totalModules).floor() / _devicePixelRatio;
    // The 1/16 pixel keeps edges off pixel centers, where rounding could go
    // either way and make modules differ by a pixel.
    final margin =
        (((side - count * moduleSize) * _devicePixelRatio / 2).floor() +
            1 / 16) /
        _devicePixelRatio;
    final originX = offsetX + margin;
    final originY = offsetY + margin;
    final darkPaint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;

    for (var row = 0; row < count; row++) {
      final top = originY + row * moduleSize;
      for (var col = 0; col < count; col++) {
        if (!_qrImage.isDark(row, col)) continue;
        final left = originX + col * moduleSize;
        canvas.drawRect(
          Rect.fromLTWH(left, top, moduleSize, moduleSize),
          darkPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrMatrixPainter oldDelegate) =>
      oldDelegate._data != _data ||
      oldDelegate._devicePixelRatio != _devicePixelRatio;
}

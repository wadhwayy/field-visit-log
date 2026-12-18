import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PhotoHelper {
  static final ImagePicker _picker = ImagePicker();

  static Future<String?> pickShopPhoto(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 640,
      imageQuality: 65,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return base64Encode(bytes);
  }

  /// Generates a lightweight PNG shop-front snapshot when testing on a
  /// simulator or desktop without a live camera.
  static Future<String> generateSampleShopPhotoBase64(String shopName) async {
    const width = 320.0;
    const height = 200.0;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));

    // Sky & pavement
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xFFE3F2FD),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 162, width, 38),
      Paint()..color = const Color(0xFFB0BEC5),
    );

    // Building facade
    canvas.drawRect(
      const Rect.fromLTWH(28, 30, 264, 132),
      Paint()..color = const Color(0xFFFFF8E1),
    );
    canvas.drawRect(
      const Rect.fromLTWH(28, 30, 264, 132),
      Paint()
        ..color = const Color(0xFF8D6E63)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Awning stripes
    for (var i = 0; i < 8; i++) {
      canvas.drawRect(
        Rect.fromLTWH(24 + i * 34.0, 62, 34, 24),
        Paint()
          ..color = i.isEven
              ? const Color(0xFF1B5E20)
              : const Color(0xFFFFFFFF),
      );
    }

    // Shop window & door
    canvas.drawRect(
      const Rect.fromLTWH(46, 98, 128, 50),
      Paint()..color = const Color(0xFF81D4FA),
    );
    canvas.drawRect(
      const Rect.fromLTWH(198, 96, 66, 66),
      Paint()..color = const Color(0xFF5D4037),
    );

    // Signboard text
    final displayTitle = shopName.trim().isEmpty
        ? 'LOCAL SHOP'
        : shopName.trim().toUpperCase();
    final paragraphBuilder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: TextAlign.center,
              maxLines: 1,
              ellipsis: '...',
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const Color(0xFF1B5E20),
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          )
          ..addText(displayTitle);
    final paragraph = paragraphBuilder.build()
      ..layout(const ui.ParagraphConstraints(width: 244));
    canvas.drawParagraph(paragraph, const Offset(38, 38));

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    return base64Encode(bytes);
  }
}

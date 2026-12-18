import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Image d'énoncé chargée depuis le stockage (mise en cache en mémoire).
class StoredImage extends StatelessWidget {
  const StoredImage({
    super.key,
    required this.path,
    required this.loader,
    this.height,
  });

  final String path;
  final Future<Uint8List> Function(String path) loader;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: loader(path),
      builder: (context, snap) {
        if (snap.hasData) {
          return Image.memory(snap.data!, height: height, fit: BoxFit.contain);
        }
        return SizedBox(
          height: height ?? 120,
          child: Center(
            child: snap.hasError
                ? const Icon(Icons.broken_image)
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

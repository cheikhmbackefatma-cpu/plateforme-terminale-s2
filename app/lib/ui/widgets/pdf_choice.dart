import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../desktop.dart';
import '../desktop_widgets.dart';
import 'maquette.dart';
import 'page_viewer.dart';

/// Choix d'un PDF sur ordinateur : invitation tant qu'il n'y a rien, puis
/// première page, nom, nombre de pages et boutons pour changer ou retirer.
class PdfChoice extends StatelessWidget {
  const PdfChoice({
    super.key,
    required this.empty,
    required this.name,
    required this.count,
    required this.status,
    required this.load,
    required this.reading,
    required this.onChoose,
    this.onRemove,
  });

  /// Explication affichée quand aucun fichier n'est choisi.
  final String empty;
  final String name;
  final int count;
  final String status;
  final Future<Uint8List> Function(int index) load;

  /// PDF en cours de lecture.
  final bool reading;
  final VoidCallback? onChoose;
  final VoidCallback? onRemove;

  static const _height = 196.0;

  @override
  Widget build(BuildContext context) => Container(
    height: _height,
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(
      color: Color(0xFFF7F8FC),
      borderRadius: desktopRadius,
      border: Border.fromBorderSide(desktopLine),
    ),
    child: reading
        ? const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 26,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              SizedBox(height: 14),
              Text('Lecture du PDF…'),
            ],
          )
        : count == 0
        ? Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const RowBadge(icon: Icons.picture_as_pdf, round: false),
              const SizedBox(height: 12),
              Text(
                empty,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: Maquette.grey),
              ),
              const SizedBox(height: 14),
              ToolbarButton(
                icon: Icons.upload_file,
                label: 'Choisir un PDF',
                onPressed: onChoose,
              ),
            ],
          )
        : Row(
            children: [
              Tooltip(
                message: 'Voir les pages',
                child: InkWell(
                  onTap: () => openPageViewer(
                    context,
                    title: name,
                    count: count,
                    load: load,
                  ),
                  child: Container(
                    width: 116,
                    height: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border.fromBorderSide(desktopLine),
                    ),
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: PageImage(load: load, index: 0),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${compte(count, 'page')} · $status',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Maquette.grey,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        ToolbarButton(
                          icon: Icons.upload_file,
                          label: 'Remplacer',
                          onPressed: onChoose,
                        ),
                        if (onRemove != null)
                          TextButton(
                            onPressed: onRemove,
                            child: const Text('Retirer'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
  );
}

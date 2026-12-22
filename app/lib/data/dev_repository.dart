import 'dart:typed_data';

import '../domain/dev_paper.dart';
import 'paper_repository.dart';

/// Devoirs (DevSen) : publication par le prof, lecture par l'élève.
class DevRepository extends PaperRepository<DevPaper> {
  DevRepository(super.client, super.store)
    : super(
        table: 'dev_papers',
        columns:
            'id, description, subject, created_at, pages, correction_pages',
        bucket: 'devsen',
        fromJson: DevPaper.fromJson,
      );

  /// Publie un devoir, ou modifie [previous]. [pages] et [correction] sont
  /// les nouvelles pages ; null = garder celles déjà en ligne.
  Future<String> save({
    DevPaper? previous,
    required String description,
    required String subject,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) => publish(
    previous: previous,
    data: {'description': description, 'subject': subject},
    kind: 'devoir',
    pages: pages,
    correction: correction,
  );
}

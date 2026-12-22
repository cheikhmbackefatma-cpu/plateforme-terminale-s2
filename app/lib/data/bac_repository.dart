import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/bac_paper.dart';
import 'paper_repository.dart';

/// L'épreuve (année, session, matière) est déjà publiée.
class BacPaperExists implements Exception {}

/// Épreuves du bac (BacSen) : publication par le prof, lecture par l'élève.
class BacRepository extends PaperRepository<BacPaper> {
  BacRepository(super.client, super.store)
    : super(
        table: 'bac_papers',
        columns: 'id, year, session, subject, pages, correction_pages',
        bucket: 'bacsen',
        fromJson: BacPaper.fromJson,
      );

  /// Publie une épreuve, ou modifie [previous]. [pages] et [correction] sont
  /// les nouvelles pages ; null = garder celles déjà en ligne.
  Future<String> save({
    BacPaper? previous,
    required int year,
    required BacSession session,
    required String subject,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) async {
    try {
      return await publish(
        previous: previous,
        data: {'year': year, 'session': session.name, 'subject': subject},
        kind: 'epreuve',
        pages: pages,
        correction: correction,
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw BacPaperExists();
      rethrow;
    }
  }
}

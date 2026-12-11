import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum LegalKind { privacy, terms }

class LegalDocument {
  const LegalDocument({
    required this.id,
    required this.version,
    required this.effectiveOn,
    required this.titleFr,
    required this.contentFr,
    this.titleEn,
    this.contentEn,
  });

  factory LegalDocument.fromJson(Map<String, dynamic> row) => LegalDocument(
    id: row['id'] as String,
    version: row['version'] as String,
    effectiveOn: DateTime.parse(row['effective_on'] as String),
    titleFr: row['title_fr'] as String,
    contentFr: row['content_fr'] as String,
    titleEn: row['title_en'] as String?,
    contentEn: row['content_en'] as String?,
  );

  final String id;
  final String version;
  final DateTime effectiveOn;
  final String titleFr;
  final String contentFr;
  final String? titleEn;
  final String? contentEn;

  String displayedLanguage(String requested) =>
      requested == 'en' && titleEn != null && contentEn != null ? 'en' : 'fr';
}

typedef LegalConsent = ({
  String privacyId,
  String privacyVersion,
  String? termsId,
  String? termsVersion,
  String language,
});

class RegistrationLegal {
  const RegistrationLegal(this.privacy, this.terms, {this.required = true});
  final LegalDocument? privacy;
  final LegalDocument? terms;
  final bool required;

  LegalDocument? document(LegalKind kind) =>
      kind == LegalKind.privacy ? privacy : terms;

  LegalConsent? consent(String language) {
    final policy = privacy;
    final conditions = terms;
    if (!required || policy == null) return null;
    return (
      privacyId: policy.id,
      privacyVersion: policy.version,
      termsId: conditions?.id,
      termsVersion: conditions?.version,
      language: language == 'en' ? 'en' : 'fr',
    );
  }
}

final registrationLegalClientProvider = Provider<SupabaseClient?>(
  (ref) => null,
);

Future<RegistrationLegal> loadRegistrationLegal(SupabaseClient client) async {
  final Map<String, dynamic> data;
  try {
    data = await client.rpc<Map<String, dynamic>>('current_registration_legal');
  } on PostgrestException catch (error) {
    // The agreement migration is activated only after legal publication.
    if (error.code == 'PGRST202') {
      Future<LegalDocument?> load(String kind) async {
        try {
          final row = await client.rpc<Map<String, dynamic>?>(
            'current_app_legal',
            params: {'p_kind': kind},
          );
          return row == null ? null : LegalDocument.fromJson(row);
        } on PostgrestException catch (error) {
          if (error.code == 'PGRST202') return null;
          rethrow;
        }
      }

      final docs = await Future.wait([load('privacy'), load('terms')]);
      return RegistrationLegal(docs[0], docs[1]);
    }
    rethrow;
  }
  LegalDocument? parse(String key) {
    final row = data[key];
    return row == null
        ? null
        : LegalDocument.fromJson(row as Map<String, dynamic>);
  }

  return RegistrationLegal(parse('privacy'), parse('terms'));
}

final registrationLegalProvider = FutureProvider.autoDispose<RegistrationLegal>(
  (ref) async {
    final client = ref.watch(registrationLegalClientProvider);
    return client == null
        ? const RegistrationLegal(null, null)
        : loadRegistrationLegal(client);
  },
  retry: (_, _) => null,
);

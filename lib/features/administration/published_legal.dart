import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../authentication/application/registration_legal.dart';
import '../household/household_data.dart';
import 'mobile_content.dart';

final publishedLegalProvider = FutureProvider.autoDispose
    .family<LegalDocument?, String>((ref, kind) async {
      final client = ref.watch(householdClientProvider);
      if (client == null) return null;
      final row = await client.rpc<Map<String, dynamic>?>(
        'current_app_legal',
        params: {'p_kind': kind},
      );
      return row == null ? null : LegalDocument.fromJson(row);
    }, retry: (_, _) => null);
Future<void> showPublishedLegal(
  BuildContext context,
  String kind, {
  bool registration = false,
}) async {
  await showAppSheet<void>(
    context: context,
    builder: (_) => _PublishedLegalSheet(kind, registration),
  );
}

class _PublishedLegalSheet extends ConsumerWidget {
  const _PublishedLegalSheet(this.kind, this.registration);
  final String kind;
  final bool registration;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final state = registration
        ? ref
              .watch(registrationLegalProvider)
              .whenData(
                (value) => value.document(LegalKind.values.byName(kind)),
              )
        : ref.watch(publishedLegalProvider(kind));
    final document = state.asData?.value;
    final english = document?.displayedLanguage(context.languageCode) == 'en';
    final title = english ? document?.titleEn : document?.titleFr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppSheetTitle(
          title ?? (kind == 'privacy' ? s.accountPrivacy : s.accountTerms),
          caption: document == null
              ? null
              : s.legalVersionDate(
                  document.version,
                  DateFormat.yMMMd(context.languageCode)
                      .format(document.effectiveOn),
                  english ? 'English' : 'Français',
                ),
        ),
        if (state.isLoading)
          const AppLoadingIndicator()
        else if (state.hasError || document == null) ...[
          Text(
            s.legalDocumentsUnavailable,
            style: const TextStyle(color: AppColors.navy),
          ),
          TextButton(
            onPressed: () {
              if (registration) {
                ref.invalidate(registrationLegalProvider);
              } else {
                ref.invalidate(publishedLegalProvider(kind));
              }
            },
            child: Text(s.authRetry),
          ),
        ] else
          MarkdownBody(
            data: english ? document.contentEn! : document.contentFr,
            selectable: true,
            imageBuilder: (_, _, _) => const SizedBox.shrink(),
            onTapLink: (_, target, _) async {
              final uri = publicHttps(target);
              if (uri != null) {
                try {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (_) {}
              }
            },
          ),
        const AppSheetCancel(),
      ],
    );
  }
}

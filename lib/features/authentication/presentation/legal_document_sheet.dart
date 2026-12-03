import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../administration/published_legal.dart';
import '../../../core/widgets/design_system.dart';
import '../application/registration_legal.dart';

class LegalAgreementRow extends StatefulWidget {
  const LegalAgreementRow({
    required this.checked,
    required this.onChanged,
    super.key,
  });
  final bool checked;
  final ValueChanged<bool>? onChanged;

  @override
  State<LegalAgreementRow> createState() => _LegalAgreementRowState();
}

class _LegalAgreementRowState extends State<LegalAgreementRow> {
  final _privacy = TapGestureRecognizer();
  final _terms = TapGestureRecognizer();

  @override
  void dispose() {
    _privacy.dispose();
    _terms.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    _privacy.onTap = () => showLegalDocument(context, LegalKind.privacy);
    _terms.onTap = () => showLegalDocument(context, LegalKind.terms);
    const link = TextStyle(
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w700,
    );
    return Row(
      children: [
        Semantics(
          label: s.legalAgreementRequired,
          child: Checkbox(
            value: widget.checked,
            onChanged: widget.onChanged == null
                ? null
                : (value) => widget.onChanged!(value == true),
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: s.legalAgreementLead),
                TextSpan(
                  text: s.legalPrivacyLink,
                  style: link,
                  recognizer: _privacy,
                ),
                TextSpan(text: s.legalAgreementJoin),
                TextSpan(
                  text: s.legalTermsLink,
                  style: link,
                  recognizer: _terms,
                ),
                const TextSpan(text: '.'),
              ],
            ),
            style: AppTypography.body(12, AppColors.navy),
          ),
        ),
      ],
    );
  }
}

Future<void> showLegalDocument(BuildContext context, LegalKind kind) =>
    showPublishedLegal(context, kind.name, registration: true);

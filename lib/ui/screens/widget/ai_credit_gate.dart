import 'package:flutter/material.dart';
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/ui/screens/widget/ai_top_up_sheet.dart';

/// Call this right before any AI request.
///
/// * Enough credits (or unlimited / balance not loaded) -> returns true.
/// * Credits finished -> opens the same "Top Up AI Credits" sheet as the
///   Plan Usage screen. After a successful purchase the balance is reloaded
///   and true is returned only if it now covers [required].
///
/// ```dart
/// if (!await ensureAiCredits(context, provider) || !mounted) return;
/// ```
Future<bool> ensureAiCredits(
    BuildContext context,
    AiHubProvider provider, {
      int required = 1,
    }) async {
  bool enough() =>
      !provider.creditsLoaded ||
          provider.isUnlimitedCredits ||
          provider.availableCredits >= required;

  if (enough()) return true;

  final bought = await AiTopUp.show(context);
  if (!bought) return false;

  await provider.loadCredits();
  return enough();
}

/// "GET CREDITS" button action. The AI buttons turn into GET CREDITS when
/// `provider.hasNoCredits` (balance comes from the plan usage API).
///
/// Opens the top up sheet, then ALWAYS calls the credits API again, so the
/// buttons switch back to their normal labels as soon as credits exist.
Future<void> getAiCredits(BuildContext context, AiHubProvider provider) async {
  await AiTopUp.show(context);
  await provider.loadCredits();
}
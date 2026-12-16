import 'package:flutter/material.dart';
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/network/provider/plan_provider.dart';

bool _planScreenOpening = false;

/// Call before every AI action.
/// true  = credits available, continue.
/// false = credits finished; the plan screen has been opened.
Future<bool> ensureAiCredits(BuildContext context, AiHubProvider ai) async {
  if (_planScreenOpening) return false;
  _planScreenOpening = true;
  try {
    await ai.loadCredits(); // latest balance from the server
    // If the balance could not be loaded, the server decides.
    if (!ai.hasNoCredits) return true;

    // Active plan -> MySubscriptionScreen, otherwise -> FreePlanScreen.
    final hasActivePlan = await PlanProvider().fetchMySubscription();
    if (!context.mounted) return false;
    await Navigator.pushNamed(
      context,
      hasActivePlan ? '/MySubscriptionScreen' : '/FreePlanScreen',
      arguments: hasActivePlan ? null : {'showSkip': true},
    );
    await ai.loadCredits(); // the user may have bought credits
    return false;
  } finally {
    _planScreenOpening = false;
  }
}
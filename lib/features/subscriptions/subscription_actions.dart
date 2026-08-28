import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/models/subscription_model.dart';
import '../../shared/providers/providers.dart';

/// Single cancellation path shared by the subscription card toggle and the
/// detail panel. Always asks for confirmation first, and only on confirm does
/// it persist `isActive: false` through the Firestore-backed
/// [firestoreServiceProvider].
///
/// Returns `true` when the subscription was cancelled (confirmed and
/// persisted), `false` when the user declined, dismissed the dialog, or the
/// write failed.
Future<bool> cancelSubscriptionWithConfirmation({
  required BuildContext context,
  required WidgetRef ref,
  required String userId,
  required SubscriptionModel sub,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Aboneliği İptal Et'),
      content: Text(
        '${sub.serviceName} aboneliğini iptal etmek istediğinize emin misiniz?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Evet, İptal Et'),
        ),
      ],
    ),
  );

  if (confirmed != true) return false;

  try {
    await ref
        .read(firestoreServiceProvider)
        .updateSubscription(userId, sub.copyWith(isActive: false));
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Abonelik iptal edilemedi: $e'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
    return false;
  }
}

/// Re-activates a cancelled subscription directly (no confirmation needed),
/// persisting `isActive: true` through the same [firestoreServiceProvider]
/// update path. Returns `true` on success.
Future<bool> reactivateSubscription({
  required WidgetRef ref,
  required String userId,
  required SubscriptionModel sub,
}) async {
  try {
    await ref
        .read(firestoreServiceProvider)
        .updateSubscription(userId, sub.copyWith(isActive: true));
    return true;
  } catch (e) {
    return false;
  }
}

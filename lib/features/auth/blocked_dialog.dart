import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/session_guard.dart';
import '../risk_hold/risk_widgets.dart';

/// Tells a blocked Manager, once, why they are back on Login.
void showPendingBlockDialog(BuildContext context, SessionGuard guard) {
  final block = guard.takePendingBlock();
  if (block == null) return;
  final merchant = block.merchantName;
  unawaited(
    showRiskInfoDialog(
      context,
      title: block.deleted ? 'Access removed' : 'Access deactivated',
      message: block.deleted
          ? 'Your access to $merchant has been removed. Please contact the merchant owner.'
          : 'Your access to $merchant is deactivated. Please contact the merchant owner.',
      positiveText: 'OK',
      dismissible: false,
    ),
  );
}

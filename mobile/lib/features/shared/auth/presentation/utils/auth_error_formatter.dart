import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../../domain/exceptions/auth_flow_exception.dart';

String formatAuthErrorMessage(Object? error) {
  final errStr = error.toString();
  if (errStr.contains('invalid-verification-code')) {
    return 'Mã xác thực không chính xác, vui lòng thử lại.';
  }
  if (errStr.contains('invalid-phone-number') ||
      errStr.contains('17042') ||
      errStr.contains('format of the phone number')) {
    return 'Số điện thoại không hợp lệ, vui lòng kiểm tra lại.';
  }
  if (errStr.contains('too-many-requests')) {
    return 'Bạn đã gửi yêu cầu quá nhiều lần. Vui lòng thử lại sau.';
  }
  if (errStr.contains('credential-already-in-use')) {
    return 'Số điện thoại này đã được liên kết với một tài khoản khác.';
  }
  return 'Có lỗi xảy ra, vui lòng thử lại: ${errStr.split("]").last.trim()}';
}

void handleAuthListenerUpdate(
  BuildContext context,
  AsyncValue state, {
  bool replaceOnNextStep = false,
  bool handleAuthFlowExceptions = true,
}) {
  if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;

  if (!state.isLoading && state.hasError) {
    final error = state.error;
    if (handleAuthFlowExceptions && error is RegistrationRequiredException) {
      if (replaceOnNextStep) {
        context.pushReplacement(
          '/auth/complete-registration',
          extra: error.registrationToken,
        );
      } else {
        context.push(
          '/auth/complete-registration',
          extra: error.registrationToken,
        );
      }
    } else if (handleAuthFlowExceptions &&
        error is PhoneVerificationRequiredException) {
      if (replaceOnNextStep) {
        context.pushReplacement('/auth/link-phone');
      } else {
        context.push('/auth/link-phone');
      }
    } else {
      AppDialog.showErrorDialog(
        context,
        message: formatAuthErrorMessage(error),
      );
    }
  }

  if (!state.isLoading && !state.hasError && state.value != null) {
    // The router resolves onboarding and the account's saved app mode.
    context.go('/auth');
  }
}

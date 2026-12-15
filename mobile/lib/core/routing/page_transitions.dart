import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PageTransitions {
  static const Duration _slideDuration = Duration(milliseconds: 250);
  static const Duration _slideReverseDuration = Duration(milliseconds: 200);
  static const Duration _fadeDuration = Duration(milliseconds: 200);
  static const Duration _fadeReverseDuration = Duration(milliseconds: 160);
  static const Curve _nativeCurve = Cubic(0.2, 0.0, 0.0, 1.0);

  static CustomTransitionPage<T> slideRightToLeft<T>({
    required Widget child,
    required LocalKey key,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      child: child,
      transitionDuration: _slideDuration,
      reverseTransitionDuration: _slideReverseDuration,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final primaryCurve = CurvedAnimation(
          parent: animation,
          curve: _nativeCurve,
          reverseCurve: Curves.easeInCubic,
        );
        final secondaryCurve = CurvedAnimation(
          parent: secondaryAnimation,
          curve: _nativeCurve,
          reverseCurve: Curves.easeInCubic,
        );

        final incomingSlide = Tween<Offset>(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(primaryCurve);

        final outgoingParallax = Tween<Offset>(
          begin: Offset.zero,
          end: const Offset(-0.18, 0.0),
        ).animate(secondaryCurve);

        return SlideTransition(
          position: outgoingParallax,
          child: SlideTransition(
            position: incomingSlide,
            child: child,
          ),
        );
      },
    );
  }

  static CustomTransitionPage<T> fadeTransition<T>({
    required Widget child,
    required LocalKey key,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      child: child,
      transitionDuration: _fadeDuration,
      reverseTransitionDuration: _fadeReverseDuration,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(opacity: curved, child: child);
      },
    );
  }
}

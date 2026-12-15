import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';
import 'package:mobile/core/widgets/mascot/lambe_mascot.dart';

/// Floating Action Button linh vật Chatbot AI trên màn hình trang chủ khách hàng.
class HomeChatbotMascotFab extends StatefulWidget {
  final VoidCallback? onChatTap;

  const HomeChatbotMascotFab({
    super.key,
    this.onChatTap,
  });

  @override
  State<HomeChatbotMascotFab> createState() => _HomeChatbotMascotFabState();
}

class _HomeChatbotMascotFabState extends State<HomeChatbotMascotFab>
    with WidgetsBindingObserver {
  bool _showBubble = true;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground != foreground) {
      setState(() => _foreground = foreground);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRouteActive = ModalRoute.of(context)?.isCurrent ?? true;
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final isPlaying = _foreground && isRouteActive && tickerEnabled;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // 1. Bong bóng chào hỏi (AnimatedSwitcher để đóng/mở mượt mà)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.0).animate(animation),
                alignment: Alignment.bottomRight,
                child: child,
              ),
            );
          },
          child: _showBubble
              ? Container(
                  key: const ValueKey('mascot_greeting_bubble'),
                  margin: const EdgeInsets.only(bottom: 8, right: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  constraints: const BoxConstraints(maxWidth: 230),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLowest.withValues(
                      alpha: 0.96,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.2),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _handleTap(context),
                          child: const Text(
                            '✨ Em ở đây, cần tư vấn sắc đẹp không ạ?',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.onSurface,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: () => setState(() => _showBubble = false),
                        child: const Padding(
                          padding: EdgeInsets.all(2.0),
                          child: Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: AppColors.outline,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('mascot_bubble_hidden')),
        ),

        // 2. Linh vật nổi trực tiếp (không nền tròn, không chấm xanh)
        RepaintBoundary(
          child: AppPressScale(
            pressedScale: 0.94,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleTap(context),
              child: LambeMascot(
                size: 76,
                showShadow: true,
                showSparkles: true,
                onTap: () => _handleTap(context),
                isPlaying: isPlaying,
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _handleTap(BuildContext context) {
    if (widget.onChatTap != null) {
      widget.onChatTap!();
    } else {
      context.push('/ai-consultation');
    }
  }
}

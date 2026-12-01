import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../bloc/incoming_call_bloc.dart';

class IncomingCallScreen extends StatelessWidget {
  const IncomingCallScreen({super.key, required this.callerName});

  final String callerName;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.88);
    return BlocProvider(
      create: (_) => IncomingCallBloc(),
      child: BlocListener<IncomingCallBloc, IncomingCallState>(
        listener: (context, state) {
          final navigator = Navigator.of(context);
          switch (state.status) {
            case IncomingCallStatus.accepted:
              navigator.pushReplacementNamed(
                AppRoutes.videoCall,
                arguments: callerName,
              );
            case IncomingCallStatus.declined:
              navigator.maybePop();
            case IncomingCallStatus.ringing:
              break;
          }
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            body: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: AppColors.incomingCallGradient,
              ),
              child: SafeArea(
                child: ContentWidth(
                  child: Builder(
                    builder: (context) {
                      final bloc = context.read<IncomingCallBloc>();
                      return FillScrollView(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            const SizedBox(height: 40),
                            Text(
                              AppStrings.incomingCallRequest,
                              style: TextStyle(fontSize: 12.5, color: soft),
                            ),
                            const Spacer(flex: 3),
                            Container(
                              width: 145,
                              height: 145,
                              padding: const EdgeInsets.all(7),
                              decoration: const BoxDecoration(
                                color: AppColors.avatarRing,
                                shape: BoxShape.circle,
                              ),
                              child: LetterAvatar(
                                name: callerName,
                                size: 131,
                                fontSize: 66,
                                background: AppColors.avatarTint,
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              callerName,
                              style: const TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                                color: AppColors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              AppStrings.videoCallRequestLower,
                              style: TextStyle(fontSize: 16.5, color: soft),
                            ),
                            const SizedBox(height: 22),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimensions.lg,
                              ),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusPill,
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  AppStrings.callsCountKpi,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11.5, color: soft),
                                ),
                              ),
                            ),
                            const Spacer(flex: 4),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 55,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  _CallAction(
                                    color: AppColors.decline,
                                    icon: Icons.call_end_rounded,
                                    label: AppStrings.decline,
                                    onTap: () =>
                                        bloc.add(const IncomingCallDeclined()),
                                  ),
                                  _CallAction(
                                    color: AppColors.accept,
                                    icon: Icons.videocam_rounded,
                                    label: AppStrings.accept,
                                    onTap: () =>
                                        bloc.add(const IncomingCallAccepted()),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimensions.pagePadding,
                              ),
                              child: Text(
                                AppStrings.incomingFooter,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: soft),
                              ),
                            ),
                            const SizedBox(height: 28),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CallAction extends StatelessWidget {
  const _CallAction({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.92,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 77,
            height: 77,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Icon(icon, size: 34, color: AppColors.white),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.white),
          ),
        ],
      ),
    );
  }
}

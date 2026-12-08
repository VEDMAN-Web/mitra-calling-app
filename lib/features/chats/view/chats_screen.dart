import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/screen_header.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/chat_preview.dart';
import '../bloc/chats_bloc.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ScreenHeader(
            title: AppStrings.messagesTitle,
            subtitle: AppStrings.messagesSubtitle,
          ),
          const SizedBox(height: AppDimensions.md),
          Expanded(
            child: BlocConsumer<ChatsBloc, ChatsState>(
              // A refresh error while chats are on screen: tell the user.
              listenWhen: (a, b) =>
                  a.errorMessage != b.errorMessage &&
                  b.errorMessage != null &&
                  b.status == ChatsStatus.success,
              listener: (context, state) => ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(state.errorMessage!),
                    behavior: SnackBarBehavior.floating,
                  ),
                ),
              builder: (context, state) {
                if (state.isLoading) return const _ChatsShimmer();
                if (state.status == ChatsStatus.failure) {
                  return _ErrorView(
                    message: state.errorMessage ?? AppStrings.somethingWentWrong,
                    onRetry: () =>
                        context.read<ChatsBloc>().add(const ChatsLoaded()),
                  );
                }
                return RefreshIndicator(
                  color: AppColors.pinkDeep,
                  onRefresh: () {
                    final bloc = context.read<ChatsBloc>();
                    bloc.add(const ChatsRefreshed(fromFirstPage: true));
                    return bloc.stream
                        .firstWhere((s) => !s.isRefreshing && !s.isLoading)
                        .timeout(
                          const Duration(seconds: 30),
                          onTimeout: () => bloc.state,
                        );
                  },
                  child: state.chats.isEmpty
                      ? const _EmptyView()
                      : NotificationListener<Notification>(
                          onNotification: (n) {
                            _maybeLoadNextPage(context, n);
                            return false;
                          },
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimensions.pagePadding,
                            ),
                            children: [
                              for (final (i, chat) in state.chats.indexed)
                                FadeSlideIn(
                                  key: ValueKey('chat-${chat.id}'),
                                  // Stagger within each page, so appended
                                  // pages animate in without a long wait.
                                  delay: Duration(
                                    milliseconds: (i % ChatsBloc.pageSize) * 70,
                                  ),
                                  child: GestureDetector(
                                    key: ValueKey('chat-tile-${chat.id}'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _openChat(context, chat),
                                    child: _ChatTile(chat: chat),
                                  ),
                                ),
                              if (state.isLoadingMore)
                                const Padding(
                                  key: ValueKey('chats-loading-more'),
                                  padding: EdgeInsets.symmetric(
                                    vertical: AppDimensions.md,
                                  ),
                                  child: Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: AppColors.pinkDeep,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for the next page when the list is scrolled near its end, or when
/// the first page is too short to scroll at all. The bloc ignores the
/// request while one is running or when no more pages exist.
void _maybeLoadNextPage(BuildContext context, Notification n) {
  final ScrollMetrics metrics;
  // Overscroll: pulling up at the very bottom (Android) still asks.
  if (n is ScrollUpdateNotification ||
      n is ScrollEndNotification ||
      n is OverscrollNotification) {
    metrics = (n as ScrollNotification).metrics;
  } else if (n is ScrollMetricsNotification) {
    metrics = n.metrics;
  } else {
    return;
  }
  if (metrics.axis != Axis.vertical || metrics.extentAfter > 200) return;
  final state = context.read<ChatsBloc>().state;
  if (!state.hasMore || state.isLoadingMore || state.isRefreshing) return;
  // After a failed page, wait for the user to scroll again rather than
  // retrying on every layout change.
  if (n is ScrollMetricsNotification && state.errorMessage != null) return;
  context.read<ChatsBloc>().add(const ChatsNextPageRequested());
}

/// Opens the chat; the list reloads on return (unread counts, new
/// messages).
Future<void> _openChat(BuildContext context, ChatPreview chat) async {
  final bloc = context.read<ChatsBloc>();
  await Navigator.of(context).pushNamed(AppRoutes.chatDetails, arguments: chat);
  if (!bloc.isClosed) bloc.add(const ChatsRefreshed());
}

/// Skeleton rows while the chat list loads.
class _ChatsShimmer extends StatelessWidget {
  const _ChatsShimmer();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView.builder(
        key: const ValueKey('chats-loading'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.pagePadding,
        ),
        itemCount: 6,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.symmetric(vertical: AppDimensions.md),
          child: Row(
            children: [
              ShimmerBox(
                width: AppDimensions.avatarSize,
                height: AppDimensions.avatarSize,
                radius: 18,
              ),
              SizedBox(width: AppDimensions.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 120, height: 14),
                    SizedBox(height: 8),
                    ShimmerBox(width: double.infinity, height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    // A scrollable so pull-to-refresh works on the empty state.
    return ListView(
      key: const ValueKey('chats-empty'),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.5,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 56,
                  color: AppColors.pinkSoft,
                ),
                const SizedBox(height: AppDimensions.md),
                Text(AppStrings.noChats, style: AppTypography.sectionTitle),
                const SizedBox(height: 4),
                Text(
                  AppStrings.noChatsHint,
                  style: AppTypography.screenSubtitle,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('chats-error'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 56,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppDimensions.xl),
            SizedBox(
              width: 160,
              child: PrimaryButton(label: AppStrings.retry, onPressed: onRetry),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat});

  final ChatPreview chat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          AvatarImage(asset: chat.avatar, size: AppDimensions.avatarSize),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(chat.name, style: AppTypography.bodyBold),
                const SizedBox(height: 2),
                Text(
                  chat.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(chat.time, style: AppTypography.captionSmall),
              if (chat.unread > 0) ...[
                const SizedBox(height: 6),
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.pinkDeep,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${chat.unread}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

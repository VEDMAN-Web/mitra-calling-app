import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/coin_chip.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/models/chat_preview.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../wallet/bloc/wallet_bloc.dart';
import '../bloc/chat_details_bloc.dart';

/// One conversation: messages from the API (paged, older ones load while
/// scrolling up), the video-call rate and the message field. New messages
/// arrive live over the chat socket.
class ChatDetailsScreen extends StatelessWidget {
  const ChatDetailsScreen({super.key, required this.chat});

  final ChatPreview chat;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => ChatDetailsBloc(
        repository: ctx.read<ChatRepository>(),
        conversationId: chat.id,
        partnerId: chat.partnerId,
      )..add(const ChatDetailsLoaded()),
      child: _ChatDetailsView(chat: chat),
    );
  }
}

class _ChatDetailsView extends StatelessWidget {
  const _ChatDetailsView({required this.chat});

  final ChatPreview chat;

  void _comingSoon(BuildContext context, String action) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$action ${chat.name} coming soon'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        children: [
          _Header(
            chat: chat,
            onMenu: () => _comingSoon(context, 'Options for'),
          ),
          Expanded(
            child: Stack(
              children: [
                const Positioned.fill(child: _MessagesBody()),
                Positioned(
                  right: AppDimensions.lg,
                  bottom: AppDimensions.lg,
                  child: _CallRatePill(
                    onTap: () => _comingSoon(context, 'Calling'),
                  ),
                ),
              ],
            ),
          ),
          const _Composer(),
        ],
      ),
    );
  }
}

/// Purple bar: back, avatar with online dot, name, balance and menu.
class _Header extends StatelessWidget {
  const _Header({required this.chat, required this.onMenu});

  final ChatPreview chat;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.headerGradient),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: AppDimensions.headerHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
            child: Row(
              children: [
                _RoundButton(
                  key: const ValueKey('chat-back'),
                  icon: Icons.arrow_back_rounded,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: AppDimensions.sm),
                SizedBox(
                  width: 42,
                  height: 42,
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: AvatarImage(
                          asset: chat.avatar,
                          size: 39,
                          radius: 20,
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: AppColors.online,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppDimensions.md),
                Expanded(
                  child: Text(
                    chat.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.sectionTitle.copyWith(
                      color: Colors.white,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: AppDimensions.sm),
                BlocBuilder<WalletBloc, WalletState>(
                  buildWhen: (a, b) => a.balance != b.balance,
                  builder: (context, state) => CoinChip(coins: state.balance),
                ),
                const SizedBox(width: AppDimensions.sm),
                _RoundButton(
                  key: const ValueKey('chat-menu'),
                  icon: Icons.more_vert_rounded,
                  onTap: onMenu,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 20, color: AppColors.heading),
      ),
    );
  }
}

/// Loading / error / empty / message list.
class _MessagesBody extends StatelessWidget {
  const _MessagesBody();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ChatDetailsBloc, ChatDetailsState>(
      builder: (context, state) {
        if (state.isLoading) {
          return const Center(
            key: ValueKey('chat-messages-loading'),
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.purpleBright,
              ),
            ),
          );
        }
        if (state.status == ChatDetailsStatus.failure) {
          return _ErrorView(
            message: state.errorMessage ?? 'Something went wrong.',
            onRetry: () =>
                context.read<ChatDetailsBloc>().add(const ChatDetailsLoaded()),
          );
        }
        if (state.messages.isEmpty) return const _EmptyView();
        return _MessageList(state: state);
      },
    );
  }
}

/// Newest at the bottom; scrolling up loads older pages.
class _MessageList extends StatefulWidget {
  const _MessageList({required this.state});

  final ChatDetailsState state;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  final _controller = ScrollController();

  /// Older messages start loading this close to the top (logical px).
  static const double _loadOlderExtent = 300;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_maybeLoadOlder);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadOlder());
  }

  @override
  void didUpdateWidget(covariant _MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A short page may not fill the screen (nothing to scroll): keep
    // loading until it does or there is nothing older.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadOlder());
  }

  void _maybeLoadOlder() {
    if (!mounted || !_controller.hasClients) return;
    final s = widget.state;
    if (!s.hasMore || s.isLoadingMore || s.loadMoreFailed) return;
    final position = _controller.position;
    // The list is reversed: the top (oldest) is the max scroll extent.
    if (position.maxScrollExtent - position.pixels <= _loadOlderExtent) {
      context.read<ChatDetailsBloc>().add(const ChatDetailsOlderRequested());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    // Chronological entries (time labels between groups), then newest
    // first for the reversed list.
    final entries = <Object>[];
    DateTime? previous;
    for (final m in s.messages) {
      final at = m.createdAt;
      if (at != null &&
          (previous == null ||
              !_sameDay(previous, at) ||
              at.difference(previous).inMinutes >= 15)) {
        entries.add(at);
      }
      if (at != null) previous = at;
      entries.add(m);
    }
    final reversed = entries.reversed.toList();
    final showTop = s.hasMore || s.isLoadingMore || s.loadMoreFailed;

    // A short chat sits at the top (as in the design); a long one scrolls
    // with the newest message at the bottom.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.builder(
        key: const ValueKey('chat-messages'),
        controller: _controller,
        reverse: true,
        shrinkWrap: true,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.lg,
          AppDimensions.md,
          AppDimensions.lg,
          // Room so the last message is not hidden under the rate pill.
          72,
        ),
        itemCount: reversed.length + (showTop ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == reversed.length) {
            return _OlderLoader(
              failed: s.loadMoreFailed,
              onRetry: () => context.read<ChatDetailsBloc>().add(
                const ChatDetailsOlderRequested(),
              ),
              retryBlocked: s.isLoadingMore,
            );
          }
          final entry = reversed[i];
          if (entry is DateTime) return _TimeLabel(time: entry);
          final m = entry as ChatMessage;
          return Padding(
            key: ValueKey('msg-${m.id}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Align(
              alignment: m.fromMe
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: m.type == ChatMessageType.call
                  ? _CallChip(message: m)
                  : _TextBubble(message: m),
            ),
          );
        },
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Spinner (or "tap to retry") above the oldest loaded message.
class _OlderLoader extends StatelessWidget {
  const _OlderLoader({
    required this.failed,
    required this.onRetry,
    required this.retryBlocked,
  });

  final bool failed;
  final VoidCallback onRetry;
  final bool retryBlocked;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const ValueKey('chat-older-loader'),
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
      child: Center(
        child: failed
            ? TextButton(
                onPressed: retryBlocked ? null : onRetry,
                child: Text(
                  AppStrings.loadMoreFailed,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.pinkDeep,
                  ),
                ),
              )
            : const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.purpleBright,
                ),
              ),
      ),
    );
  }
}

/// Centered time between message groups, e.g. "9:44 AM".
class _TimeLabel extends StatelessWidget {
  const _TimeLabel({required this.time});

  final DateTime time;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String format(DateTime time, DateTime now) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final clock =
        '$hour:${time.minute.toString().padLeft(2, '0')} '
        '${time.hour < 12 ? 'AM' : 'PM'}';
    final today = DateTime(now.year, now.month, now.day);
    final days = today
        .difference(DateTime(time.year, time.month, time.day))
        .inDays;
    if (days == 0) return clock;
    if (days == 1) return 'Yesterday, $clock';
    final date = '${time.day} ${_months[time.month - 1]}';
    return time.year == now.year
        ? '$date, $clock'
        : '$date ${time.year}, $clock';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.sm),
      child: Center(
        child: Text(
          format(time, DateTime.now()),
          style: AppTypography.captionSmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Call record: pink "Rejected" / "Missed", or purple "Video call · 0:42".
class _CallChip extends StatelessWidget {
  const _CallChip({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final answered = message.isAnsweredCall;
    final String label;
    final IconData icon;
    if (answered) {
      final s = message.callSeconds ?? 0;
      label =
          '${AppStrings.callVideo} · '
          '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
      icon = Icons.videocam_rounded;
    } else {
      label = message.callStatus == 'missed'
          ? AppStrings.callMissed
          : AppStrings.callRejected;
      icon = Icons.phone_missed_rounded;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: answered ? null : AppColors.pinkDeep,
        gradient: answered ? AppColors.headerGradient : null,
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTypography.captionSmall.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TextBubble extends StatelessWidget {
  const _TextBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    const r = Radius.circular(18);
    const tail = Radius.circular(4);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.72,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: mine ? AppColors.headerGradient : null,
          color: mine ? null : AppColors.pinkTint,
          borderRadius: BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: mine ? r : tail,
            bottomRight: mine ? tail : r,
          ),
        ),
        child: Text(
          message.text,
          style: AppTypography.body.copyWith(
            color: mine ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Floating "💎 2,100 / Min" video-call rate.
class _CallRatePill extends StatelessWidget {
  const _CallRatePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      key: const ValueKey('chat-call-rate'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.purpleBright, AppColors.pinkDeep],
          ),
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleBright.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(AppImages.diamondIcon, width: 20, height: 20),
            const SizedBox(width: 8),
            Text(
              AppStrings.chatCallRate,
              style: AppTypography.bodyBold.copyWith(
                color: Colors.white,
                fontSize: 17,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom panel: message field and Send button (`message:send` over the
/// chat socket). The field clears once the message is saved; a failed send
/// keeps the text and shows why.
class _Composer extends StatefulWidget {
  const _Composer();

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _controller = TextEditingController();

  /// Text that was sent and is waiting for its ack.
  String? _pending;

  void _send() {
    final bloc = context.read<ChatDetailsBloc>();
    final text = _controller.text.trim();
    if (text.isEmpty || bloc.state.isSending) return;
    _pending = text;
    bloc.add(ChatDetailsMessageSent(text));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ChatDetailsBloc, ChatDetailsState>(
      listenWhen: (a, b) => a.isSending && !b.isSending,
      listener: (context, state) {
        final sent = _pending;
        _pending = null;
        if (state.sendError == null) {
          // Saved: clear the field (unless the user typed something new).
          if (sent != null && _controller.text.trim() == sent) {
            _controller.clear();
          }
          return;
        }
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const ValueKey('chat-send-error'),
              content: Text(state.sendError!),
              behavior: SnackBarBehavior.floating,
            ),
          );
      },
      buildWhen: (a, b) => a.isSending != b.isSending,
      builder: (context, state) {
        return Container(
          decoration: BoxDecoration(
            color: AppColors.pinkTint,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppDimensions.radiusXl),
            ),
            border: Border.all(color: AppColors.border),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: AppDimensions.md),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.lg,
                AppDimensions.md,
                AppDimensions.lg,
                AppDimensions.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('chat-input'),
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: AppTypography.body.copyWith(
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: AppStrings.chatInputHint,
                        hintStyle: AppTypography.body.copyWith(
                          color: AppColors.textSecondary,
                        ),
                        filled: true,
                        fillColor: AppColors.surface,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusPill,
                          ),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusPill,
                          ),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusPill,
                          ),
                          borderSide: const BorderSide(
                            color: AppColors.purpleBright,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimensions.sm),
                  PressableScale(
                    key: const ValueKey('chat-send'),
                    onTap: state.isSending ? null : _send,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        gradient: AppColors.headerGradient,
                        shape: BoxShape.circle,
                      ),
                      child: state.isSending
                          ? const Padding(
                              padding: EdgeInsets.all(13),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      key: ValueKey('chat-messages-empty'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.chat_bubble_outline_rounded,
            size: 52,
            color: AppColors.pinkSoft,
          ),
          SizedBox(height: AppDimensions.md),
          Text(AppStrings.noMessages, style: AppTypography.sectionTitle),
          SizedBox(height: 4),
          Text(AppStrings.noMessagesHint, style: AppTypography.screenSubtitle),
        ],
      ),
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
      key: const ValueKey('chat-messages-error'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 52,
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

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tip_card.dart';
import '../../../data/models/call_record.dart';
import '../../../data/models/chat_models.dart';
import '../bloc/chats_bloc.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  static const Map<ChatFilter, String> _labels = {
    ChatFilter.all: AppStrings.filterAll,
    ChatFilter.unread: AppStrings.filterUnread,
    ChatFilter.calls: AppStrings.filterCalls,
  };

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<ChatsBloc>();
    return LightBackground(
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: BlocBuilder<ChatsBloc, ChatsState>(
            builder: (context, state) {
              final chats = state.visibleChats;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PartnerAppBar(
                    title: AppStrings.chats,
                    showBack: false,
                    trailing: PressableScale(
                      onTap: () => bloc.add(const ChatsSearchToggled()),
                      child: Icon(
                        state.isSearching
                            ? Icons.close_rounded
                            : Icons.search_rounded,
                        size: 22,
                        color: AppColors.purpleBright,
                      ),
                    ),
                  ),
                  if (state.isSearching)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.pagePadding,
                        0,
                        AppDimensions.pagePadding,
                        AppDimensions.sm,
                      ),
                      child: _SearchField(
                        onChanged: (q) => bloc.add(ChatsQueryChanged(q)),
                      ),
                    ),
                  Expanded(
                    child: state.isLoading
                        ? const ShimmerList()
                        : state.error != null && state.chats.page == 0
                        ? ErrorRetryView(
                            message: state.error!,
                            onRetry: () => bloc.add(const ChatsStarted()),
                          )
                        : RefreshIndicator(
                            onRefresh: () async {
                              bloc.add(const ChatsStarted());
                              await bloc.stream.firstWhere(
                                (s) => !s.isRefreshing,
                              );
                            },
                            child: LoadMoreListener(
                              onLoadMore: () =>
                                  bloc.add(const ChatsMoreRequested()),
                              child: ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  AppDimensions.pagePadding,
                                  14,
                                  AppDimensions.pagePadding,
                                  AppDimensions.xxl,
                                ),
                                children: [
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        for (final f in ChatFilter.values) ...[
                                          _FilterChip(
                                            label:
                                                '${_labels[f]} ${state.counts[f] ?? 0}',
                                            selected: state.filter == f,
                                            onTap: () => bloc.add(
                                              ChatsFilterSelected(f),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  if (state.filter == ChatFilter.calls)
                                    ..._callRows(context, state)
                                  else ...[
                                    if (chats.isEmpty)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 40,
                                        ),
                                        child: Text(
                                          AppStrings.noChats,
                                          textAlign: TextAlign.center,
                                          style: AppTypography.caption,
                                        ),
                                      ),
                                    for (var i = 0; i < chats.length; i++) ...[
                                      if (i > 0)
                                        const Divider(
                                          height: 1,
                                          color: AppColors.divider,
                                        ),
                                      _ChatRow(
                                        chat: chats[i],
                                        onTap: () async {
                                          await Navigator.of(context).pushNamed(
                                            AppRoutes.chatDetails,
                                            arguments: chats[i],
                                          );
                                          // Opening a chat marks it read.
                                          bloc.add(const ChatsStarted());
                                        },
                                      ),
                                    ],
                                    if (state.chats.isLoadingMore)
                                      const LoadMoreIndicator(),
                                  ],
                                  const SizedBox(height: 20),
                                  const TipCard(
                                    prefix: AppStrings.tipPrefix,
                                    text: AppStrings.chatsTip,
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _callRows(BuildContext context, ChatsState state) {
    final calls = state.visibleCalls;
    if (state.callsError != null && state.calls.page == 0) {
      return [
        ErrorRetryView(
          message: state.callsError!,
          compact: true,
          onRetry: () => context.read<ChatsBloc>().add(const ChatsStarted()),
        ),
      ];
    }
    return [
      if (calls.isEmpty)
        const EmptyStateView(message: AppStrings.noCalls, emoji: '📞'),
      for (var i = 0; i < calls.length; i++) ...[
        if (i > 0) const Divider(height: 1, color: AppColors.divider),
        _CallRow(call: calls[i]),
      ],
      if (state.calls.isLoadingMore) const LoadMoreIndicator(),
    ];
  }
}

class _CallRow extends StatelessWidget {
  const _CallRow({required this.call});

  final CallRecord call;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (call.status) {
      CallStatus.completed => (AppStrings.callCompleted, AppColors.success),
      CallStatus.missed => (AppStrings.callMissed, AppColors.decline),
      CallStatus.declined => (AppStrings.callDeclined, AppColors.decline),
      CallStatus.ongoing => (AppStrings.callOngoing, AppColors.purpleBright),
      CallStatus.pending ||
      CallStatus.unknown => (AppStrings.callPending, AppColors.textSecondary),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        children: [
          LetterAvatar(
            name: call.callerName,
            imageUrl: call.callerAvatarUrl,
            size: 42,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  call.callerName,
                  style: AppTypography.rowTitle.copyWith(fontSize: 15.5),
                ),
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: '🎥 ${AppStrings.videoCall} • '),
                      TextSpan(
                        text: label,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (call.durationSeconds > 0)
                        TextSpan(
                          text:
                              ' • ${Formatters.talkTime(call.durationSeconds)}',
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (call.requestedAt != null)
            Text(
              Formatters.relative(call.requestedAt!),
              style: AppTypography.caption,
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      borderSide: const BorderSide(color: AppColors.fieldBorder),
    );
    return TextField(
      autofocus: true,
      onChanged: onChanged,
      style: AppTypography.body,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: AppColors.surface,
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: AppColors.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: border,
        enabledBorder: border,
        focusedBorder: border,
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.buttonGradient : null,
          color: selected ? null : AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.chat, required this.onTap});

  final ChatPreview chat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(
          children: [
            LetterAvatar(
              name: chat.name,
              imageUrl: chat.avatarUrl,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chat.name,
                    style: AppTypography.rowTitle.copyWith(fontSize: 15.5),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    chat.lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(chat.time, style: AppTypography.caption),
                const SizedBox(height: 6),
                if (chat.unreadCount > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.pinkDeep,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${chat.unreadCount}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.white,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 20),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

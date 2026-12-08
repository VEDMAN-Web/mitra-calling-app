import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../bloc/users_bloc.dart';
import 'user_call_tile.dart';

/// Users the partner can call, in a grid with a video-call button per tile.
class UsersScreen extends StatelessWidget {
  const UsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<UsersBloc>();
    return LightBackground(
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: BlocBuilder<UsersBloc, UsersState>(
            builder: (context, state) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PartnerAppBar(
                    title: AppStrings.users,
                    showBack: false,
                  ),
                  Expanded(
                    child: state.isLoading
                        ? const _UsersShimmerGrid()
                        : state.error != null && state.users.page == 0
                        ? ErrorRetryView(
                            message: state.error!,
                            onRetry: () => bloc.add(const UsersStarted()),
                          )
                        : RefreshIndicator(
                            onRefresh: () async {
                              bloc.add(const UsersStarted());
                              await bloc.stream.firstWhere(
                                (s) => !s.isRefreshing,
                              );
                            },
                            child: LoadMoreListener(
                              onLoadMore: () =>
                                  bloc.add(const UsersMoreRequested()),
                              child: state.users.items.isEmpty
                                  ? ListView(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      children: const [
                                        EmptyStateView(
                                          message: AppStrings.noUsers,
                                          emoji: '👥',
                                        ),
                                      ],
                                    )
                                  : GridView.builder(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                        AppDimensions.pagePadding,
                                        14,
                                        AppDimensions.pagePadding,
                                        AppDimensions.xxl,
                                      ),
                                      gridDelegate:
                                          const SliverGridDelegateWithMaxCrossAxisExtent(
                                            maxCrossAxisExtent: 170,
                                            mainAxisSpacing: 14,
                                            crossAxisSpacing: 14,
                                            childAspectRatio: 0.92,
                                          ),
                                      itemCount:
                                          state.users.items.length +
                                          (state.users.isLoadingMore ? 1 : 0),
                                      itemBuilder: (context, index) {
                                        if (index >= state.users.items.length) {
                                          return const LoadMoreIndicator();
                                        }
                                        return UserCallTile(
                                          user: state.users.items[index],
                                        );
                                      },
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
}

class _UsersShimmerGrid extends StatelessWidget {
  const _UsersShimmerGrid();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.pagePadding,
          14,
          AppDimensions.pagePadding,
          AppDimensions.xxl,
        ),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 170,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.92,
        ),
        itemCount: 8,
        itemBuilder: (context, index) => const ShimmerBox(
          height: double.infinity,
          radius: AppDimensions.radiusMd,
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/back_header.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../data/models/blocked_partner.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../partner_safety/view/unblock_partner_dialog.dart';

/// Paginated list of partners blocked by this user (`GET /api/users/blocks`).
class BlockedPartnersScreen extends StatefulWidget {
  const BlockedPartnersScreen({super.key});

  @override
  State<BlockedPartnersScreen> createState() => _BlockedPartnersScreenState();
}

class _BlockedPartnersScreenState extends State<BlockedPartnersScreen> {
  static const int _pageSize = 20;

  final ScrollController _scroll = ScrollController();
  StreamSubscription<BlockStatusChange>? _blockSub;

  List<BlockedPartner> _items = const [];
  int _page = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _blockSub = context.read<SafetyRepository>().blockChanges.listen((change) {
      if (!mounted) return;
      if (!change.isBlocked) {
        setState(() {
          _items = _items
              .where((b) => b.partnerId != change.partnerId)
              .toList();
        });
      } else {
        unawaited(_load(page: 1, refresh: true));
      }
    });
    unawaited(_load(page: 1));
  }

  @override
  void dispose() {
    _blockSub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 240 &&
        _hasMore &&
        !_loading &&
        !_loadingMore) {
      unawaited(_load(page: _page + 1));
    }
  }

  Future<void> _load({required int page, bool refresh = false}) async {
    final isFirst = page == 1;
    if (isFirst && !refresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (!isFirst) {
      setState(() => _loadingMore = true);
    }

    try {
      final res = await context.read<SafetyRepository>().getBlockedPartners(
        page: page,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        if (isFirst) {
          _items = res.blocks;
        } else {
          final known = {for (final b in _items) b.partnerId};
          _items = [
            ..._items,
            for (final b in res.blocks)
              if (known.add(b.partnerId)) b,
          ];
        }
        _page = res.page;
        _hasMore = res.hasMore;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : AppStrings.somethingWentWrong;
      if (isFirst && _items.isEmpty) {
        setState(() {
          _loading = false;
          _loadingMore = false;
          _error = msg;
        });
      } else {
        setState(() => _loadingMore = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SoftBackdrop(
        child: Column(
          children: [
            BackHeader(
              title: AppStrings.blockedPartnersTitle,
              backKey: const ValueKey('blocked-partners-back'),
            ),
            Expanded(
              child: _loading
                  ? const _BlockedShimmer()
                  : _error != null
                  ? _ErrorView(
                      message: _error!,
                      onRetry: () => _load(page: 1),
                    )
                  : RefreshIndicator(
                      color: AppColors.pinkDeep,
                      onRefresh: () => _load(page: 1, refresh: true),
                      child: _items.isEmpty
                          ? const _EmptyView()
                          : ListView.builder(
                              controller: _scroll,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                AppDimensions.lg,
                                AppDimensions.sm,
                                AppDimensions.lg,
                                MediaQuery.paddingOf(context).bottom +
                                    AppDimensions.xl,
                              ),
                              itemCount:
                                  _items.length + (_loadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= _items.length) {
                                  return const Padding(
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
                                  );
                                }
                                return _BlockedPartnerRow(
                                  partner: _items[index],
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlockedPartnerRow extends StatelessWidget {
  const _BlockedPartnerRow({required this.partner});

  final BlockedPartner partner;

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

  String? get _dateLabel {
    final d = partner.blockedAt;
    if (d == null) return null;
    return AppStrings.blockedOnDate(
      '${d.day} ${_months[d.month - 1]} ${d.year}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final avatar = partner.avatarFullUrl;
    final date = _dateLabel;
    return Container(
      key: ValueKey('blocked-row-${partner.partnerId}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: Glass.card(radius: 20),
      child: Row(
        children: [
          if (avatar != null)
            AvatarImage(asset: avatar, size: 48, radius: 24)
          else
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: AppColors.sayHelloBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_rounded,
                size: 26,
                color: AppColors.purpleBright,
              ),
            ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  partner.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 15,
                    color: AppColors.heading,
                  ),
                ),
                if (date != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    date,
                    style: AppTypography.captionSmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.sm),
          SizedBox(
            width: 96,
            height: 38,
            child: SoftButton(
              key: ValueKey('unblock-btn-${partner.partnerId}'),
              label: AppStrings.unblockAction,
              onPressed: () => showUnblockPartnerDialog(
                context,
                partnerId: partner.partnerId,
                partnerName: partner.displayName,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockedShimmer extends StatelessWidget {
  const _BlockedShimmer();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        itemCount: 6,
        itemBuilder: (_, _) => Container(
          height: 74,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(AppDimensions.md),
          decoration: Glass.card(radius: 20),
          child: const Row(
            children: [
              ShimmerBox(width: 48, height: 48, radius: 24),
              SizedBox(width: AppDimensions.md),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 120, height: 14, radius: 7),
                    SizedBox(height: 8),
                    ShimmerBox(width: 90, height: 10, radius: 5),
                  ],
                ),
              ),
              SizedBox(width: AppDimensions.sm),
              ShimmerBox(width: 84, height: 34, radius: 17),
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
    return ListView(
      key: const ValueKey('blocked-partners-empty'),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.55,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.xxxl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.block_rounded,
                    size: 52,
                    color: AppColors.pinkSoft,
                  ),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    AppStrings.noBlockedPartners,
                    style: AppTypography.sectionTitle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.noBlockedPartnersHint,
                    textAlign: TextAlign.center,
                    style: AppTypography.screenSubtitle,
                  ),
                ],
              ),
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
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.caption,
            ),
            const SizedBox(height: AppDimensions.lg),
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

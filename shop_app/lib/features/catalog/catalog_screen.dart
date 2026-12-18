import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/models.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';
import 'catalog_controller.dart';
import 'product_card.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  /// Products that already made their entrance, so scrolling back up
  /// doesn't replay it.
  final _seen = <String>{};

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) {
        ref.read(catalogProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => ref.read(catalogProvider.notifier).setSearch(q),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Clear the search box when the buyer switches shop.
    ref.listen(activeSlugProvider, (_, _) => _search.clear());
    final shopAsync = ref.watch(activeShopProvider);
    final shops = ref.watch(shopsProvider);
    final saved = shops.active;
    final shop = shopAsync.value;

    if (shop == null && shopAsync.hasError) {
      return Scaffold(
        appBar: AppBar(
          titleSpacing: Spacing.lg,
          title: _ShopTitle(
            onBrand: false,
            name: saved?.name ?? 'Shop',
            logo: saved?.logoUrl ?? '',
          ),
        ),
        body: ErrorView(
          message: shopAsync.error.toString(),
          onRetry: () => ref.invalidate(activeShopProvider),
        ),
      );
    }
    if (shop == null) {
      return const Scaffold(body: _CatalogSkeleton());
    }

    final cat = ref.watch(catalogProvider);
    final ctrl = ref.read(catalogProvider.notifier);
    final cols = Breakpoints.columns(
      context,
      compactCols: 2,
      mediumCols: 3,
      expandedCols: 5,
    );

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.read(shopsProvider.notifier).refresh();
          ref.invalidate(activeShopProvider);
          await ctrl.refresh();
        },
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar(
              pinned: true,
              toolbarHeight:
                  72 *
                  (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
                    1.0,
                    1.4,
                  ),
              titleSpacing: Spacing.lg,
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              systemOverlayStyle: SystemUiOverlayStyle.light,
              flexibleSpace: const BrandBackdrop(
                radius: _headerRadius,
                child: SizedBox.expand(),
              ),
              title: _ShopTitle(
                name: shop.name,
                logo: shop.logoUrl,
                subtitle: shop.tagline.isNotEmpty
                    ? shop.tagline
                    : shop.location,
              ),
              actions: [
                if (shops.canSwitch)
                  IconButton(
                    tooltip: 'Switch store',
                    icon: const Icon(Icons.swap_horiz_rounded),
                    onPressed: () => showShopSwitcher(context),
                  ),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(76),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.lg,
                    0,
                    Spacing.lg,
                    20,
                  ),
                  child: TextField(
                    controller: _search,
                    onChanged: _onSearch,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      enabledBorder: _searchBorder,
                      focusedBorder: _searchBorder,
                      border: _searchBorder,
                      hintText: 'Search products, codes, categories',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _search.clear();
                                _onSearch('');
                              },
                            ),
                    ),
                  ),
                ),
              ),
            ),
            if (shop.announcement.isNotEmpty)
              SliverToBoxAdapter(child: _Announcement(shop.announcement)),
            if (shop.categories.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 60,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: 10,
                    ),
                    children: [
                      for (final c in [null, ...shop.categories])
                        Padding(
                          padding: const EdgeInsets.only(right: Spacing.sm),
                          child: PillChip(
                            label: c ?? 'All products',
                            selected: cat.category == c,
                            onTap: () => ctrl.setCategory(c),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.xs,
                  Spacing.sm,
                  Spacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        cat.isFirstLoad
                            ? 'Loading…'
                            : '${cat.total} product${cat.total == 1 ? '' : 's'}'
                                  '${shop.minOrderValue > 0 ? ' · Min order ${money(shop.minOrderValue)}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    PopupMenuButton<CatalogSort>(
                      tooltip: 'Sort',
                      initialValue: cat.sort,
                      onSelected: ctrl.setSort,
                      itemBuilder: (_) => [
                        for (final s in CatalogSort.values)
                          PopupMenuItem(value: s, child: Text(s.label)),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.sm,
                          vertical: Spacing.sm,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.sort_rounded, size: 18),
                            const SizedBox(width: 4),
                            Text(
                              cat.sort.label,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (cat.isFirstLoad)
              SliverToBoxAdapter(
                child: _SkeletonGrid(
                  cols: cols,
                  height: _cardHeight(context, cols),
                ),
              )
            else if (cat.products.isEmpty && cat.error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorView(message: cat.error!, onRetry: ctrl.refresh),
              )
            else if (cat.products.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No products found',
                  message: cat.search.isNotEmpty || cat.category != null
                      ? 'Try a different search or category.'
                      : 'This shop hasn\'t listed any products yet.',
                ),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.xs,
                  Spacing.lg,
                  Spacing.lg,
                ),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: Spacing.md,
                    crossAxisSpacing: Spacing.md,
                    mainAxisExtent: _cardHeight(context, cols),
                  ),
                  itemCount: cat.products.length,
                  itemBuilder: (_, i) => Entrance(
                    key: ValueKey(cat.products[i].id),
                    index: i,
                    enabled: _seen.add(cat.products[i].id),
                    child: ProductCard(
                      product: cat.products[i],
                      showStock: shop.showStock,
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: Spacing.lg + bottomInset(context),
                  ),
                  child: Center(
                    child: cat.loading
                        ? const Padding(
                            padding: EdgeInsets.all(Spacing.lg),
                            child: CircularProgressIndicator(),
                          )
                        : cat.error != null
                        ? TextButton.icon(
                            onPressed: ctrl.loadMore,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Couldn\'t load more. Retry'),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Image is square, so card height follows the column width.
  double _cardHeight(BuildContext context, int cols) {
    final w =
        (MediaQuery.sizeOf(context).width -
            Spacing.lg * 2 -
            Spacing.md * (cols - 1)) /
        cols;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    // 16 is the inset around the image.
    return w - 16 + 12 + 156 * textScale.clamp(1.0, 1.5);
  }
}

const _headerRadius = BorderRadius.vertical(bottom: Radius.circular(28));

final _searchBorder = OutlineInputBorder(
  borderRadius: BorderRadius.circular(18),
  borderSide: BorderSide.none,
);

/// Placeholder for the whole storefront while the store loads.
class _CatalogSkeleton extends StatelessWidget {
  const _CatalogSkeleton();

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          BrandBackdrop(
            radius: _headerRadius,
            child: SizedBox(
              height: 148 + MediaQuery.paddingOf(context).top,
              width: double.infinity,
            ),
          ),
          const SizedBox(height: Spacing.xl),
          const _SkeletonGrid(cols: 2, height: 320),
        ],
      ),
    ),
  );
}

class _SkeletonGrid extends StatelessWidget {
  const _SkeletonGrid({required this.cols, required this.height});
  final int cols;
  final double height;

  @override
  Widget build(BuildContext context) => Shimmer(
    child: GridView.count(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: cols,
      mainAxisSpacing: Spacing.md,
      crossAxisSpacing: Spacing.md,
      childAspectRatio:
          ((MediaQuery.sizeOf(context).width -
                  Spacing.lg * 2 -
                  Spacing.md * (cols - 1)) /
              cols) /
          height,
      children: [
        for (var i = 0; i < cols * 2; i++)
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Bone(
                  width: double.infinity,
                  height: null,
                  radius: Radii.card,
                ),
              ),
              SizedBox(height: Spacing.md),
              Bone(width: 120),
              SizedBox(height: Spacing.sm),
              Bone(width: 70),
              SizedBox(height: Spacing.md),
              Bone(width: double.infinity, height: 40, radius: 14),
            ],
          ),
      ],
    ),
  );
}

class _ShopTitle extends ConsumerWidget {
  const _ShopTitle({
    required this.name,
    required this.logo,
    this.subtitle = '',
    this.onBrand = true,
  });
  final String name;
  final String logo;
  final String subtitle;

  /// Sits on the brand gradient, so text is white.
  final bool onBrand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final canSwitch = ref.watch(shopsProvider.select((s) => s.canSwitch));
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.control),
      onTap: canSwitch ? () => showShopSwitcher(context) : null,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: onBrand ? 0.9 : 0),
              borderRadius: BorderRadius.circular(15),
            ),
            child: ShopLogo(logo, size: 42),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.titleMedium?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: onBrand ? Colors.white : null,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: onBrand
                          ? Colors.white.withValues(alpha: 0.9)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Announcement extends StatelessWidget {
  const _Announcement(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(Spacing.lg, Spacing.lg, Spacing.lg, 0),
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: Brand.buttonGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet listing the stores the app offers (only reachable when the
/// super admin allows switching).
Future<void> showShopSwitcher(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (ctx) => Consumer(
    builder: (ctx, ref, _) {
      final s = ref.watch(shopsProvider);
      final t = Theme.of(ctx);
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              Spacing.sm,
              0,
              Spacing.sm,
              Spacing.lg,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.sm,
                  0,
                  Spacing.sm,
                  Spacing.sm,
                ),
                child: Text('Switch store', style: t.textTheme.titleMedium),
              ),
              for (final shop in s.shops)
                ListTile(
                  leading: ShopLogo(shop.logoUrl, size: 40),
                  title: Text(
                    shop.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: shop.location.isEmpty ? null : Text(shop.location),
                  selected: shop.slug == s.active?.slug,
                  trailing: shop.slug == s.active?.slug
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: t.colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    ref.read(shopsProvider.notifier).setActive(shop.slug);
                    Navigator.pop(ctx);
                    GoRouter.of(context).go('/shop');
                  },
                ),
            ],
          ),
        ),
      );
    },
  ),
);

/// Shop-level settings the product screens depend on, when loaded.
PublicShop? shopOf(WidgetRef ref) => ref.watch(activeShopProvider).value;

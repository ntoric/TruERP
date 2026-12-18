import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/router/modules.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/motion.dart';
import '../../hr/data/my_work_repository.dart';
import '../../hr/ui/my_attendance_card.dart';
import '../../invoices/ui/invoices_screen.dart';
import '../../payments/ui/payments_in_screen.dart';
import '../../shell/account_sheet.dart';
import '../data/dashboard_repository.dart';

/// Home tab: KPIs for the chosen period, 30-day sales trend, quick actions,
/// recent activity and top customers.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(dashboardStatsProvider);
    ref.invalidate(dailySalesProvider);
    ref.invalidate(recentInvoicesProvider);
    ref.invalidate(recentPaymentsProvider);
    ref.invalidate(topPartiesProvider);
    ref.invalidate(myWorkProvider);
    await ref
        .read(dashboardStatsProvider.future)
        .catchError((_) => const DashboardStats());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).asData?.value;
    final user = session?.user;
    final store = session?.activeStore;
    final canSwitch = session?.canSwitchStores ?? false;
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.expanded;
    final dash = ref.can('dashboard.read');
    // Without this the API zeroes every money figure on the dashboard.
    final financials = ref.can('dashboard.financials');
    final chart = ref.can('reports.read');
    final topCustomers = financials || chart;
    final quick = _QuickActions.visible(ref).isNotEmpty;
    final canInvoice = ref.canOpen('/invoices/new');
    // Staff mark their own attendance first thing, so it leads the screen.
    final attendance = MyAttendanceCard.shows(
      user,
      ref.watch(myWorkProvider).asData?.value,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: Spacing.lg,
        title: InkWell(
          borderRadius: BorderRadius.circular(Radii.control),
          onTap: canSwitch ? () => showAccountSheet(context) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_greeting()}, ${user?.name.split(' ').first ?? ''}',
                style: context.text.titleLarge?.copyWith(fontSize: 19),
              ),
              if (store != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      size: 14,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        store.name,
                        style: context.text.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (canSwitch)
                      Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: context.colors.onSurfaceVariant,
                      ),
                  ],
                ),
            ],
          ),
        ),
        actions: const [AccountButton()],
      ),
      floatingActionButton: canInvoice
          ? FloatingActionButton.extended(
              heroTag: 'home-new-invoice',
              onPressed: () => context.push('/invoices/new'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New invoice'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            96,
          ),
          children: [
            ContentWidth(
              maxWidth: 1200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const MyAttendanceCard(),
                  if (attendance) const SizedBox(height: Spacing.lg),
                  if (dash && financials) ...[
                    const FadeSlideIn(child: _Hero()),
                    const SizedBox(height: Spacing.lg),
                  ],
                  if (dash) ...[
                    const FadeSlideIn(index: 2, child: _Kpis()),
                    const SizedBox(height: Spacing.lg),
                  ],
                  if (wide && quick && chart)
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: _SalesChart()),
                        SizedBox(width: Spacing.lg),
                        Expanded(flex: 2, child: _QuickActions()),
                      ],
                    )
                  else if (quick || chart) ...[
                    if (quick)
                      const FadeSlideIn(index: 4, child: _QuickActions()),
                    if (quick && chart) const SizedBox(height: Spacing.lg),
                    if (chart)
                      const FadeSlideIn(index: 6, child: _SalesChart()),
                  ],
                  if (quick || chart) const SizedBox(height: Spacing.lg),
                  if (dash) ...[
                    if (MediaQuery.sizeOf(context).width >= Breakpoints.compact)
                      const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _RecentInvoices()),
                          SizedBox(width: Spacing.lg),
                          Expanded(child: _RecentPayments()),
                        ],
                      )
                    else ...[
                      const FadeSlideIn(index: 7, child: _RecentInvoices()),
                      const SizedBox(height: Spacing.lg),
                      const FadeSlideIn(index: 8, child: _RecentPayments()),
                    ],
                    const SizedBox(height: Spacing.lg),
                  ],
                  if (topCustomers) const _TopCustomers(),
                  if (!dash && !quick && !chart && !attendance)
                    const EmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: 'Nothing to show here yet',
                      message:
                          'Your role has no dashboard access. Open your '
                          'modules from More, or ask an admin for access.',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Brand-gradient hero: period switcher, headline sales figure that counts
/// up, and received / to-collect split with a collection progress bar.
class _Hero extends ConsumerWidget {
  const _Hero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(dashPeriodProvider);
    final s = ref.watch(dashboardStatsProvider).asData?.value;
    final sales = s?.totalSales ?? 0;
    final paid = s?.totalSalesPaid ?? 0;
    final ratio = sales <= 0 ? 0.0 : (paid / sales).clamp(0.0, 1.0);
    const onBrand = Colors.white;
    final soft = Colors.white.withValues(alpha: 0.78);

    return Container(
      decoration: BoxDecoration(
        gradient: Brand.heroGradient,
        borderRadius: BorderRadius.circular(Radii.sheet),
        boxShadow: Shadows.accent(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: GlowOrbs()),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg + 2,
              Spacing.lg,
              Spacing.lg + 2,
              Spacing.lg + 2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _GlassPeriodBar(selected: period),
                const SizedBox(height: Spacing.lg + 4),
                Text(
                  'Total sales · ${period.label.toLowerCase()}',
                  style: context.text.labelLarge?.copyWith(color: soft),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedNumber(
                    value: sales,
                    format: moneyShort,
                    style: context.text.displaySmall?.copyWith(
                      color: onBrand,
                      fontSize: 36,
                    ),
                  ),
                ),
                if (s != null)
                  Text(
                    '${number(s.totalInvoices)} invoices',
                    style: context.text.bodySmall?.copyWith(color: soft),
                  ),
                const SizedBox(height: Spacing.lg),
                // Collection progress.
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  child: Stack(
                    children: [
                      Container(
                        height: 6,
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: ratio),
                        duration: Motion.countUp,
                        curve: Curves.easeOutExpo,
                        builder: (_, v, __) => FractionallySizedBox(
                          widthFactor: v,
                          child: Container(height: 6, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Row(
                  children: [
                    Expanded(
                      child: _HeroStat(
                        label: 'Received',
                        value: paid,
                        dot: Colors.white,
                        onTap: _pushIf(context, ref, '/payments-in'),
                      ),
                    ),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: _HeroStat(
                        label: 'To collect',
                        value: s?.pendingAmount ?? 0,
                        dot: Colors.white.withValues(alpha: 0.35),
                        caption: (s?.overdueInvoices ?? 0) > 0
                            ? '${s!.overdueInvoices} overdue'
                            : null,
                        onTap: _pushIf(
                          context,
                          ref,
                          '/parties?balance=to_collect',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassPeriodBar extends ConsumerWidget {
  const _GlassPeriodBar({required this.selected});
  final DashPeriod selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final p in DashPeriod.values) ...[
            Pressable(
              onTap: () => ref.read(dashPeriodProvider.notifier).set(p),
              scale: 0.94,
              child: AnimatedContainer(
                duration: Motion.medium,
                curve: Motion.ease,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p == selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(
                    color: Colors.white.withValues(
                      alpha: p == selected ? 1 : 0.22,
                    ),
                  ),
                ),
                child: AnimatedDefaultTextStyle(
                  duration: Motion.medium,
                  style: context.text.labelMedium!.copyWith(
                    color: p == selected ? Brand.crimson700 : Colors.white,
                    fontWeight: p == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                  child: Text(p.label),
                ),
              ),
            ),
            const SizedBox(width: Spacing.sm),
          ],
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.dot,
    required this.onTap,
    this.caption,
  });
  final String label;
  final double value;
  final Color dot;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.78);
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(Spacing.md),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(Radii.control + 2),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dot,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: context.text.labelMedium?.copyWith(color: soft),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Icons.arrow_outward_rounded,
                  size: 14,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedNumber(
                value: value,
                format: moneyShort,
                style: context.text.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
            ),
            if (caption != null)
              Text(
                caption!,
                style: context.text.labelSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Kpis extends ConsumerWidget {
  const _Kpis();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dashboardStatsProvider);
    final cols = Breakpoints.columns(
      context,
      compactCols: 2,
      mediumCols: 4,
      expandedCols: 4,
    );
    return async.when(
      loading: () => _grid(
        context,
        cols,
        List.generate(4, (_) => const _TilePlaceholder()),
      ),
      error: (e, _) => Card(
        child: ErrorView(
          error: e,
          onRetry: () => ref.invalidate(dashboardStatsProvider),
        ),
      ),
      data: (s) {
        final fin = ref.can('dashboard.financials');
        final pendingCaption = s.overdueInvoices > 0
            ? '${s.overdueInvoices} overdue'
            : null;
        return _grid(context, cols, [
          StatTile(
            label: 'Today',
            value: fin ? moneyShort(s.todaySales) : number(s.todayInvoices),
            icon: Icons.today_rounded,
            accent: paymentsAccent,
            caption: fin ? '${number(s.todayInvoices)} invoices' : 'invoices',
            onTap: _pushIf(context, ref, '/invoices'),
          ),
          StatTile(
            label: 'Overdue invoices',
            value: number(s.overdueInvoices),
            icon: Icons.schedule_rounded,
            accent: s.overdueInvoices > 0
                ? StatusColors.danger
                : StatusColors.neutral,
            caption: pendingCaption == null ? 'All on time' : 'Follow up',
            onTap: _pushIf(context, ref, '/parties?balance=to_collect'),
          ),
          StatTile(
            label: 'Customers',
            value: number(s.totalCustomers),
            icon: Icons.groups_rounded,
            accent: const Color(0xFF7C3AED),
            onTap: _pushIf(context, ref, '/parties?type=customer'),
          ),
          StatTile(
            label: 'Low stock items',
            value: number(s.lowStockProducts),
            icon: Icons.inventory_2_rounded,
            accent: s.lowStockProducts > 0
                ? StatusColors.warning
                : StatusColors.neutral,
            caption: '${number(s.totalProducts)} products',
            onTap: _pushIf(context, ref, '/products'),
          ),
        ]);
      },
    );
  }

  Widget _grid(BuildContext context, int cols, List<Widget> children) =>
      ResponsiveGrid(columns: cols, children: children);
}

class _TilePlaceholder extends StatelessWidget {
  const _TilePlaceholder();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: Container(
      height: 128,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
    ),
  );
}

class _SalesChart extends ConsumerWidget {
  const _SalesChart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dailySalesProvider);
    return SectionCard(
      title: 'Paid sales · last 30 days',
      child: SizedBox(
        height: 200,
        child: async.when(
          loading: () =>
              const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          error: (e, _) => Center(
            child: Text(errorMessage(e), style: context.text.bodySmall),
          ),
          data: (points) {
            final total = points.fold<double>(0, (s, p) => s + p.sales);
            if (total == 0) {
              return Center(
                child: Text(
                  'No paid sales in the last 30 days.',
                  style: context.text.bodySmall,
                ),
              );
            }
            final maxY =
                points.map((p) => p.sales).reduce((a, b) => a > b ? a : b) *
                1.15;
            final color = context.colors.primary;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedNumber(
                  value: total,
                  format: money,
                  style: context.text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Expanded(
                  child: BarChart(
                    BarChartData(
                      maxY: maxY,
                      alignment: BarChartAlignment.spaceBetween,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: maxY / 3,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: context.colors.outlineVariant,
                          strokeWidth: 1,
                          dashArray: [4, 4],
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 44,
                            interval: maxY / 3,
                            getTitlesWidget: (v, _) => Text(
                              moneyCompact(v),
                              style: context.text.labelSmall,
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 22,
                            getTitlesWidget: (v, _) {
                              final i = v.toInt();
                              if (i % 7 != 0 && i != points.length - 1) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  dateShort(points[i].date),
                                  style: context.text.labelSmall,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barTouchData: BarTouchData(
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => const Color(0xFF241A1C),
                          tooltipBorderRadius: BorderRadius.circular(10),
                          getTooltipItem: (group, _, rod, __) => BarTooltipItem(
                            '${dateShort(points[group.x].date)}\n${money(rod.toY)}',
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      barGroups: [
                        for (final (i, p) in points.indexed)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: p.sales,
                                width: 7,
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: i == points.length - 1
                                      ? [Brand.crimson700, Brand.crimson500]
                                      : [
                                          color.withValues(alpha: 0.35),
                                          color.withValues(alpha: 0.7),
                                        ],
                                ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  /// The actions and modules this role can open.
  static List<(String, IconData, Color, String)> visible(WidgetRef ref) {
    final actions = <(String, IconData, Color, String)>[
      ('New invoice', Icons.receipt_long_rounded, salesAccent, '/invoices/new'),
      (
        'Receive',
        Icons.call_received_rounded,
        paymentsAccent,
        '/payments-in/new',
      ),
      (
        'Add party',
        Icons.person_add_alt_rounded,
        const Color(0xFF7C3AED),
        '/parties/new',
      ),
      (
        'Add product',
        Icons.add_box_rounded,
        const Color(0xFF0891B2),
        '/products/new',
      ),
    ];
    // Only built modules; later phases can swap their own in.
    final modules = [
      'pos',
      'purchase-bills',
      'cash-bank',
      'reports',
    ].map(moduleById).whereType<AppModule>();
    final user = ref.watch(currentUserProvider);
    return [
      for (final a in actions)
        if (user?.canOpen(a.$4) ?? false) a,
      for (final m in modules)
        if (m.visibleTo(user))
          (m.name, m.icon, groupOf(m.id)!.accent, m.target),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = visible(ref);
    Widget tile(String label, IconData icon, Color color, VoidCallback onTap) =>
        Pressable(
          onTap: onTap,
          scale: 0.92,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconBadge(icon, color: color, size: 50),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    color: context.colors.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        );

    return SectionCard(
      title: 'Quick actions',
      child: ResponsiveGrid(
        columns: 4,
        spacing: Spacing.xs,
        children: [
          for (final (label, icon, color, route) in items)
            tile(label, icon, color, () => context.push(route)),
        ],
      ),
    );
  }
}

class _RecentInvoices extends ConsumerWidget {
  const _RecentInvoices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recentInvoicesProvider);
    final open = ref.canOpen('/invoices');
    return SectionCard(
      title: 'Recent invoices',
      trailing: open
          ? TextButton(
              onPressed: () => context.push('/invoices'),
              child: const Text('See all'),
            )
          : null,
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(Spacing.lg),
          child: LinearProgressIndicator(),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(recentInvoicesProvider),
        ),
        data: (list) => list.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(Spacing.lg),
                child: Text('No invoices yet.'),
              )
            : Column(
                children: [
                  for (final inv in list)
                    InvoiceTile(
                      invoice: inv,
                      onTap: open
                          ? () => context.push('/invoices/${inv.id}')
                          : null,
                    ),
                ],
              ),
      ),
    );
  }
}

class _RecentPayments extends ConsumerWidget {
  const _RecentPayments();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recentPaymentsProvider);
    return SectionCard(
      title: 'Recent payments',
      trailing: ref.canOpen('/payments-in')
          ? TextButton(
              onPressed: () => context.push('/payments-in'),
              child: const Text('See all'),
            )
          : null,
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(Spacing.lg),
          child: LinearProgressIndicator(),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(recentPaymentsProvider),
        ),
        data: (list) => list.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(Spacing.lg),
                child: Text('No payments yet.'),
              )
            : Column(
                children: [
                  for (final p in list)
                    PaymentInTile(
                      payment: p,
                      onTap: () => showPaymentInSheet(context, p),
                    ),
                ],
              ),
      ),
    );
  }
}

class _TopCustomers extends ConsumerWidget {
  const _TopCustomers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(topPartiesProvider);
    final open = ref.canOpen('/parties');
    return async.maybeWhen(
      data: (list) => list.isEmpty
          ? const SizedBox.shrink()
          : SectionCard(
              title: 'Top customers',
              padding: const EdgeInsets.only(bottom: Spacing.sm),
              child: Column(
                children: [
                  for (final (i, t) in list.take(5).indexed)
                    ListTile(
                      onTap: t.id.isEmpty || !open
                          ? null
                          : () => context.push('/parties/${t.id}'),
                      leading: InitialsAvatar(t.name),
                      title: Text(
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('${t.invoiceCount} invoices'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            money(t.totalSales),
                            style: context.text.labelLarge,
                          ),
                          if (i == 0) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.emoji_events_rounded,
                              color: Color(0xFFCA8A04),
                              size: 18,
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// Tap handler that opens [location], or null (not tappable) when the role
/// can't open it.
VoidCallback? _pushIf(BuildContext context, WidgetRef ref, String location) =>
    ref.canOpen(location) ? () => context.push(location) : null;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/core/utils/currency_utils.dart';

import '../../di/provider_income_providers.dart';
import 'sepay_payment_screen.dart';

class WalletRecoveryScreen extends ConsumerWidget {
  const WalletRecoveryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topUps = ref.watch(providerTopUpHistoryProvider);
    final incidents = ref.watch(providerWalletIncidentsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nạp tiền và hỗ trợ'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Yêu cầu nạp'),
              Tab(text: 'Hồ sơ hỗ trợ'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            topUps.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(providerTopUpHistoryProvider),
                  child: const Text('Không thể tải. Thử lại'),
                ),
              ),
              data: (items) => RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(providerTopUpHistoryProvider);
                  await ref.read(providerTopUpHistoryProvider.future);
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (items.isEmpty)
                      const ListTile(title: Text('Chưa có yêu cầu nạp tiền')),
                    for (final item in items)
                      ListTile(
                        title: Text(
                          '${CurrencyUtils.vndDecimal.format(item.amount)} đ',
                        ),
                        subtitle: Text(
                          '${item.orderId}\n${item.isSucceeded
                              ? 'Đã cộng tiền'
                              : item.needsReview
                              ? 'Cần hỗ trợ'
                              : item.isVerifying
                              ? 'Đang đối soát'
                              : item.isPending
                              ? 'Chờ thanh toán'
                              : 'Chưa cộng tiền'}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          try {
                            final detail = await ref
                                .read(providerWalletRepositoryProvider)
                                .getTopUpDetail(item.id);
                            if (!context.mounted) return;
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SepayPaymentScreen(
                                  topUp: detail,
                                  amountFormatted:
                                      '${CurrencyUtils.vndDecimal.format(detail.amount)} đ',
                                ),
                              ),
                            );
                            if (context.mounted) {
                              ref.invalidate(providerTopUpHistoryProvider);
                              ref.invalidate(providerWalletIncidentsProvider);
                            }
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Không thể tải giao dịch. Vui lòng thử lại.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                  ],
                ),
              ),
            ),
            incidents.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () =>
                      ref.invalidate(providerWalletIncidentsProvider),
                  child: const Text('Không thể tải. Thử lại'),
                ),
              ),
              data: (items) => RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(providerWalletIncidentsProvider);
                  await ref.read(providerWalletIncidentsProvider.future);
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (items.isEmpty)
                      const ListTile(title: Text('Chưa có hồ sơ hỗ trợ')),
                    for (final item in items)
                      ListTile(
                        title: Text(item.label),
                        subtitle: SelectableText(
                          '${item.invoiceNumber}\nMã hồ sơ: ${item.id}',
                        ),
                        isThreeLine: true,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

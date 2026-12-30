import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/order_draft.dart';

/// Confirmation-gated AI Order Draft Summary Card with budget meter & alternatives.
class OrderDraftCard extends StatelessWidget {
  const OrderDraftCard({
    super.key,
    required this.draft,
    required this.confirming,
    required this.onConfirm,
    required this.onCancel,
    required this.onSelectAlternative,
    this.onAddToCart,
  });

  final OrderDraft draft;
  final bool confirming;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final VoidCallback? onAddToCart;
  final ValueChanged<DraftAlternative> onSelectAlternative;

  @override
  Widget build(BuildContext context) {
    final hasBudget = draft.budget != null && draft.budget! > 0;
    final overBudget = draft.withinBudget == false;
    final ratio = hasBudget ? (draft.total / draft.budget!).clamp(0.0, 1.0) : 0.0;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: overBudget ? AppTheme.amberWarm : AppTheme.saffron.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text(
                  'ORDER SUMMARY · CONFIRM',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: AppTheme.saffron,
                  ),
                ),
                if (hasBudget)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: overBudget ? AppTheme.amberSoft : AppTheme.herbSoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      overBudget
                          ? 'Over by ${AppFormatters.formatPkr((draft.budgetDifference ?? 0).abs())}'
                          : '${AppFormatters.formatPkr(draft.budgetDifference ?? 0)} left',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: overBudget ? const Color(0xFFB36B08) : const Color(0xFF235D3F),
                      ),
                    ),
                  ),
              ],
            ),
            if (hasBudget) ...<Widget>[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: AppTheme.sandSoft,
                  color: overBudget ? AppTheme.amberWarm : AppTheme.herb,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Budget: ${AppFormatters.formatPkr(draft.budget!)}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                  Text(
                    AppFormatters.formatPkr(draft.total),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
            const Divider(height: 22, color: AppTheme.sandSoft),
            ...draft.items.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${line.quantity} × ${line.name}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          if (line.notes != null && line.notes!.isNotEmpty)
                            Text(
                              'Note: ${line.notes}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.saffronDark,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          Text(
                            line.inStock
                                ? '${AppFormatters.formatPkr(line.unitPrice)} each · ${line.availableStock} in stock'
                                : 'Only ${line.availableStock} left / unavailable',
                            style: TextStyle(
                              fontSize: 11,
                              color: line.inStock ? AppTheme.muted : Colors.red.shade700,
                              fontWeight: line.inStock ? FontWeight.w400 : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      AppFormatters.formatPkr(line.lineTotal),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 18, color: AppTheme.sandSoft),
            if (draft.deliveryFee > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text('Delivery Fee', style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                    Text(AppFormatters.formatPkr(draft.deliveryFee), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            if (draft.discountAmount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text('Voucher (${draft.voucherCode ?? ''})', style: const TextStyle(fontSize: 12, color: AppTheme.herb, fontWeight: FontWeight.w600)),
                    Text('-${AppFormatters.formatPkr(draft.discountAmount)}', style: const TextStyle(fontSize: 12, color: AppTheme.herb, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            if (draft.voucherError != null && draft.voucherError!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(draft.voucherError!, style: TextStyle(fontSize: 11, color: Colors.red.shade700)),
              ),
            if (draft.orderNotes != null && draft.orderNotes!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Order Note: ${draft.orderNotes}', style: const TextStyle(fontSize: 11, color: AppTheme.saffronDark)),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text('Verified Total', style: TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  AppFormatters.formatPkr(draft.total),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.crimsonPrice,
                ),
                ),
              ],
            ),
            if (draft.alternatives.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              const Text(
                'Suggested Alternatives (In Stock):',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.espresso),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: draft.alternatives
                    .map(
                      (alt) => ActionChip(
                        label: Text(
                          '${alt.name} · ${AppFormatters.formatPkr(alt.price)}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.espresso,
                          ),
                        ),
                        backgroundColor: AppTheme.cream,
                        side: const BorderSide(color: AppTheme.sandBorder),
                        onPressed: () => onSelectAlternative(alt),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: (draft.canConfirm && !confirming) ? onConfirm : null,
                      icon: confirming
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline_rounded, size: 18),
                      label: Text('Confirm Order · ${AppFormatters.formatPkr(draft.total)}'),
                    ),
                  ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: confirming ? null : onCancel,
                  child: const Text('Cancel'),
                ),
              ],
            ),
            if (onAddToCart != null && draft.items.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: confirming ? null : onAddToCart,
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                  label: const Text('Add Items to Cart'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

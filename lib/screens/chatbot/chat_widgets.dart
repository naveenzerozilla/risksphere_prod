import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design_system/primitives/app_colors.dart';
import '../../screens/payments/purchase_license.dart';
import 'chat_models.dart';

class AiBalanceChip extends StatelessWidget {
  final AiBalance balance;
  final VoidCallback? onTap;

  const AiBalanceChip({
    super.key,
    required this.balance,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (balance.leftTokens <= 0 && !balance.exhausted) {
      return const SizedBox.shrink();
    }

    Color chipColor = AppColors.primaryMain;
    if (balance.exhausted) {
      chipColor = Colors.redAccent;
    } else if (balance.lowBalance) {
      chipColor = Colors.orangeAccent;
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: chipColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: chipColor.withValues(alpha: 0.5), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bolt_rounded, size: 12, color: chipColor),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                balance.exhausted
                    ? '0 tokens left'
                    : '${balance.formattedTokens} tokens left',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: chipColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OutOfTokensBanner extends StatelessWidget {
  final VoidCallback? onBuyTokens;

  const OutOfTokensBanner({
    super.key,
    this.onBuyTokens,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.red.shade900.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: Colors.redAccent.withValues(alpha: 0.6), width: 1),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: Colors.redAccent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: const [
                Text(
                  "You're out of AI tokens",
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 2),
                Text(
                  "Purchase tokens to continue chatting.",
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryMain,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onBuyTokens ??
                () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const PurchaseLicensePage()),
                  );
                },
            child: const Text('Buy Tokens',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class OverallTokenBar extends StatelessWidget {
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;

  const OverallTokenBar({
    super.key,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
  });

  @override
  Widget build(BuildContext context) {
    if (totalTokens <= 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF181818),
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.arrow_downward_rounded, size: 12, color: Colors.grey),
              const SizedBox(width: 2),
              Text('In: $inputTokens', style: const TextStyle(color: Colors.grey, fontSize: 11)),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.arrow_upward_rounded, size: 12, color: Colors.grey),
              const SizedBox(width: 2),
              Text('Out: $outputTokens', style: const TextStyle(color: Colors.grey, fontSize: 11)),
            ],
          ),
          Text(
            'Total: $totalTokens tokens',
            style: const TextStyle(color: AppColors.primaryMain, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class RichWidgetRenderer extends StatelessWidget {
  final ChatWidgetData widgetData;
  final Function(String action, Map<String, dynamic> data)? onAction;

  const RichWidgetRenderer({
    super.key,
    required this.widgetData,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    switch (widgetData.type) {
      case 'Property_Details_Card':
        return _buildPropertyDetailsCard(context, widgetData.data);
      case 'Risk_Score_Gauge':
        return _buildRiskScoreGauge(context, widgetData.data);
      case 'Top_Perils_List':
        return _buildTopPerilsList(context, widgetData.data);
      case 'License_Package_Card':
        return _buildLicensePackageCard(context, widgetData.data);
      case 'License_Price_Quote':
        return _buildLicensePriceQuote(context, widgetData.data);
      case 'License_Balance_List':
        return _buildLicenseBalanceList(context, widgetData.data);
      case 'Transactions_Table':
        return _buildTransactionsTable(context, widgetData.data);
      case 'Spend_Summary_Card':
        return _buildSpendSummaryCard(context, widgetData.data);
      case 'Invoice_Detail_Card':
        return _buildInvoiceDetailCard(context, widgetData.data);
      case 'Sov_Import_Preview':
        return _buildSovImportPreview(context, widgetData.data);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildPropertyDetailsCard(
      BuildContext context, Map<String, dynamic> data) {
    final address = data['address']?.toString() ?? 'N/A';
    final city = data['city']?.toString() ?? '';
    final coords = data['coordinates'] as Map?;
    final lat = coords?['latitude'];
    final lng = coords?['longitude'];

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.location_city_rounded,
                  color: AppColors.primaryMain, size: 18),
              SizedBox(width: 6),
              Text('Property Details',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          Text(address,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
          if (city.isNotEmpty)
            Text(city,
                style: const TextStyle(color: Colors.grey, fontSize: 11)),
          if (lat != null && lng != null) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final url =
                    Uri.parse('https://www.google.com/maps?q=$lat,$lng');
                if (await canLaunchUrl(url)) launchUrl(url);
              },
              child: Row(
                children: [
                  const Icon(Icons.map_outlined,
                      color: AppColors.primaryMain, size: 14),
                  const SizedBox(width: 4),
                  Text('Map ($lat, $lng)',
                      style: const TextStyle(
                          color: AppColors.primaryMain,
                          fontSize: 11,
                          decoration: TextDecoration.underline)),
                ],
              ),
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildRiskScoreGauge(BuildContext context, Map<String, dynamic> data) {
    final score = (data['score'] as num?)?.toDouble() ?? 0.0;
    final level = data['riskLevel']?.toString() ??
        data['risk_level']?.toString() ??
        'Medium';

    Color gaugeColor = Colors.green;
    if (score >= 67) {
      gaugeColor = Colors.redAccent;
    } else if (score >= 34) {
      gaugeColor = Colors.orangeAccent;
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gaugeColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: (score / 100).clamp(0.0, 1.0),
                  backgroundColor: Colors.white12,
                  color: gaugeColor,
                  strokeWidth: 5,
                ),
                Text('${score.round()}',
                    style: TextStyle(
                        color: gaugeColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Hazard Risk Score',
                  style: TextStyle(color: Colors.grey, fontSize: 11)),
              const SizedBox(height: 2),
              Text(level,
                  style: TextStyle(
                      color: gaugeColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopPerilsList(BuildContext context, Map<String, dynamic> data) {
    final perils = (data['perils'] as List?) ?? [];

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Top Natural Perils',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12)),
          const SizedBox(height: 8),
          ...perils.map((p) {
            final name =
                p['perilName']?.toString() ?? p['name']?.toString() ?? 'Peril';
            final score = (p['severityScore'] as num?)?.toDouble() ??
                (p['score'] as num?)?.toDouble() ??
                0.0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11)),
                      Text('${score.toStringAsFixed(1)}',
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  LinearProgressIndicator(
                    value: (score / 10).clamp(0.0, 1.0),
                    backgroundColor: Colors.white12,
                    color: score >= 7
                        ? Colors.redAccent
                        : (score >= 4 ? Colors.orangeAccent : Colors.green),
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildLicensePackageCard(
      BuildContext context, Map<String, dynamic> data) {
    final title = data['title']?.toString() ?? 'License Package';
    final items = (data['items'] as List?) ?? [];
    final price = data['price']?.toString() ?? '';
    final cycle = data['billingCycle']?.toString() ??
        data['billing_cycle']?.toString() ??
        '';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryMain.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
          const SizedBox(height: 8),
          ...items.map((it) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_outline,
                        size: 14, color: AppColors.primaryMain),
                    const SizedBox(width: 6),
                    Text('${it['name']}: ${it['count']}',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11)),
                  ],
                ),
              )),
          if (price.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('\$$price ${cycle.isNotEmpty ? "/ $cycle" : ""}',
                style: const TextStyle(
                    color: AppColors.primaryMain,
                    fontWeight: FontWeight.bold,
                    fontSize: 14)),
          ],
        ],
      ),
    );
  }

  Widget _buildLicensePriceQuote(
      BuildContext context, Map<String, dynamic> data) {
    final planName = data['planName']?.toString() ??
        data['plan_name']?.toString() ??
        'Quote';
    final price = data['price']?.toString() ?? '';
    final unitPrice = data['pricePerUnit']?.toString() ??
        data['price_per_unit']?.toString() ??
        '';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(planName,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
          const SizedBox(height: 4),
          if (price.isNotEmpty)
            Text('\$$price',
                style: const TextStyle(
                    color: AppColors.primaryMain,
                    fontWeight: FontWeight.bold,
                    fontSize: 15)),
          if (unitPrice.isNotEmpty)
            Text('\$$unitPrice / unit',
                style: const TextStyle(color: Colors.grey, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildLicenseBalanceList(
      BuildContext context, Map<String, dynamic> data) {
    final licenses = (data['licenses'] as List?) ?? [];

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Your Active Licenses',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12)),
          const SizedBox(height: 8),
          ...licenses.map((lic) {
            final name = lic['name']?.toString() ?? 'License';
            final rem = (lic['remaining'] as num?)?.toInt() ?? 0;
            final tot = (lic['total'] as num?)?.toInt() ?? 1;
            final isLow = tot > 0 && rem < (tot * 0.1);

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11)),
                      Text('$rem / $tot left',
                          style: TextStyle(
                              color: isLow ? Colors.redAccent : Colors.grey,
                              fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  LinearProgressIndicator(
                    value: (rem / tot).clamp(0.0, 1.0),
                    backgroundColor: Colors.white12,
                    color: isLow ? Colors.redAccent : AppColors.primaryMain,
                    minHeight: 4,
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTransactionsTable(
      BuildContext context, Map<String, dynamic> data) {
    final title = data['title']?.toString() ?? 'Recent Transactions';
    final rows = (data['rows'] as List?) ?? [];

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12)),
          const SizedBox(height: 8),
          ...rows.take(5).map((r) {
            final status = r['status']?.toString().toLowerCase() ?? '';
            final isSuccess = status == 'success' || status == 'paid';
            final amount = r['amount']?.toString() ?? '';
            return Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r['description']?.toString() ?? 'Transaction',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11)),
                        Text(r['date']?.toString() ?? '',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 10)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('\$$amount',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 11)),
                      Text(isSuccess ? 'Paid' : 'Failed',
                          style: TextStyle(
                              color:
                                  isSuccess ? Colors.green : Colors.redAccent,
                              fontSize: 10)),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSpendSummaryCard(
      BuildContext context, Map<String, dynamic> data) {
    final label = data['periodLabel']?.toString() ?? 'Total Spend';
    final total = data['totalAmount']?.toString() ?? '0';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(color: Colors.grey, fontSize: 11)),
              const SizedBox(height: 2),
              Text('\$$total',
                  style: const TextStyle(
                      color: AppColors.primaryMain,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
            ],
          ),
          const Icon(Icons.account_balance_wallet_outlined,
              color: AppColors.primaryMain, size: 24),
        ],
      ),
    );
  }

  Widget _buildInvoiceDetailCard(
      BuildContext context, Map<String, dynamic> data) {
    final id = data['transactionId']?.toString() ?? 'Invoice';
    final amount = data['amount']?.toString() ?? '0';
    final url = data['invoiceUrl']?.toString();

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Invoice: $id',
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12)),
          const SizedBox(height: 4),
          Text('Amount: \$$amount',
              style: const TextStyle(
                  color: AppColors.primaryMain,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
          if (url != null && url.startsWith('http')) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final u = Uri.parse(url);
                if (await canLaunchUrl(u)) launchUrl(u);
              },
              child: Row(
                children: const [
                  Icon(Icons.picture_as_pdf,
                      color: AppColors.primaryMain, size: 14),
                  SizedBox(width: 4),
                  Text('Open Invoice',
                      style: TextStyle(
                          color: AppColors.primaryMain,
                          fontSize: 11,
                          decoration: TextDecoration.underline)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSovImportPreview(
      BuildContext context, Map<String, dynamic> data) {
    final fileName = data['file_name']?.toString() ?? 'SOV File';
    final totalRows = data['total_rows']?.toString() ?? '0';
    final isImported = data['imported'] == true;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isImported
                ? Colors.green.withValues(alpha: 0.5)
                : AppColors.primaryMain.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(fileName,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isImported
                      ? Colors.green.withValues(alpha: 0.2)
                      : Colors.orange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isImported ? 'Imported' : 'Preview Ready',
                  style: TextStyle(
                      color: isImported ? Colors.green : Colors.orange,
                      fontSize: 10,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Total Records: $totalRows',
              style: const TextStyle(color: Colors.grey, fontSize: 11)),
          if (!isImported) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryMain,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () {
                      if (onAction != null) {
                        onAction!('import_sov', data);
                      }
                    },
                    child: const Text('Proceed to Import',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ]
        ],
      ),
    );
  }
}

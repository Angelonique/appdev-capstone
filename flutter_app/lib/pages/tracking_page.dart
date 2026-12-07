import 'dart:convert';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../theme.dart';

enum _TrackingSegment { reservations, transactions }

class ReservationHistoryPage extends StatefulWidget {
  const ReservationHistoryPage({super.key});

  @override
  State<ReservationHistoryPage> createState() => _ReservationHistoryPageState();
}

class _ReservationHistoryPageState extends State<ReservationHistoryPage> {
  _TrackingSegment segment = _TrackingSegment.reservations;
  String? statusFilter;
  List<dynamic> reservations = [];
  List<dynamic> transactions = [];
  bool loading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      errorMessage = null;
    });
    try {
      final responses = await Future.wait([
        ApiClient.get('/reservations/'),
        ApiClient.get('/transactions/'),
      ]);
      if (!mounted) return;
      final resResp = responses[0];
      final txResp = responses[1];
      if (resResp.statusCode == 200 && txResp.statusCode == 200) {
        setState(() {
          reservations = (jsonDecode(resResp.body)['results'] as List<dynamic>?) ?? [];
          transactions = (jsonDecode(txResp.body)['results'] as List<dynamic>?) ?? [];
          loading = false;
        });
      } else {
        setState(() {
          loading = false;
          errorMessage = 'Failed to load tracking records';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = 'Unable to connect to server';
      });
    }
  }

  List<String> get _filterOptions => segment == _TrackingSegment.reservations
      ? const ['pending', 'approved', 'rejected', 'completed', 'cancelled']
      : const ['issued', 'overdue', 'returned'];

  @override
  Widget build(BuildContext context) {
    final activeList = segment == _TrackingSegment.reservations ? reservations : transactions;
    final filtered = statusFilter == null
        ? activeList
        : activeList.where((item) => item['status'] == statusFilter).toList();

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_TrackingSegment>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _TrackingSegment.reservations,
                    icon: const Icon(Icons.event_note_outlined, size: 18),
                    label: Text(
                      'Reservations (${reservations.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment(
                    value: _TrackingSegment.transactions,
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: Text(
                      'Borrowed (${transactions.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {segment},
                onSelectionChanged: (selection) {
                  setState(() {
                    segment = selection.first;
                    statusFilter = null;
                  });
                },
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: statusFilter == null,
                      onSelected: (_) => setState(() => statusFilter = null),
                    ),
                    ..._filterOptions.map(
                      (status) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text('${status[0].toUpperCase()}${status.substring(1)}'),
                          selected: statusFilter == status,
                          onSelected: (_) => setState(
                            () => statusFilter = statusFilter == status ? null : status,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppTheme.cardBorder),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(errorMessage!),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  segment == _TrackingSegment.reservations
                                      ? Icons.event_busy_outlined
                                      : Icons.inventory_2_outlined,
                                  size: 48,
                                  color: AppTheme.textMuted,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  segment == _TrackingSegment.reservations
                                      ? 'No reservations found'
                                      : 'No borrowing transactions found',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Reserve equipment from the Equipment tab to track it here.',
                                  style: TextStyle(color: AppTheme.textMuted),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final item = Map<String, dynamic>.from(filtered[index] as Map);
                              return segment == _TrackingSegment.reservations
                                  ? _ReservationCard(item: item)
                                  : _TransactionCard(item: item);
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _ReservationCard extends StatelessWidget {
  const _ReservationCard({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final equipment = Map<String, dynamic>.from((item['equipment_detail'] as Map?) ?? {});
    final status = (item['status'] ?? 'pending').toString();
    final reviewNotes = (item['review_notes'] ?? '').toString().trim();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (equipment['name'] ?? 'Equipment #${item['equipment']}').toString(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${equipment['asset_code'] ?? ''} • ${equipment['category'] ?? ''}',
                        style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                StatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.date_range_outlined, size: 16, color: AppTheme.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${formatDisplayDate(item['start_date']?.toString())}  →  ${formatDisplayDate(item['expected_return']?.toString())}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if ((item['purpose'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item['purpose'].toString(),
                style: const TextStyle(fontSize: 13, color: Color(0xFF334155)),
              ),
            ],
            if (reviewNotes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.cardBorder),
                ),
                child: Text(
                  'Note: $reviewNotes',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final equipment = Map<String, dynamic>.from((item['equipment_detail'] as Map?) ?? {});
    final status = (item['status'] ?? 'issued').toString();
    final actualReturn = item['actual_return']?.toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (equipment['name'] ?? 'Equipment #${item['equipment']}').toString(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${equipment['asset_code'] ?? ''} • ${equipment['category'] ?? ''}',
                        style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                StatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.schedule_outlined, size: 16, color: AppTheme.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Issued: ${formatDisplayDate(item['issuance_date']?.toString())}  •  Due: ${formatDisplayDate(item['expected_return']?.toString())}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            if (actualReturn != null && actualReturn.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.assignment_turned_in_outlined, size: 16, color: AppTheme.primaryGreen),
                  const SizedBox(width: 6),
                  Text(
                    'Returned: ${formatDisplayDate(actualReturn)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryGreen,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

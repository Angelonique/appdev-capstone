import 'dart:convert';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../theme.dart';

enum _CustodianSection { pending, readyToIssue, activeReturns }

const List<(String, String)> kConditionOptions = [
  ('excellent', 'Excellent'),
  ('good', 'Good'),
  ('fair', 'Fair'),
  ('damaged', 'Damaged'),
  ('maintenance', 'Under Maintenance'),
];

class CustodianPage extends StatefulWidget {
  const CustodianPage({super.key});

  @override
  State<CustodianPage> createState() => _CustodianPageState();
}

class _CustodianPageState extends State<CustodianPage> {
  final searchController = TextEditingController();
  _CustodianSection section = _CustodianSection.pending;
  List<dynamic> reservations = [];
  List<dynamic> transactions = [];
  bool loading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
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
      if (responses[0].statusCode == 200 && responses[1].statusCode == 200) {
        setState(() {
          reservations = (jsonDecode(responses[0].body)['results'] as List<dynamic>?) ?? [];
          transactions = (jsonDecode(responses[1].body)['results'] as List<dynamic>?) ?? [];
          loading = false;
        });
      } else {
        setState(() {
          loading = false;
          errorMessage = 'Failed to load custodian workflows';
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

  bool _matchesQuery(Map<String, dynamic> item, {required bool isTransaction}) {
    final q = searchController.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    final equipment = Map<String, dynamic>.from((item['equipment_detail'] as Map?) ?? {});
    final borrower = Map<String, dynamic>.from((item['borrower_detail'] as Map?) ?? {});
    final haystack = [
      equipment['name'],
      equipment['asset_code'],
      borrower['username'],
      borrower['first_name'],
      borrower['last_name'],
      if (!isTransaction) item['purpose'],
    ].whereType<Object>().join(' ').toLowerCase();
    return haystack.contains(q);
  }

  Future<void> _reviewReservation(int id, String action) async {
    final notesController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(action == 'approve' ? 'Approve Reservation' : 'Reject Reservation'),
        content: TextField(
          controller: notesController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Review notes (optional)',
            hintText: 'Add instructions or reason...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action == 'approve' ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      notesController.dispose();
      return;
    }

    try {
      final response = await ApiClient.post(
        '/reservations/$id/$action/',
        {'review_notes': notesController.text.trim()},
      );
      notesController.dispose();
      if (!mounted) return;
      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              action == 'approve' ? 'Reservation approved' : 'Reservation rejected',
            ),
          ),
        );
        load();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ApiClient.extractErrorMessage(response.statusCode, response.body),
            ),
          ),
        );
      }
    } catch (_) {
      notesController.dispose();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to connect to server')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTxReservationIds = transactions
        .where((tx) => tx['status'] == 'issued' || tx['status'] == 'overdue')
        .map((tx) => tx['reservation'])
        .whereType<int>()
        .toSet();

    final pendingList = reservations
        .where((r) => r['status'] == 'pending')
        .map((r) => Map<String, dynamic>.from(r as Map))
        .where((r) => _matchesQuery(r, isTransaction: false))
        .toList();

    final readyToIssueList = reservations
        .where((r) => r['status'] == 'approved' && !activeTxReservationIds.contains(r['id']))
        .map((r) => Map<String, dynamic>.from(r as Map))
        .where((r) => _matchesQuery(r, isTransaction: false))
        .toList();

    final activeReturnsList = transactions
        .where((tx) => tx['status'] == 'issued' || tx['status'] == 'overdue')
        .map((tx) => Map<String, dynamic>.from(tx as Map))
        .where((tx) => _matchesQuery(tx, isTransaction: true))
        .toList();

    final currentList = switch (section) {
      _CustodianSection.pending => pendingList,
      _CustodianSection.readyToIssue => readyToIssueList,
      _CustodianSection.activeReturns => activeReturnsList,
    };

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search borrower, equipment, asset code...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<_CustodianSection>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _CustodianSection.pending,
                    label: Text(
                      'Approve (${pendingList.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment(
                    value: _CustodianSection.readyToIssue,
                    label: Text(
                      'Issue (${readyToIssueList.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment(
                    value: _CustodianSection.activeReturns,
                    label: Text(
                      'Return (${activeReturnsList.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {section},
                onSelectionChanged: (sel) => setState(() => section = sel.first),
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
                  : currentList.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.assignment_turned_in_outlined,
                                  size: 48,
                                  color: AppTheme.textMuted,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  switch (section) {
                                    _CustodianSection.pending => 'No pending reservation requests',
                                    _CustodianSection.readyToIssue => 'No approved items awaiting issuance',
                                    _CustodianSection.activeReturns => 'No active or overdue items to return',
                                  },
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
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
                            itemCount: currentList.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final item = currentList[index];
                              if (section == _CustodianSection.activeReturns) {
                                return _CustodianReturnCard(
                                  item: item,
                                  onReturn: () async {
                                    final ok = await showReturnSheet(context, item);
                                    if (ok == true && mounted) {
                                      load();
                                    }
                                  },
                                );
                              }
                              return _CustodianReservationCard(
                                item: item,
                                isPending: section == _CustodianSection.pending,
                                onApprove: () => _reviewReservation(item['id'] as int, 'approve'),
                                onReject: () => _reviewReservation(item['id'] as int, 'reject'),
                                onIssue: () async {
                                  final ok = await showIssueSheet(context, item);
                                  if (ok == true && mounted) {
                                    load();
                                  }
                                },
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _CustodianReservationCard extends StatelessWidget {
  const _CustodianReservationCard({
    required this.item,
    required this.isPending,
    required this.onApprove,
    required this.onReject,
    required this.onIssue,
  });

  final Map<String, dynamic> item;
  final bool isPending;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onIssue;

  @override
  Widget build(BuildContext context) {
    final equipment = Map<String, dynamic>.from((item['equipment_detail'] as Map?) ?? {});
    final borrower = Map<String, dynamic>.from((item['borrower_detail'] as Map?) ?? {});
    final borrowerName = [borrower['first_name'], borrower['last_name']]
        .where((v) => v != null && v.toString().trim().isNotEmpty)
        .join(' ');
    final displayBorrower = borrowerName.isNotEmpty
        ? borrowerName
        : (borrower['username'] ?? 'Borrower').toString();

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
                        (equipment['name'] ?? 'Equipment').toString(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${equipment['asset_code'] ?? ''} • $displayBorrower',
                        style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                StatusBadge(status: (item['status'] ?? 'pending').toString()),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Period: ${formatDisplayDate(item['start_date']?.toString())} → ${formatDisplayDate(item['expected_return']?.toString())}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            if ((item['purpose'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                item['purpose'].toString(),
                style: const TextStyle(fontSize: 13, color: Color(0xFF334155)),
              ),
            ],
            const SizedBox(height: 12),
            if (isPending)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onReject,
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onApprove,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Approve'),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onIssue,
                  icon: const Icon(Icons.outbox_outlined, size: 18),
                  label: const Text('Issue Equipment'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CustodianReturnCard extends StatelessWidget {
  const _CustodianReturnCard({required this.item, required this.onReturn});

  final Map<String, dynamic> item;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final equipment = Map<String, dynamic>.from((item['equipment_detail'] as Map?) ?? {});
    final borrower = Map<String, dynamic>.from((item['borrower_detail'] as Map?) ?? {});
    final borrowerName = [borrower['first_name'], borrower['last_name']]
        .where((v) => v != null && v.toString().trim().isNotEmpty)
        .join(' ');
    final displayBorrower = borrowerName.isNotEmpty
        ? borrowerName
        : (borrower['username'] ?? 'Borrower').toString();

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
                        (equipment['name'] ?? 'Equipment').toString(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${equipment['asset_code'] ?? ''} • $displayBorrower',
                        style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                StatusBadge(status: (item['status'] ?? 'issued').toString()),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Issued: ${formatDisplayDate(item['issuance_date']?.toString())}  •  Due: ${formatDisplayDate(item['expected_return']?.toString())}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onReturn,
                icon: const Icon(Icons.assignment_return_outlined, size: 18),
                label: const Text('Process Return & Verify Condition'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool?> showIssueSheet(BuildContext context, Map<String, dynamic> reservation) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ConditionActionSheet(
      title: 'Issue Equipment',
      subtitle:
          '${(reservation['equipment_detail']?['name'] ?? 'Equipment')} • ${(reservation['equipment_detail']?['asset_code'] ?? '')}',
      buttonLabel: 'Confirm Issuance',
      initialCondition: (reservation['equipment_detail']?['condition'] ?? 'good').toString(),
      showRemarks: false,
      onSubmit: (condition, _) => ApiClient.post('/transactions/issue/', {
        'reservation': reservation['id'],
        'initial_condition': condition,
      }),
      successStatusCode: 201,
      successMessage: 'Equipment issued successfully',
    ),
  );
}

Future<bool?> showReturnSheet(BuildContext context, Map<String, dynamic> transaction) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ConditionActionSheet(
      title: 'Return & Verify Condition',
      subtitle:
          '${(transaction['equipment_detail']?['name'] ?? 'Equipment')} • ${(transaction['equipment_detail']?['asset_code'] ?? '')}',
      buttonLabel: 'Complete Return',
      initialCondition: (transaction['equipment_detail']?['condition'] ?? 'good').toString(),
      showRemarks: true,
      onSubmit: (condition, remarks) =>
          ApiClient.post('/transactions/${transaction['id']}/return_equipment/', {
        'returned_condition': condition,
        'remarks': remarks,
      }),
      successStatusCode: 200,
      successMessage: 'Equipment returned and condition recorded',
    ),
  );
}

Future<bool?> showVerifyConditionSheet(BuildContext context, Map<String, dynamic> equipment) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ConditionActionSheet(
      title: 'Verify Equipment Condition',
      subtitle: '${equipment['name']} • ${equipment['asset_code']}',
      buttonLabel: 'Save Verification',
      initialCondition: (equipment['condition'] ?? 'good').toString(),
      showRemarks: true,
      onSubmit: (condition, remarks) =>
          ApiClient.post('/equipment/${equipment['id']}/verify_condition/', {
        'condition': condition,
        'remarks': remarks,
      }),
      successStatusCode: 200,
      successMessage: 'Equipment condition verified',
    ),
  );
}

Future<bool?> showWalkInIssueSheet(BuildContext context, Map<String, dynamic> equipment) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _WalkInIssueSheet(equipment: equipment),
  );
}

class _WalkInIssueSheet extends StatefulWidget {
  const _WalkInIssueSheet({required this.equipment});

  final Map<String, dynamic> equipment;

  @override
  State<_WalkInIssueSheet> createState() => _WalkInIssueSheetState();
}

class _WalkInIssueSheetState extends State<_WalkInIssueSheet> {
  final formKey = GlobalKey<FormState>();
  final usernameController = TextEditingController();

  List<Map<String, dynamic>> borrowers = [];
  int? selectedBorrowerId;
  bool loadingBorrowers = true;
  bool useManualUsername = false;

  DateTime expectedReturn = DateTime.now().add(const Duration(days: 1));
  late String condition;
  bool submitting = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    final initial = (widget.equipment['condition'] ?? 'good').toString();
    final valid = kConditionOptions.map((e) => e.$1).toSet();
    condition = valid.contains(initial) ? initial : 'good';
    _loadBorrowers();
  }

  @override
  void dispose() {
    usernameController.dispose();
    super.dispose();
  }

  Future<void> _loadBorrowers() async {
    try {
      final response = await ApiClient.get('/transactions/borrowers/');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final list = (jsonDecode(response.body) as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        setState(() {
          borrowers = list;
          if (list.isNotEmpty) {
            selectedBorrowerId = list.first['id'] as int;
          } else {
            useManualUsername = true;
          }
          loadingBorrowers = false;
        });
      } else {
        setState(() {
          loadingBorrowers = false;
          useManualUsername = true;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loadingBorrowers = false;
        useManualUsername = true;
      });
    }
  }

  Future<void> _pickReturnDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: expectedReturn.isBefore(now) ? now : expectedReturn,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => expectedReturn = picked);
    }
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      submitting = true;
      errorMessage = null;
    });
    try {
      final payload = <String, dynamic>{
        'equipment': widget.equipment['id'],
        'expected_return': formatApiDate(expectedReturn),
        'initial_condition': condition,
      };
      if (useManualUsername) {
        payload['borrower_username'] = usernameController.text.trim();
      } else {
        payload['borrower'] = selectedBorrowerId;
      }

      final response = await ApiClient.post('/transactions/issue/', payload);
      if (!mounted) return;
      if (response.statusCode == 201) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Issued ${widget.equipment['name']} to walk-in borrower')),
        );
      } else {
        setState(() {
          submitting = false;
          errorMessage = ApiClient.extractErrorMessage(
            response.statusCode,
            response.body,
            fallback: 'Could not issue equipment',
          );
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        submitting = false;
        errorMessage = 'Unable to connect to server';
      });
    }
  }

  String _borrowerLabel(Map<String, dynamic> b) {
    final fullName = [b['first_name'], b['last_name']]
        .where((v) => v != null && v.toString().trim().isNotEmpty)
        .join(' ');
    return fullName.isNotEmpty ? '$fullName (@${b['username']})' : '@${b['username']}';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Issue to Walk-in Customer',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.equipment['name']} • ${widget.equipment['asset_code']}',
                style: const TextStyle(color: AppTheme.textMuted),
              ),
              const SizedBox(height: 16),
              if (loadingBorrowers)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (!useManualUsername && borrowers.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: selectedBorrowerId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Walk-in Borrower'),
                  items: borrowers
                      .map((b) => DropdownMenuItem<int>(
                            value: b['id'] as int,
                            child: Text(_borrowerLabel(b), overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: submitting ? null : (val) => setState(() => selectedBorrowerId = val),
                )
              else
                TextFormField(
                  controller: usernameController,
                  decoration: const InputDecoration(
                    labelText: 'Borrower Username',
                    hintText: 'Enter borrower username',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Borrower username is required' : null,
                ),
              if (!loadingBorrowers && borrowers.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: submitting
                        ? null
                        : () => setState(() => useManualUsername = !useManualUsername),
                    child: Text(
                      useManualUsername ? 'Select from account list' : 'Enter username manually',
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              InkWell(
                onTap: submitting ? null : _pickReturnDate,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Expected return date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  child: Text(
                    formatDisplayDate(expectedReturn.toIso8601String()),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: condition,
                decoration: const InputDecoration(labelText: 'Initial Condition'),
                items: kConditionOptions
                    .map((opt) => DropdownMenuItem(value: opt.$1, child: Text(opt.$2)))
                    .toList(),
                onChanged: submitting ? null : (val) => setState(() => condition = val ?? 'good'),
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(errorMessage!, style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13)),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: submitting ? null : _submit,
                icon: const Icon(Icons.outbox_outlined, size: 18),
                label: submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Issue Equipment'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConditionActionSheet extends StatefulWidget {
  const _ConditionActionSheet({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.initialCondition,
    required this.showRemarks,
    required this.onSubmit,
    required this.successStatusCode,
    required this.successMessage,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final String initialCondition;
  final bool showRemarks;
  final Future<dynamic> Function(String condition, String remarks) onSubmit;
  final int successStatusCode;
  final String successMessage;

  @override
  State<_ConditionActionSheet> createState() => _ConditionActionSheetState();
}

class _ConditionActionSheetState extends State<_ConditionActionSheet> {
  late String condition;
  final remarksController = TextEditingController();
  bool submitting = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    final valid = kConditionOptions.map((e) => e.$1).toSet();
    condition = valid.contains(widget.initialCondition) ? widget.initialCondition : 'good';
  }

  @override
  void dispose() {
    remarksController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      submitting = true;
      errorMessage = null;
    });
    try {
      final response = await widget.onSubmit(condition, remarksController.text.trim());
      if (!mounted) return;
      if (response.statusCode == widget.successStatusCode) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.successMessage)),
        );
      } else {
        setState(() {
          submitting = false;
          errorMessage = ApiClient.extractErrorMessage(
            response.statusCode,
            response.body,
            fallback: 'Action failed',
          );
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        submitting = false;
        errorMessage = 'Unable to connect to server';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(widget.subtitle, style: const TextStyle(color: AppTheme.textMuted)),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: condition,
              decoration: const InputDecoration(labelText: 'Equipment Condition'),
              items: kConditionOptions
                  .map((opt) => DropdownMenuItem(value: opt.$1, child: Text(opt.$2)))
                  .toList(),
              onChanged: submitting ? null : (val) => setState(() => condition = val ?? 'good'),
            ),
            if (widget.showRemarks) ...[
              const SizedBox(height: 12),
              TextField(
                controller: remarksController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Inspection remarks (optional)',
                  hintText: 'Note any wear, damage, or accessories...',
                  alignLabelWithHint: true,
                ),
              ),
            ],
            if (errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(errorMessage!, style: const TextStyle(color: Color(0xFFB91C1C))),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: submitting ? null : _submit,
              child: submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(widget.buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}

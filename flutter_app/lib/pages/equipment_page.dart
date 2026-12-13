import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../theme.dart';
import 'custodian_page.dart';

class EquipmentPage extends StatefulWidget {
  const EquipmentPage({
    super.key,
    this.role = 'borrower',
    this.onTrackRequested,
  });

  final String role;
  final VoidCallback? onTrackRequested;

  @override
  State<EquipmentPage> createState() => _EquipmentPageState();
}

class _EquipmentPageState extends State<EquipmentPage> {
  final searchController = TextEditingController();
  Timer? _debounce;

  List<dynamic> equipment = [];
  List<String> categories = [];
  String? selectedCategory;
  bool availableOnly = false;
  bool loading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      errorMessage = null;
    });
    try {
      final params = <String, String>{'ordering': 'name'};
      final query = searchController.text.trim();
      if (query.isNotEmpty) params['search'] = query;
      if (selectedCategory != null) params['category'] = selectedCategory!;
      if (availableOnly) params['status'] = 'available';

      final uri = Uri(path: '/equipment/', queryParameters: params).toString();
      final response = await ApiClient.get(uri);
      if (!mounted) return;
      if (response.statusCode == 200) {
        final results = (jsonDecode(response.body)['results'] as List<dynamic>?) ?? [];
        final discoveredCategories = results
            .map((e) => (e['category'] ?? '').toString())
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
        setState(() {
          equipment = results;
          if (categories.isEmpty && discoveredCategories.isNotEmpty) {
            categories = discoveredCategories;
          }
          loading = false;
        });
      } else {
        setState(() {
          loading = false;
          errorMessage = ApiClient.extractErrorMessage(
            response.statusCode,
            response.body,
            fallback: 'Failed to load equipment',
          );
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

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), load);
  }

  IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('audio') || lower.contains('visual') || lower.contains('camera')) {
      return Icons.videocam_outlined;
    }
    if (lower.contains('lab') || lower.contains('science') || lower.contains('micro')) {
      return Icons.science_outlined;
    }
    if (lower.contains('compute') || lower.contains('laptop') || lower.contains('it')) {
      return Icons.laptop_mac_outlined;
    }
    if (lower.contains('tool') || lower.contains('engineer')) {
      return Icons.handyman_outlined;
    }
    return Icons.inventory_2_outlined;
  }

  bool get _isStaff => widget.role == 'custodian' || widget.role == 'administrator';

  Future<void> _openReserve(Map<String, dynamic> item) async {
    final reserved = await showReserveSheet(context, item);
    if (reserved == true && mounted) {
      load();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reservation submitted for ${item['name']}'),
          action: widget.onTrackRequested != null
              ? SnackBarAction(label: 'Track', onPressed: widget.onTrackRequested!)
              : null,
        ),
      );
    }
  }

  Future<void> _openWalkInIssue(Map<String, dynamic> item) async {
    final issued = await showWalkInIssueSheet(context, item);
    if (issued == true && mounted) {
      load();
    }
  }

  Future<void> _openVerifyCondition(Map<String, dynamic> item) async {
    final verified = await showVerifyConditionSheet(context, item);
    if (verified == true && mounted) {
      load();
    }
  }

  void _openDetails(Map<String, dynamic> item) {
    showEquipmentDetailSheet(
      context,
      item,
      isStaff: _isStaff,
      onReserve: () => _openReserve(item),
      onWalkInIssue: () => _openWalkInIssue(item),
      onVerifyCondition: () => _openVerifyCondition(item),
      onTrack: widget.onTrackRequested,
    );
  }

  @override
  Widget build(BuildContext context) {
    final availableCount = equipment.where((item) => item['availability'] == true).length;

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
                onChanged: _onSearchChanged,
                onSubmitted: (_) => load(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search name, asset code, model...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            searchController.clear();
                            load();
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('Available only'),
                      selected: availableOnly,
                      onSelected: (selected) {
                        setState(() => availableOnly = selected);
                        load();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('All categories'),
                      selected: selectedCategory == null,
                      onSelected: (_) {
                        setState(() => selectedCategory = null);
                        load();
                      },
                    ),
                    ...categories.map(
                      (cat) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: selectedCategory == cat,
                          onSelected: (_) {
                            setState(() => selectedCategory = selectedCategory == cat ? null : cat);
                            load();
                          },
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
        if (!loading && errorMessage == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${equipment.length} items • $availableCount available',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (_isStaff)
                  FilledButton.icon(
                    onPressed: () async {
                      final created = await showAddEquipmentSheet(context);
                      if (created == true && mounted) {
                        load();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Equipment added successfully')),
                        );
                      }
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Equipment'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  )
                else if (widget.onTrackRequested != null)
                  TextButton.icon(
                    onPressed: widget.onTrackRequested,
                    icon: const Icon(Icons.track_changes_outlined, size: 18),
                    label: const Text('Track Bookings'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : errorMessage != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off_outlined, size: 48, color: AppTheme.textMuted),
                            const SizedBox(height: 12),
                            Text(errorMessage!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: load,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : equipment.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.search_off_rounded, size: 48, color: AppTheme.textMuted),
                                const SizedBox(height: 12),
                                const Text(
                                  'No equipment matches your filters',
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Try clearing the search or category filter.',
                                  style: TextStyle(color: AppTheme.textMuted),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: load,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                            itemCount: equipment.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final item = Map<String, dynamic>.from(equipment[index] as Map);
                              final isAvailable = item['availability'] == true;
                              final status = (item['status'] ?? 'unknown').toString();
                              final condition = (item['condition'] ?? 'good').toString();
                              final model = [item['manufacturer'], item['model']]
                                  .where((v) => v != null && v.toString().trim().isNotEmpty)
                                  .join(' ');
                              final locationName = (item['location_name'] ?? '').toString().trim();

                              return Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _openDetails(item),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              width: 44,
                                              height: 44,
                                              decoration: BoxDecoration(
                                                color: isAvailable
                                                    ? AppTheme.softGreen
                                                    : const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Icon(
                                                _categoryIcon((item['category'] ?? '').toString()),
                                                color: isAvailable
                                                    ? AppTheme.primaryGreen
                                                    : AppTheme.textMuted,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    (item['name'] ?? '').toString(),
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF0F172A),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${item['asset_code']} • ${item['category']}',
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      color: AppTheme.textMuted,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Row(
                                                    children: [
                                                      const Icon(
                                                        Icons.location_on_outlined,
                                                        size: 14,
                                                        color: AppTheme.textMuted,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Expanded(
                                                        child: Text(
                                                          locationName.isNotEmpty
                                                              ? locationName
                                                              : 'No location assigned',
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            fontSize: 12,
                                                            color: AppTheme.textMuted,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  if (model.isNotEmpty) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      model,
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: AppTheme.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            StatusBadge(status: isAvailable ? 'available' : status),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          alignment: WrapAlignment.spaceBetween,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF8FAFC),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: AppTheme.cardBorder),
                                              ),
                                              child: Text(
                                                'Condition: ${condition[0].toUpperCase()}${condition.substring(1)}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF334155),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                OutlinedButton(
                                                  onPressed: () => _openDetails(item),
                                                  style: OutlinedButton.styleFrom(
                                                    minimumSize: const Size(0, 36),
                                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                                  ),
                                                  child: const Text('Details'),
                                                ),
                                                const SizedBox(width: 8),
                                                if (_isStaff) ...[
                                                  if (isAvailable)
                                                    FilledButton.icon(
                                                      onPressed: () => _openWalkInIssue(item),
                                                      icon: const Icon(Icons.outbox_outlined, size: 16),
                                                      label: const Text('Issue Walk-in'),
                                                      style: FilledButton.styleFrom(
                                                        minimumSize: const Size(0, 36),
                                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                                      ),
                                                    )
                                                  else
                                                    FilledButton.tonalIcon(
                                                      onPressed: () => _openVerifyCondition(item),
                                                      icon: const Icon(Icons.fact_check_outlined, size: 16),
                                                      label: const Text('Verify'),
                                                      style: FilledButton.styleFrom(
                                                        minimumSize: const Size(0, 36),
                                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                                      ),
                                                    ),
                                                ] else if (isAvailable)
                                                  FilledButton.icon(
                                                    onPressed: () => _openReserve(item),
                                                    icon: const Icon(Icons.event_available, size: 16),
                                                    label: const Text('Reserve'),
                                                    style: FilledButton.styleFrom(
                                                      minimumSize: const Size(0, 36),
                                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                                    ),
                                                  )
                                                else if (widget.onTrackRequested != null)
                                                  FilledButton.tonalIcon(
                                                    onPressed: widget.onTrackRequested,
                                                    icon: const Icon(Icons.track_changes, size: 16),
                                                    label: const Text('Track'),
                                                    style: FilledButton.styleFrom(
                                                      minimumSize: const Size(0, 36),
                                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

void showEquipmentDetailSheet(
  BuildContext context,
  Map<String, dynamic> item, {
  bool isStaff = false,
  required VoidCallback onReserve,
  VoidCallback? onWalkInIssue,
  VoidCallback? onVerifyCondition,
  VoidCallback? onTrack,
}) {
  final isAvailable = item['availability'] == true;
  final status = (item['status'] ?? 'unknown').toString();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (item['name'] ?? '').toString(),
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item['asset_code']} • ${item['category']}',
                          style: const TextStyle(color: AppTheme.textMuted),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: AppTheme.primaryGreen,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                (item['location_name'] ?? '').toString().trim().isNotEmpty
                                    ? item['location_name'].toString().trim()
                                    : 'No location assigned',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: isAvailable ? 'available' : status),
                ],
              ),
              const SizedBox(height: 16),
              _DetailRow(label: 'Condition', value: (item['condition'] ?? '—').toString()),
              _DetailRow(label: 'Location', value: (item['location_name'] ?? '').toString()),
              _DetailRow(label: 'Manufacturer', value: (item['manufacturer'] ?? '').toString()),
              _DetailRow(label: 'Model', value: (item['model'] ?? '').toString()),
              _DetailRow(label: 'Serial Number', value: (item['serial_number'] ?? '').toString()),
              if ((item['description'] ?? '').toString().trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  item['description'].toString(),
                  style: const TextStyle(color: Color(0xFF334155), height: 1.4),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  if (isStaff) ...[
                    if (onVerifyCondition != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onVerifyCondition();
                          },
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('Verify Condition'),
                        ),
                      ),
                    ],
                    if (isAvailable && onWalkInIssue != null) ...[
                      if (onVerifyCondition != null) const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onWalkInIssue();
                          },
                          icon: const Icon(Icons.outbox_outlined),
                          label: const Text('Issue Walk-in'),
                        ),
                      ),
                    ],
                  ] else ...[
                    if (onTrack != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onTrack();
                          },
                          icon: const Icon(Icons.track_changes_outlined),
                          label: const Text('Track Bookings'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (isAvailable)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onReserve();
                          },
                          icon: const Icon(Icons.event_available),
                          label: const Text('Reserve'),
                        ),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool?> showReserveSheet(BuildContext context, Map<String, dynamic> item) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _ReserveSheet(item: item),
  );
}

class _ReserveSheet extends StatefulWidget {
  const _ReserveSheet({required this.item});

  final Map<String, dynamic> item;

  @override
  State<_ReserveSheet> createState() => _ReserveSheetState();
}

class _ReserveSheetState extends State<_ReserveSheet> {
  final formKey = GlobalKey<FormState>();
  final purposeController = TextEditingController();

  DateTime startDate = DateTime.now();
  DateTime expectedReturn = DateTime.now().add(const Duration(days: 1));
  bool submitting = false;
  String? errorMessage;

  @override
  void dispose() {
    purposeController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? startDate : expectedReturn;
    final first = isStart ? DateTime.now() : startDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        startDate = picked;
        if (expectedReturn.isBefore(startDate)) {
          expectedReturn = startDate.add(const Duration(days: 1));
        }
      } else {
        expectedReturn = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      submitting = true;
      errorMessage = null;
    });
    try {
      final response = await ApiClient.post('/reservations/', {
        'equipment': widget.item['id'],
        'start_date': formatApiDate(startDate),
        'expected_return': formatApiDate(expectedReturn),
        'purpose': purposeController.text.trim(),
      });
      if (!mounted) return;
      if (response.statusCode == 201) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          submitting = false;
          errorMessage = ApiClient.extractErrorMessage(
            response.statusCode,
            response.body,
            fallback: 'Could not submit reservation',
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
                'Reserve Equipment',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.item['name']} (${widget.item['asset_code']})',
                style: const TextStyle(color: AppTheme.textMuted),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _DatePickerTile(
                      label: 'Start date',
                      value: formatDisplayDate(startDate.toIso8601String()),
                      onTap: submitting ? null : () => _pickDate(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _DatePickerTile(
                      label: 'Expected return',
                      value: formatDisplayDate(expectedReturn.toIso8601String()),
                      onTap: submitting ? null : () => _pickDate(isStart: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: purposeController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Purpose / Class / Event',
                  hintText: 'e.g. Physics laboratory experiment',
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a purpose for this reservation';
                  }
                  return null;
                },
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    errorMessage!,
                    style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
                  ),
                ),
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
                    : const Text('Submit Reservation'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DatePickerTile extends StatelessWidget {
  const _DatePickerTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      ),
    );
  }
}


Future<bool?> showAddEquipmentSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _AddEquipmentSheet(),
  );
}

class _AddEquipmentSheet extends StatefulWidget {
  const _AddEquipmentSheet();

  @override
  State<_AddEquipmentSheet> createState() => _AddEquipmentSheetState();
}

class _AddEquipmentSheetState extends State<_AddEquipmentSheet> {
  final formKey = GlobalKey<FormState>();
  final assetCodeController = TextEditingController();
  final nameController = TextEditingController();
  final categoryController = TextEditingController();
  final serialController = TextEditingController();
  final manufacturerController = TextEditingController();
  final modelController = TextEditingController();
  final descriptionController = TextEditingController();

  String condition = 'good';
  String status = 'available';
  bool submitting = false;
  String? errorMessage;

  @override
  void dispose() {
    assetCodeController.dispose();
    nameController.dispose();
    categoryController.dispose();
    serialController.dispose();
    manufacturerController.dispose();
    modelController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      submitting = true;
      errorMessage = null;
    });
    try {
      final response = await ApiClient.post('/equipment/', {
        'asset_code': assetCodeController.text.trim(),
        'name': nameController.text.trim(),
        'category': categoryController.text.trim(),
        'serial_number': serialController.text.trim(),
        'manufacturer': manufacturerController.text.trim(),
        'model': modelController.text.trim(),
        'condition': condition,
        'status': status,
        'description': descriptionController.text.trim(),
      });
      if (!mounted) return;
      if (response.statusCode == 201) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          submitting = false;
          errorMessage = ApiClient.extractErrorMessage(
            response.statusCode,
            response.body,
            fallback: 'Could not add equipment',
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
                'Add Equipment',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: assetCodeController,
                decoration: const InputDecoration(labelText: 'Asset Code *'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Asset code is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Equipment Name *'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Equipment name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: categoryController,
                decoration: const InputDecoration(labelText: 'Category *'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Category is required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: manufacturerController,
                      decoration: const InputDecoration(labelText: 'Manufacturer'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: modelController,
                      decoration: const InputDecoration(labelText: 'Model'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: serialController,
                decoration: const InputDecoration(labelText: 'Serial Number'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: condition,
                      decoration: const InputDecoration(labelText: 'Condition'),
                      items: kConditionOptions
                          .map((opt) => DropdownMenuItem(value: opt.$1, child: Text(opt.$2)))
                          .toList(),
                      onChanged: submitting ? null : (val) => setState(() => condition = val ?? 'good'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(value: 'available', child: Text('Available')),
                        DropdownMenuItem(value: 'reserved', child: Text('Reserved')),
                        DropdownMenuItem(value: 'borrowed', child: Text('Borrowed')),
                        DropdownMenuItem(value: 'maintenance', child: Text('Maintenance')),
                        DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
                      ],
                      onChanged: submitting ? null : (val) => setState(() => status = val ?? 'available'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(errorMessage!, style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13)),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: submitting ? null : _submit,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Save Equipment'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

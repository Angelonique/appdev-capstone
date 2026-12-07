import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../api_client.dart';
import '../theme.dart';
import 'custodian_page.dart';
import 'equipment_page.dart';

class QrPage extends StatefulWidget {
  const QrPage({
    super.key,
    this.role = 'borrower',
    this.onTrackRequested,
  });

  final String role;
  final VoidCallback? onTrackRequested;

  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> {
  final codeController = TextEditingController();
  final scannerController = MobileScannerController(autoStart: true);

  Map<String, dynamic>? scannedEquipment;
  Map<String, dynamic>? issuableReservation;
  Map<String, dynamic>? activeTransaction;
  String statusMessage = 'Scan an equipment QR code or enter its asset code';
  String? lastCode;
  bool lookingUp = false;

  bool get _isStaff => widget.role == 'custodian' || widget.role == 'administrator';

  @override
  void dispose() {
    codeController.dispose();
    scannerController.dispose();
    super.dispose();
  }

  String _extractAssetCode(String raw) {
    final match = RegExp(r'Asset Code:\s*([^\r\n]+)', caseSensitive: false).firstMatch(raw);
    if (match != null && match.group(1) != null) {
      return match.group(1)!.trim();
    }
    return raw.trim();
  }

  Future<void> _lookupCode(String rawCode, {bool force = false}) async {
    final code = _extractAssetCode(rawCode);
    if (code.isEmpty || lookingUp || (!force && code == lastCode)) return;

    setState(() {
      lookingUp = true;
      lastCode = code;
      statusMessage = 'Looking up $code...';
    });

    try {
      final encoded = Uri.encodeComponent(code);
      final response = await ApiClient.get('/equipment/qr/$encoded/');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final item = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
        Map<String, dynamic>? foundReservation;
        Map<String, dynamic>? foundTransaction;

        if (_isStaff) {
          final eqId = item['id'];
          final staffResponses = await Future.wait([
            ApiClient.get('/reservations/?equipment=$eqId&status=approved'),
            ApiClient.get('/transactions/?equipment=$eqId'),
          ]);
          if (staffResponses[1].statusCode == 200) {
            final txList = (jsonDecode(staffResponses[1].body)['results'] as List<dynamic>?) ?? [];
            for (final tx in txList) {
              if (tx['status'] == 'issued' || tx['status'] == 'overdue') {
                foundTransaction = Map<String, dynamic>.from(tx as Map);
                break;
              }
            }
          }
          if (foundTransaction == null && staffResponses[0].statusCode == 200) {
            final resList = (jsonDecode(staffResponses[0].body)['results'] as List<dynamic>?) ?? [];
            if (resList.isNotEmpty) {
              foundReservation = Map<String, dynamic>.from(resList.first as Map);
            }
          }
        }

        if (!mounted) return;
        setState(() {
          scannedEquipment = item;
          issuableReservation = foundReservation;
          activeTransaction = foundTransaction;
          statusMessage = '';
          lookingUp = false;
        });

        if (!_isStaff) {
          showEquipmentDetailSheet(
            context,
            item,
            isStaff: false,
            onReserve: () async {
              final reserved = await showReserveSheet(context, item);
              if (reserved == true && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Reservation submitted for ${item['name']}')),
                );
                _lookupCode(item['asset_code'].toString(), force: true);
              }
            },
            onTrack: widget.onTrackRequested,
          );
        }
      } else {
        setState(() {
          scannedEquipment = null;
          issuableReservation = null;
          activeTransaction = null;
          statusMessage = 'Equipment "$code" not found';
          lookingUp = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        scannedEquipment = null;
        issuableReservation = null;
        activeTransaction = null;
        statusMessage = 'Unable to connect to server';
        lookingUp = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = scannedEquipment;
    final isAvailable = item != null && item['availability'] == true;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: codeController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (val) => _lookupCode(val, force: true),
                  decoration: const InputDecoration(
                    hintText: 'Enter asset code (e.g. EQ-001)',
                    prefixIcon: Icon(Icons.tag),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: lookingUp ? null : () => _lookupCode(codeController.text, force: true),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                child: const Text('Lookup'),
              ),
            ],
          ),
        ),
        Expanded(
          child: MobileScanner(
            controller: scannerController,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_outlined, size: 48, color: AppTheme.textMuted),
                    const SizedBox(height: 12),
                    Text(
                      'Camera unavailable (${error.errorCode.name}). You can still enter the asset code above.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textMuted),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => scannerController.start(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry Camera'),
                    ),
                  ],
                ),
              ),
            ),
            onDetect: (capture) {
              final code = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
              if (code != null && code.isNotEmpty) {
                _lookupCode(code);
              }
            },
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.cardBorder)),
          ),
          child: item == null
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.qr_code_scanner, color: AppTheme.primaryGreen),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        statusMessage,
                        style: Theme.of(context).textTheme.titleSmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (item['name'] ?? '').toString(),
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '${item['asset_code']} • ${item['category']} • Condition: ${item['condition']}',
                                style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        StatusBadge(
                          status: isAvailable ? 'available' : (item['status'] ?? 'unknown').toString(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_isStaff)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await showVerifyConditionSheet(context, item);
                              if (ok == true) _lookupCode(item['asset_code'].toString(), force: true);
                            },
                            icon: const Icon(Icons.fact_check_outlined, size: 18),
                            label: const Text('Verify Condition'),
                          ),
                          if (issuableReservation != null)
                            FilledButton.icon(
                              onPressed: () async {
                                final ok = await showIssueSheet(context, issuableReservation!);
                                if (ok == true) _lookupCode(item['asset_code'].toString(), force: true);
                              },
                              icon: const Icon(Icons.outbox_outlined, size: 18),
                              label: const Text('Issue Equipment'),
                            )
                          else if (activeTransaction != null)
                            FilledButton.icon(
                              onPressed: () async {
                                final ok = await showReturnSheet(context, activeTransaction!);
                                if (ok == true) _lookupCode(item['asset_code'].toString(), force: true);
                              },
                              icon: const Icon(Icons.assignment_return_outlined, size: 18),
                              label: const Text('Process Return'),
                            )
                          else if (isAvailable)
                            FilledButton.icon(
                              onPressed: () async {
                                final ok = await showWalkInIssueSheet(context, item);
                                if (ok == true) _lookupCode(item['asset_code'].toString(), force: true);
                              },
                              icon: const Icon(Icons.outbox_outlined, size: 18),
                              label: const Text('Issue Walk-in'),
                            ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          if (widget.onTrackRequested != null) ...[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: widget.onTrackRequested,
                                child: const Text('Track Bookings'),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          if (isAvailable)
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  final reserved = await showReserveSheet(context, item);
                                  if (reserved == true && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Reservation submitted for ${item['name']}'),
                                      ),
                                    );
                                    _lookupCode(item['asset_code'].toString(), force: true);
                                  }
                                },
                                icon: const Icon(Icons.event_available, size: 18),
                                label: const Text('Reserve'),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

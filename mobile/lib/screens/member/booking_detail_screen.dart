import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class BookingDetailScreen extends ConsumerStatefulWidget {
  const BookingDetailScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen> {
  late Future<BookingDetail> _detailFuture;
  bool _isCancelling = false;

  @override
  void initState() {
    super.initState();
    _detailFuture = _load();
  }

  Future<BookingDetail> _load() {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      throw Exception('Missing access token');
    }
    return ref.read(backendRepositoryProvider).bookingDetail(token, widget.bookingId);
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _detailFuture = future);
    await future;
  }

  Future<void> _cancelBooking(BookingDetail detail) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _isCancelling = true);
    try {
      await ref.read(backendRepositoryProvider).cancelBooking(token, detail.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Booking cancelled.')),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() => _isCancelling = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<BookingDetail>(
        future: _detailFuture,
        builder: (context, snapshot) {
          final detail = snapshot.data;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                CenteredTitleBar(
                  title: 'Booking Details',
                  leading: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : snapshot.hasError
                      ? EmptyStateCard(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to load booking',
                          message: '${snapshot.error}',
                        )
                      : detail == null
                      ? const EmptyStateCard(
                          icon: Icons.inventory_2_outlined,
                          title: 'Booking not found',
                          message: 'The selected booking could not be loaded.',
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SurfaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    detail.referenceCode,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    detail.recipientName,
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 12),
                                  InfoPill(label: formatStatusLabel(detail.status)),
                                  const SizedBox(height: 16),
                                  _InfoLine(
                                    label: 'Pickup date',
                                    value: _formatDate(detail.pickupDate),
                                  ),
                                  _InfoLine(
                                    label: 'Delivery date',
                                    value: _formatDate(detail.deliveryDate),
                                  ),
                                  _InfoLine(
                                    label: 'Payment',
                                    value: detail.paymentStatus == null
                                        ? 'Not yet recorded'
                                        : formatStatusLabel(detail.paymentStatus!),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            SurfaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SectionHeader(title: 'Route Info'),
                                  const SizedBox(height: 12),
                                  _InfoLine(label: 'Pickup address', value: detail.pickupAddress),
                                  _InfoLine(
                                    label: 'Dropoff address',
                                    value: detail.dropoffAddress,
                                  ),
                                  _InfoLine(
                                    label: 'Item description',
                                    value: detail.itemDescription,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            SurfaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SectionHeader(title: 'Status History'),
                                  const SizedBox(height: 12),
                                  if (detail.history.isEmpty)
                                    const Text('No status history yet.')
                                  else
                                    ...detail.history.reversed.map(
                                      (entry) => Padding(
                                        padding: const EdgeInsets.only(bottom: 10),
                                        child: _HistoryRow(entry: entry),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (detail.pod != null) ...[
                              const SizedBox(height: 16),
                              SurfaceCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SectionHeader(title: 'Proof of Delivery'),
                                    const SizedBox(height: 12),
                                    _InfoLine(
                                      label: 'Captured at',
                                      value: _formatTimestamp(detail.pod!.capturedAt),
                                    ),
                                    _InfoLine(
                                      label: 'Payment status',
                                      value: formatStatusLabel(detail.pod!.paymentStatus),
                                    ),
                                    _InfoLine(
                                      label: 'Remarks',
                                      value: detail.pod!.remarks ?? 'No remarks',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (_canCancel(detail.status)) ...[
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _isCancelling ? null : () => _cancelBooking(detail),
                                child: Text(
                                  _isCancelling ? 'Cancelling...' : 'Cancel Booking',
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  bool _canCancel(String status) {
    return status == 'order_placed' || status == 'confirmed';
  }

  String _formatDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw;
    }
    return DateFormat('MMM d, yyyy').format(parsed.toLocal());
  }

  String _formatTimestamp(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw;
    }
    return DateFormat('MMM d, yyyy h:mm a').format(parsed.toLocal());
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final BookingHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final parsed = DateTime.tryParse(entry.createdAt);
    final createdAt = parsed == null
        ? entry.createdAt
        : DateFormat('MMM d, h:mm a').format(parsed.toLocal());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.fiber_manual_record, size: 10),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatStatusLabel(entry.toStatus),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(createdAt, style: Theme.of(context).textTheme.bodySmall),
              if (entry.remarks != null && entry.remarks!.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(entry.remarks!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/visit.dart';
import '../state/visit_controller.dart';
import 'log_visit_screen.dart';

class TodayVisitsScreen extends StatelessWidget {
  const TodayVisitsScreen({super.key, required this.controller});

  final VisitController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final visits = controller.todaysVisits;
        final isOnline = controller.isOnline;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Today's Visits"),
                Text(
                  _formatDateHeader(DateTime.now()),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _SignalChip(
                  isOnline: isOnline,
                  flakyMode: controller.flakyMode,
                  onTap: () => controller.setOnline(!isOnline),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Network simulation',
                onSelected: (value) {
                  if (value == 'toggle_flaky') {
                    controller.setFlakyMode(!controller.flakyMode);
                  } else if (value == 'fail_next') {
                    controller.failNextSync(1);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Next sync upload will fail once to test retry.',
                        ),
                      ),
                    );
                  }
                },
                itemBuilder: (context) => [
                  CheckedPopupMenuItem<String>(
                    value: 'toggle_flaky',
                    checked: controller.flakyMode,
                    child: const Text('Flaky signal (50% drop)'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'fail_next',
                    child: Text('Simulate next sync failure'),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              _NetworkStatusBanner(controller: controller),
              _SummaryStrip(
                total: visits.length,
                synced: controller.syncedTodayCount,
                queued: controller.pendingCount,
              ),
              Expanded(
                child: !controller.initialized
                    ? const Center(child: CircularProgressIndicator())
                    : visits.isEmpty
                    ? _EmptyVisitsState(isOnline: isOnline)
                    : RefreshIndicator(
                        onRefresh: () =>
                            controller.syncPending(ignoreBackoff: true),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: visits.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final visit = visits[index];
                            return _VisitCard(
                              key: ValueKey(visit.id),
                              visit: visit,
                              isOnline: isOnline,
                              onRetry: () => controller.retryVisit(visit.id),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LogVisitScreen(controller: controller),
                ),
              );
            },
            icon: const Icon(Icons.add_business_outlined),
            label: const Text('Log Visit'),
          ),
        );
      },
    );
  }

  static String _formatDateHeader(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final local = date.toLocal();
    return '${weekdays[local.weekday - 1]}, ${local.day} ${months[local.month - 1]} ${local.year}';
  }
}

class _SignalChip extends StatelessWidget {
  const _SignalChip({
    required this.isOnline,
    required this.flakyMode,
    required this.onTap,
  });

  final bool isOnline;
  final bool flakyMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = !isOnline
        ? Colors.red.shade100
        : (flakyMode ? Colors.amber.shade100 : Colors.green.shade100);
    final fgColor = !isOnline
        ? Colors.red.shade900
        : (flakyMode ? Colors.amber.shade900 : Colors.green.shade900);
    final label = !isOnline
        ? 'No Signal'
        : (flakyMode ? 'Flaky' : 'Online');
    final icon = !isOnline
        ? Icons.signal_cellular_off
        : (flakyMode ? Icons.signal_cellular_alt_2_bar : Icons.wifi);

    return ActionChip(
      avatar: Icon(icon, size: 16, color: fgColor),
      label: Text(
        label,
        style: TextStyle(color: fgColor, fontWeight: FontWeight.w600),
      ),
      backgroundColor: bgColor,
      side: BorderSide.none,
      onPressed: onTap,
      tooltip: 'Tap to toggle simulated network signal',
    );
  }
}

class _NetworkStatusBanner extends StatelessWidget {
  const _NetworkStatusBanner({required this.controller});

  final VisitController controller;

  @override
  Widget build(BuildContext context) {
    final pending = controller.pendingCount;
    final isOnline = controller.isOnline;

    if (!isOnline) {
      return Material(
        color: Colors.amber.shade100,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.cloud_off, color: Colors.amber.shade900, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  pending == 0
                      ? 'No signal — new visits are saved safely on your phone.'
                      : 'No signal — $pending visit${pending == 1 ? '' : 's'} saved locally, waiting to sync.',
                  style: TextStyle(
                    color: Colors.amber.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (pending > 0 || controller.isSyncing) {
      return Material(
        color: Colors.blue.shade50,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              if (controller.isSyncing)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(Icons.sync_problem, color: Colors.blue.shade800, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  controller.isSyncing
                      ? 'Syncing queued visits...'
                      : '$pending visit${pending == 1 ? '' : 's'} waiting to sync',
                  style: TextStyle(
                    color: Colors.blue.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!controller.isSyncing)
                TextButton(
                  onPressed: () =>
                      controller.syncPending(ignoreBackoff: true),
                  child: const Text('Sync Now'),
                ),
            ],
          ),
        ),
      );
    }

    if (controller.todaysVisits.isEmpty) {
      return const SizedBox.shrink();
    }

    return Material(
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.cloud_done, color: Colors.green.shade800, size: 18),
            const SizedBox(width: 8),
            Text(
              "All today's visits synced",
              style: TextStyle(
                color: Colors.green.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.total,
    required this.synced,
    required this.queued,
  });

  final int total;
  final int synced;
  final int queued;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          _SummaryTile(label: 'Today', value: '$total'),
          const SizedBox(width: 8),
          _SummaryTile(
            label: 'Synced',
            value: '$synced',
            accentColor: Colors.green.shade700,
          ),
          const SizedBox(width: 8),
          _SummaryTile(
            label: 'Pending',
            value: '$queued',
            accentColor: queued > 0 ? Colors.orange.shade800 : null,
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.45,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            const SizedBox(height: 2),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyVisitsState extends StatelessWidget {
  const _EmptyVisitsState({required this.isOnline});

  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.storefront_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'No shop visits logged today',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              isOnline
                  ? 'Tap "Log Visit" to record a shop visit.'
                  : 'You are offline — tap "Log Visit" anyway. Visits stay safe on your phone until signal returns.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitCard extends StatefulWidget {
  const _VisitCard({
    super.key,
    required this.visit,
    required this.isOnline,
    required this.onRetry,
  });

  final Visit visit;
  final bool isOnline;
  final VoidCallback onRetry;

  @override
  State<_VisitCard> createState() => _VisitCardState();
}

class _VisitCardState extends State<_VisitCard> {
  Uint8List? _photoBytes;
  String? _cachedBase64;

  @override
  void initState() {
    super.initState();
    _decodePhotoIfChanged();
  }

  @override
  void didUpdateWidget(covariant _VisitCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visit.photoBase64 != _cachedBase64) {
      _decodePhotoIfChanged();
    }
  }

  void _decodePhotoIfChanged() {
    final encoded = widget.visit.photoBase64;
    _cachedBase64 = encoded;
    if (encoded == null || encoded.isEmpty) {
      _photoBytes = null;
      return;
    }
    try {
      _photoBytes = base64Decode(encoded);
    } catch (_) {
      _photoBytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visit = widget.visit;
    final photoBytes = _photoBytes;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                        visit.shopName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatTime(visit.createdAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _SyncStatusBadge(visit: visit),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _OutcomeBadge(outcome: visit.outcome),
                      if (visit.note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(visit.note, style: theme.textTheme.bodyMedium),
                      ],
                    ],
                  ),
                ),
                if (photoBytes != null) ...[
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => _showPhotoPreview(context, photoBytes),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        photoBytes,
                        width: 72,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (visit.syncStatus == SyncStatus.failed) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 16,
                      color: Colors.red.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${visit.lastError ?? "Sync failed"} (attempt ${visit.retryCount})',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.red.shade900,
                        ),
                      ),
                    ),
                    if (widget.isOnline)
                      TextButton(
                        onPressed: widget.onRetry,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showPhotoPreview(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.visit.shopName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

class _OutcomeBadge extends StatelessWidget {
  const _OutcomeBadge({required this.outcome});

  final VisitOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (outcome) {
      VisitOutcome.orderPlaced => (Colors.green.shade50, Colors.green.shade900),
      VisitOutcome.noOrder => (Colors.grey.shade200, Colors.grey.shade800),
      VisitOutcome.shopClosed => (Colors.orange.shade50, Colors.orange.shade900),
      VisitOutcome.followUp => (Colors.indigo.shade50, Colors.indigo.shade900),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        outcome.label,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SyncStatusBadge extends StatelessWidget {
  const _SyncStatusBadge({required this.visit});

  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final (icon, label, bg, fg) = switch (visit.syncStatus) {
      SyncStatus.synced => (
        Icons.check_circle,
        'Synced',
        Colors.green.shade100,
        Colors.green.shade900,
      ),
      SyncStatus.syncing => (
        Icons.sync,
        'Syncing...',
        Colors.blue.shade100,
        Colors.blue.shade900,
      ),
      SyncStatus.pending => (
        Icons.schedule,
        'Pending',
        Colors.amber.shade100,
        Colors.amber.shade900,
      ),
      SyncStatus.failed => (
        Icons.warning_amber_rounded,
        'Retry #${visit.retryCount}',
        Colors.red.shade100,
        Colors.red.shade900,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

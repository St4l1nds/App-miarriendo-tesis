import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/offline_sync_service.dart';

class OfflineSyncBanner extends StatefulWidget {
  const OfflineSyncBanner({super.key});

  @override
  State<OfflineSyncBanner> createState() => _OfflineSyncBannerState();
}

class _OfflineSyncBannerState extends State<OfflineSyncBanner> {
  int? _dismissedSessionId;

  @override
  Widget build(BuildContext context) {
    return Consumer<OfflineSyncService>(
      builder: (context, syncService, _) {
        final sessionId = syncService.activeSyncSessionId;
        final shouldShow =
            syncService.shouldShowSyncIndicator &&
            sessionId > 0 &&
            _dismissedSessionId != sessionId;

        if (!shouldShow) return const SizedBox.shrink();

        final progress = syncService.visibleSyncProgress;

        return Padding(
          padding: const EdgeInsets.only(top: 8, right: 8),
          child: Align(
            alignment: Alignment.topRight,
            child: Dismissible(
              key: ValueKey('sync_indicator_$sessionId'),
              direction: DismissDirection.horizontal,
              onDismissed: (_) {
                setState(() => _dismissedSessionId = sessionId);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FBFF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFD9E6FB)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x12000000),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: SizedBox(
                            width: 28,
                            height: 16,
                            child: Stack(
                              children: [
                                Container(color: const Color(0xFFDCE8FB)),
                                AnimatedFractionallySizedBox(
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOut,
                                  widthFactor: progress.clamp(0.08, 1.0),
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF2E6BFF),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Flexible(
                          child: Text(
                            'Sinc',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF204470),
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/offline_sync_service.dart';
import '../../features/sync/screens/sync_status_screen.dart';

/// AppBar icon that shows connectivity/sync state and opens [SyncStatusScreen].
class SyncIconButton extends StatelessWidget {
  const SyncIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<OfflineSyncService>(
      builder: (context, sync, _) {
        final (icon, color) = _resolveIcon(sync);
        return Stack(
          children: [
            IconButton(
              icon: Icon(icon, color: color),
              tooltip: 'Estado de sincronización',
              onPressed: () => SyncStatusScreen.show(context),
            ),
            if (sync.hasConflicts)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  (IconData, Color) _resolveIcon(OfflineSyncService sync) {
    if (sync.isOffline) return (Icons.cloud_off_outlined, Colors.red);
    if (sync.hasPendingBatches || sync.isProcessingQueue) {
      return (Icons.cloud_upload_outlined, Colors.orange);
    }
    return (Icons.cloud_done_outlined, Colors.green);
  }
}


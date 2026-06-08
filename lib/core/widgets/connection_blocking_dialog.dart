import 'dart:async';

import 'package:flutter/material.dart';

import '../services/offline_sync_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class ConnectionStatusCoordinator extends StatefulWidget {
  const ConnectionStatusCoordinator({super.key});

  @override
  State<ConnectionStatusCoordinator> createState() =>
      _ConnectionStatusCoordinatorState();
}

class _ConnectionStatusCoordinatorState
    extends State<ConnectionStatusCoordinator> {
  final OfflineSyncService _syncService = OfflineSyncService.instance;

  bool _offlineDialogAcknowledged = false;
  bool _isDialogVisible = false;
  bool _isDialogQueued = false;

  @override
  void initState() {
    super.initState();
    _syncService.addListener(_handleConnectionStateChanged);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _handleConnectionStateChanged(),
    );
  }

  @override
  void dispose() {
    _syncService.removeListener(_handleConnectionStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  void _handleConnectionStateChanged() {
    if (!mounted || !_syncService.hasCompletedInitialConnectionCheck) return;

    if (_syncService.isOffline) {
      if (_offlineDialogAcknowledged || _isDialogVisible || _isDialogQueued) {
        return;
      }

      _isDialogQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _isDialogQueued = false;
        if (!mounted ||
            !_syncService.isOffline ||
            _offlineDialogAcknowledged ||
            _isDialogVisible) {
          return;
        }

        unawaited(_showOfflineDialog());
      });
      return;
    }

    _offlineDialogAcknowledged = false;
    _dismissDialogIfNeeded();
  }

  void _dismissDialogIfNeeded() {
    final navigatorState = appNavigatorKey.currentState;
    if (!_isDialogVisible ||
        navigatorState == null ||
        !navigatorState.canPop()) {
      return;
    }
    navigatorState.pop();
  }

  Future<void> _showOfflineDialog() async {
    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null) return;

    _isDialogVisible = true;

    try {
      await showDialog<void>(
        context: navigatorContext,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (dialogContext) {
          return PopScope(
            canPop: false,
            child: ConnectionBlockingDialog(
              onRetry: () => _syncService.refreshConnectionState(force: true),
              onContinueOffline: () {
                _offlineDialogAcknowledged = true;
                Navigator.of(dialogContext, rootNavigator: true).pop();
              },
            ),
          );
        },
      );
    } finally {
      _isDialogVisible = false;
    }
  }
}

class ConnectionBlockingDialog extends StatefulWidget {
  final Future<void> Function() onRetry;
  final VoidCallback onContinueOffline;

  const ConnectionBlockingDialog({
    super.key,
    required this.onRetry,
    required this.onContinueOffline,
  });

  @override
  State<ConnectionBlockingDialog> createState() =>
      _ConnectionBlockingDialogState();
}

class _ConnectionBlockingDialogState extends State<ConnectionBlockingDialog> {
  bool _isRetrying = false;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.wifi_off_rounded,
                color: Color(0xFFC77800),
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No hay internet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Puedes seguir usando la app sin internet. Los cambios se guardan localmente y se sincronizan automáticamente cuando vuelva la conexión.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.45,
                color: Color(0xFF5B6472),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isRetrying ? null : widget.onContinueOffline,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      side: const BorderSide(color: Color(0xFFD5DCE8)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Sin internet',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isRetrying ? null : _handleRetry,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isRetrying
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Reintentar',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleRetry() async {
    setState(() => _isRetrying = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) setState(() => _isRetrying = false);
    }
  }
}

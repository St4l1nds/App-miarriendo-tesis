import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'config/theme/app_theme.dart';
import 'core/services/offline_sync_service.dart';
import 'core/widgets/connection_blocking_dialog.dart';
import 'core/widgets/offline_sync_banner.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/auth_wrapper.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/register_screen.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es', null);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await OfflineSyncService.instance.initialize();
  runApp(const MiArriendoTesisApp());
}

class MiArriendoTesisApp extends StatelessWidget {
  const MiArriendoTesisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider.value(value: OfflineSyncService.instance),
      ],
      child: GestureDetector(
        onTap: () {
          final focus = FocusScope.of(context);
          if (!focus.hasPrimaryFocus && focus.focusedChild != null) {
            FocusManager.instance.primaryFocus?.unfocus();
          }
        },
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'MiArriendo Tesis',
          theme: AppTheme.lightTheme,
          builder: (context, child) {
            return Stack(
              children: [
                if (child != null) child,
                const ConnectionStatusCoordinator(),
                const SafeArea(child: OfflineSyncBanner()),
              ],
            );
          },
          routes: {
            '/login': (context) => const LoginScreen(),
            '/register': (context) => const RegisterScreen(),
          },
          home: const AuthWrapper(),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app_settings.dart';
import 'screens/home_screen.dart';
import 'provider/provider_home.dart';
import 'screens/login_screen.dart';
import 'session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  final session = Session();
  final settings = AppSettings();
  await settings.load();
  await session.load();
  runApp(DriverApp(session: session, settings: settings));
}

class DriverApp extends StatelessWidget {
  final Session session;
  final AppSettings settings;
  const DriverApp({super.key, required this.session, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (_, __) => MaterialApp(
        title: 'كابتن أبراج طيبة',
        debugShowCheckedModeBanner: false,
        theme: Brand.theme(Brightness.light),
        darkTheme: Brand.theme(Brightness.dark),
        themeMode: settings.mode,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(settings.textScale)),
          child: child!,
        ),
        home: ListenableBuilder(
          listenable: session,
          builder: (_, __) => !session.loggedIn
              ? LoginScreen(session: session)
              : session.isProvider
                  ? ProviderHome(session: session, settings: settings)
                  : HomeScreen(session: session, settings: settings),
        ),
      ),
    );
  }
}

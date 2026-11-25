import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/app_navigator.dart';
import 'core/app_theme.dart';
import 'core/error_reporter.dart';
import 'screens/login_screen.dart';
import 'screens/main_layout.dart';
import 'services/api_service.dart';
import 'services/notification_service.dart';
import 'services/version_check_service.dart';

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // iPhone: o app é só em pé. O Info.plist aceita horizontal apenas para a tela de
    // assinatura, que gira sozinha (ver widgets/assinatura_pad.dart).
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
    configurarCapturaGlobalDeErros();

    await Supabase.initialize(
      url: 'https://jebjtpmugcnpxxkdexyg.supabase.co',
      anonKey:
          'sb_publishable_uQRFJLXHwlO2WYBlmdaf0Q_F2Wd2-vb',
    );

    Object? erroFirebase;
    try {
      await Firebase.initializeApp();
    } catch (e, s) {
      erroFirebase = e;
      ErrorReporter.report(e, s, contexto: 'Falha ao inicializar Firebase');
    }

    // Qualquer falha ao restaurar a sessão (rede, servidor, permissão) cai na tela de login:
    // uma exceção aqui, antes do runApp(), deixaria o app em branco para sempre.
    var sessaoAtiva = false;
    try {
      sessaoAtiva = await ApiService()
          .restaurarSessao()
          .timeout(const Duration(seconds: 20), onTimeout: () => false);
    } catch (e, s) {
      ErrorReporter.report(e, s, contexto: 'Falha ao restaurar a sessão');
    }

    if (sessaoAtiva && !defaultTargetPlatform.name.contains('iOS')) {
      // Best-effort: falha aqui (ex: SERVICE_NOT_AVAILABLE do FCM em
      // aparelhos com Play Services instável/desatualizado) não pode
      // impedir o app de abrir — sem isso, a exceção sobe antes do
      // runApp() e a tela fica preta pra sempre.
      try {
        await NotificationService.init();
      } catch (e, s) {
        ErrorReporter.report(e, s, contexto: 'Falha ao inicializar notificações');
      }
    }

    runApp(GentePoleApp(sessaoAtiva: sessaoAtiva));
    if (erroFirebase != null) {
      // Antes do runApp não há tela para mostrar a faixa de erro; reexibe depois.
      Future.delayed(const Duration(seconds: 3), () {
        ErrorReporter.report(erroFirebase!, null,
            contexto: 'Firebase não iniciou');
      });
    }
    if (sessaoAtiva && defaultTargetPlatform == TargetPlatform.iOS) {
      // No iOS o pedido de permissao espera o usuario responder; por isso roda
      // depois do runApp e sem await, para nao travar a abertura do app.
      unawaited(NotificationService.init().catchError((Object e, StackTrace s) {
        ErrorReporter.report(e, s,
            contexto: 'Falha ao inicializar notificacoes (iOS)');
      }));
    }
    // Roda independente de login (pega quem ainda tá na tela de login) e
    // nunca trava o app se falhar (sem internet, config ausente etc).
    VersionCheckService.verificarNoInicio();
  }, (error, stack) {
    ErrorReporter.report(error, stack, contexto: 'Erro não tratado');
  });
}

class GentePoleApp extends StatelessWidget {
  final bool sessaoAtiva;
  const GentePoleApp({super.key, required this.sessaoAtiva});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Gente Pole',
      theme: AppTheme.theme,
      navigatorKey: AppNavigator.navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: sessaoAtiva ? const MainLayout() : const LoginScreen(),
    );
  }
}

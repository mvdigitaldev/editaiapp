import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Fecha o teclado sempre que a tela muda.
///
/// Sem isso, ao tocar em Gerar com o campo do pedido em foco, o teclado ia
/// junto para o processamento e o resultado; e ao voltar de uma tela, o Flutter
/// devolvia o foco ao campo e o teclado abria de novo sozinho.
/// Campos com `autofocus` na tela nova continuam funcionando: o autofocus roda
/// depois deste observer.
class KeyboardDismissObserver extends NavigatorObserver {
  void _hide() {
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _hide();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _hide();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // O foco volta para o campo da tela de baixo um quadro depois do pop.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }
}

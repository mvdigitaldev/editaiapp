import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// A página de pagamento do Asaas confirma a compra no texto ou no endereço.
bool checkoutLooksApproved(String? url, String? pageText) {
  final href = (url ?? '').toLowerCase();
  final text = (pageText ?? '').toLowerCase();
  const phrases = [
    'pagamento confirmado',
    'pagamento aprovado',
    'pagamento recebido',
    'pagamento realizado',
    'pagamento efetuado',
    'compra aprovada',
    'cobrança paga',
    'cobranca paga',
  ];
  for (final phrase in phrases) {
    if (text.contains(phrase)) return true;
  }
  const urlMarks = [
    '/success',
    'pagamento-confirmado',
    'payment-received',
    'status=confirmed',
    'status=received',
  ];
  for (final mark in urlMarks) {
    if (href.contains(mark)) return true;
  }
  return false;
}

class CheckoutWebViewPage extends ConsumerStatefulWidget {
  final String url;

  const CheckoutWebViewPage({
    super.key,
    required this.url,
  });

  @override
  ConsumerState<CheckoutWebViewPage> createState() =>
      _CheckoutWebViewPageState();
}

class _CheckoutWebViewPageState extends ConsumerState<CheckoutWebViewPage> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _purchaseApproved = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _isLoading = true;
            });
          },
          onPageFinished: (url) {
            if (!mounted) return;
            setState(() {
              _isLoading = false;
            });
            _refreshApproval(url);
          },
          onUrlChange: (change) {
            _refreshApproval(change.url);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _refreshApproval(String? url) async {
    if (_purchaseApproved) return;
    var pageText = '';
    try {
      final raw = await _controller.runJavaScriptReturningResult(
        '(document.body && document.body.innerText) || ""',
      );
      pageText = raw.toString();
      if (pageText.length >= 2 &&
          pageText.startsWith('"') &&
          pageText.endsWith('"')) {
        pageText = pageText.substring(1, pageText.length - 1);
      }
    } catch (_) {}
    if (!mounted || _purchaseApproved) return;
    if (!checkoutLooksApproved(url, pageText)) return;
    setState(() => _purchaseApproved = true);
  }

  void _onBack() {
    final signedIn = ref.read(authStateProvider).isAuthenticated;
    if (_purchaseApproved && !signedIn) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/login',
        (route) => route.isFirst,
      );
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final signedIn = ref.watch(authStateProvider).isAuthenticated;
    final leaveToLogin = _purchaseApproved && !signedIn;

    return PopScope(
      canPop: !leaveToLogin,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !leaveToLogin) return;
        _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const BackButtonIcon(),
            onPressed: _onBack,
          ),
          title: Text(
            'Checkout',
            style: AppTextStyles.headingSmall.copyWith(
              color: isDark ? AppColors.textLight : AppColors.textPrimary,
            ),
          ),
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_isLoading)
              const Center(
                child: CircularProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}

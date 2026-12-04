import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/navigation/shell_tab.dart';
import '../../../../core/providers/enable_plans_provider.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/app_update_gate.dart';
import 'home_page.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart';
import '../../../gallery/presentation/pages/gallery_page.dart';
import '../../../models/presentation/pages/models_page.dart';

class MainShellPage extends ConsumerStatefulWidget {
  final int initialIndex;

  const MainShellPage({
    super.key,
    this.initialIndex = AppBottomNav.indexEditor, // Editor como padrão
  });

  @override
  ConsumerState<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends ConsumerState<MainShellPage> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final plansOn = ref.watch(enablePlansProvider).valueOrNull == true;
    if (!plansOn && (_currentIndex == 0 || _currentIndex == 3)) {
      _currentIndex = AppBottomNav.indexEditor;
    }
    final requestedTab = ref.watch(shellTabIndexProvider);
    final tabAllowed = plansOn || (requestedTab != 0 && requestedTab != 3);
    if (requestedTab != null && tabAllowed) {
      _currentIndex = requestedTab;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(shellTabIndexProvider) == requestedTab) {
          ref.read(shellTabIndexProvider.notifier).state = null;
        }
      });
    }
    final pages = [
      const DashboardPage(),
      const GalleryPage(showBackButton: false, showBottomNav: false),
      const HomePage(),
      const ModelsPage(),
      authState.isAuthenticated ? const ProfilePage() : const LoginPage(),
    ];

    final navBar = AppBottomNav(
      currentIndex: _currentIndex,
      showPlanTabs: plansOn,
      onTap: (index) {
        setState(() {
          _currentIndex = index;
        });
      },
    );

    return AppUpdateGate(
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
        bottomNavigationBar: navBar,
      ),
    );
  }
}

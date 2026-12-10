import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:editaiapp/features/subscription/presentation/providers/credits_usage_provider.dart';
import '../../../../core/providers/enable_plans_provider.dart';
import '../../../editor/beauty_engine/di/beauty_engine_feature_flag_provider.dart';
import '../../../../core/utils/server_date_utils.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/theme_mode_provider.dart';
import '../../../../core/navigation/shell_tab.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart'
    as auth_providers;

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentBrightness = Theme.of(context).brightness;
    final isDark = currentBrightness == Brightness.dark;
    final themeToggleLabel = isDark ? 'Modo claro' : 'Modo escuro';
    final themeToggleSemanticLabel =
        isDark ? 'Ativar modo claro' : 'Ativar modo escuro';
    final authState = ref.watch(authStateProvider);
    final user = authState.user;
    final creditsUsageAsync = ref.watch(creditsUsageProvider);
    final enablePlansAsync = ref.watch(enablePlansProvider);
    final beautyEnabledAsync = ref.watch(beautyEngineEnabledProvider);

    String? renewalText;
    if (user != null &&
        user.subscriptionTier.toLowerCase() != 'free' &&
        user.subscriptionEndsAt != null) {
      final date = user.subscriptionEndsAt!;
      renewalText =
          'Renova em ${ServerDateUtils.formatForDisplay(date, pattern: 'd MMM')}';
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Perfil',
                style: AppTextStyles.headingMedium.copyWith(
                  color: isDark ? AppColors.textLight : AppColors.textPrimary,
                ),
              ),
            ),
            // Content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    // Profile Card
                    AppCard(
                      padding: const EdgeInsets.all(24),
                      child: Row(
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.primary.withOpacity(0.2),
                                width: 2,
                              ),
                              image: user?.avatarUrl != null
                                  ? DecorationImage(
                                      image: NetworkImage(user!.avatarUrl!),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: user?.avatarUrl == null
                                ? const Icon(Icons.person, size: 40)
                                : const SizedBox.shrink(),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        user?.displayName ?? 'Usuário',
                                        style:
                                            AppTextStyles.headingSmall.copyWith(
                                          color: isDark
                                              ? AppColors.textLight
                                              : AppColors.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            AppColors.primary.withOpacity(0.1),
                                        borderRadius:
                                            BorderRadius.circular(9999),
                                      ),
                                      child: Text(
                                        (user?.subscriptionTier ?? 'free')
                                            .toUpperCase(),
                                        style:
                                            AppTextStyles.labelSmall.copyWith(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  user?.email ?? '',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: isDark
                                        ? AppColors.textTertiary
                                        : AppColors.textSecondary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (enablePlansAsync.valueOrNull == true) ...[
                    const SizedBox(height: 16),
                    // Credits Usage
                    AppCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.bolt,
                                    color: AppColors.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Uso de Créditos',
                                    style: AppTextStyles.bodyMedium.copyWith(
                                      color: isDark
                                          ? AppColors.textLight
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              if (renewalText != null)
                                Text(
                                  renewalText,
                                  style: AppTextStyles.labelSmall.copyWith(
                                    color: isDark
                                        ? AppColors.textTertiary
                                        : AppColors.textSecondary,
                                  ),
                                )
                              else
                                const SizedBox.shrink(),
                            ],
                          ),
                          const SizedBox(height: 16),
                          creditsUsageAsync.when(
                            loading: () => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            error: (error, _) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Não foi possível carregar o uso de créditos.',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: isDark
                                      ? AppColors.textTertiary
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                            data: (usage) {
                              final balance = usage.balance;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Créditos de IA',
                                        style: AppTextStyles.bodySmall.copyWith(
                                          color: isDark
                                              ? AppColors.textLight
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '$balance',
                                        style:
                                            AppTextStyles.headingSmall.copyWith(
                                          color: isDark
                                              ? AppColors.textLight
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    balance > 0
                                        ? 'Você tem $balance créditos disponíveis.'
                                        : 'Recarregue créditos para usar as ferramentas de IA.',
                                    style: AppTextStyles.bodySmall.copyWith(
                                      color: isDark
                                          ? AppColors.textTertiary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          enablePlansAsync.when(
                            loading: () => const SizedBox.shrink(),
                            error: (_, __) => const SizedBox.shrink(),
                            data: (enabled) => enabled
                                ? SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton(
                                      onPressed: () {
                                        Navigator.of(context)
                                            .pushNamed('/credits-shop');
                                      },
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 12),
                                      ),
                                      child: Text(
                                        'Recarregar Créditos',
                                        style:
                                            AppTextStyles.labelMedium.copyWith(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    ],
                    const SizedBox(height: 24),
                    // Account Section
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'CONTA',
                          style: AppTextStyles.overline.copyWith(
                            color: isDark
                                ? AppColors.textTertiary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          if (enablePlansAsync.valueOrNull == true) ...[
                            _ProfileOption(
                              icon: Icons.workspace_premium,
                              label: 'Meu plano',
                              onTap: () {
                                Navigator.of(context)
                                    .pushNamed('/subscription');
                              },
                            ),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? AppColors.borderDark
                                  : AppColors.border,
                            ),
                          ],
                          _ProfileOption(
                            icon: Icons.person,
                            label: 'Meus Dados',
                            onTap: () {
                              Navigator.of(context).pushNamed('/user-data');
                            },
                          ),
                          Divider(
                            height: 1,
                            color: isDark
                                ? AppColors.borderDark
                                : AppColors.border,
                          ),
                          Semantics(
                            button: true,
                            label: themeToggleSemanticLabel,
                            hint: 'Toque para alternar o tema do aplicativo',
                            child: _ProfileOption(
                              icon: isDark
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined,
                              label: themeToggleLabel,
                              showChevron: false,
                              onTap: () {
                                ref
                                    .read(themeModeProvider.notifier)
                                    .toggleByCurrentBrightness(
                                        currentBrightness);
                              },
                            ),
                          ),
                          if (enablePlansAsync.valueOrNull == true) ...[
                            Divider(
                              height: 1,
                              color: isDark
                                  ? AppColors.borderDark
                                  : AppColors.border,
                            ),
                            _ProfileOption(
                              icon: Icons.receipt_long,
                              label: 'Histórico de Pagamentos',
                              onTap: () {
                                Navigator.of(context)
                                    .pushNamed('/payment-history');
                              },
                            ),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? AppColors.borderDark
                                  : AppColors.border,
                            ),
                          _ProfileOption(
                            icon: Icons.card_giftcard,
                            label: 'Indique e Ganhe',
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'NOVO',
                                style: AppTextStyles.labelSmall.copyWith(
                                  color: AppColors.textLight,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 8,
                                ),
                              ),
                            ),
                            onTap: () {
                              Navigator.of(context).pushNamed('/affiliate');
                            },
                          ),
                          ],
                        ],
                      ),
                    ),
                    if (enablePlansAsync.valueOrNull == true) ...[
                    const SizedBox(height: 24),
                    // Promotional Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundDark,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ganhe créditos grátis',
                            style: AppTextStyles.headingSmall.copyWith(
                              color: AppColors.textLight,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Convide amigos para o Editai e ambos ganham créditos ao realizar a primeira edição.',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textLight.withOpacity(0.7),
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.of(context).pushNamed('/affiliate');
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            ),
                            child: Text(
                              'Copiar link de convite',
                              style: AppTextStyles.labelMedium.copyWith(
                                color: AppColors.textLight,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ],
                    const SizedBox(height: 24),
                    beautyEnabledAsync.when(
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (enabled) {
                        if (!enabled) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 4, bottom: 8),
                                child: Text(
                                  'RETOQUE & FILTROS',
                                  style: AppTextStyles.overline.copyWith(
                                    color: isDark
                                        ? AppColors.textTertiary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                            AppCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  _ProfileOption(
                                    icon: Icons.auto_fix_high,
                                    label: 'Retoque beauty',
                                    onTap: () {
                                      Navigator.of(context)
                                          .pushNamed('/beauty-editor');
                                    },
                                  ),
                                  _ProfileOption(
                                    icon: Icons.tune,
                                    label: 'Criar filtro custom',
                                    onTap: () {
                                      Navigator.of(context).pushNamed(
                                        '/beauty-preset-creator',
                                      );
                                    },
                                  ),
                                  _ProfileOption(
                                    icon: Icons.storefront_outlined,
                                    label: 'Marketplace de filtros',
                                    onTap: () {
                                      Navigator.of(context).pushNamed(
                                        '/beauty-preset-marketplace',
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],
                        );
                      },
                    ),
                    // Support Section
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'SUPORTE',
                          style: AppTextStyles.overline.copyWith(
                            color: isDark
                                ? AppColors.textTertiary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _ProfileOption(
                            icon: Icons.help_outline,
                            label: 'Central de Ajuda',
                            onTap: () {
                              Navigator.of(context).pushNamed('/help-center');
                            },
                          ),
                          if (user?.isAdmin ?? false) ...[
                            Divider(
                              height: 1,
                              color: isDark
                                  ? AppColors.borderDark
                                  : AppColors.border,
                            ),
                            _ProfileOption(
                              icon: Icons.support_agent,
                              label: 'Chamados',
                              onTap: () {
                                Navigator.of(context)
                                    .pushNamed('/admin/support-tickets');
                              },
                            ),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? AppColors.borderDark
                                  : AppColors.border,
                            ),
                            _ProfileOption(
                              icon: Icons.insights_outlined,
                              label: 'Uso',
                              onTap: () {
                                Navigator.of(context).pushNamed('/admin/usage');
                              },
                            ),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? AppColors.borderDark
                                  : AppColors.border,
                            ),
                            _ProfileOption(
                              icon: Icons.auto_fix_high_rounded,
                              label: 'Filtros da câmera',
                              onTap: () {
                                Navigator.of(context)
                                    .pushNamed('/admin/camera-filters');
                              },
                            ),
                          ],
                          Divider(
                            height: 1,
                            color: isDark
                                ? AppColors.borderDark
                                : AppColors.border,
                          ),
                          _ProfileOption(
                            icon: Icons.shield_outlined,
                            label: 'Política de Privacidade',
                            onTap: () {
                              Navigator.of(context).pushNamed(
                                '/legal-document',
                                arguments: 'privacy-policy',
                              );
                            },
                          ),
                          Divider(
                            height: 1,
                            color: isDark
                                ? AppColors.borderDark
                                : AppColors.border,
                          ),
                          _ProfileOption(
                            icon: Icons.gavel,
                            label: 'Termos de Uso',
                            onTap: () {
                              Navigator.of(context).pushNamed(
                                '/legal-document',
                                arguments: 'terms-of-use',
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Logout Button
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: () async {
                          final shouldLogout = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) {
                                  return AlertDialog(
                                    title: const Text('Sair da conta'),
                                    content: const Text(
                                      'Tem certeza que deseja sair da sua conta?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dialogContext)
                                                .pop(false),
                                        child: const Text('Cancelar'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dialogContext)
                                                .pop(true),
                                        child: const Text('Sair'),
                                      ),
                                    ],
                                  );
                                },
                              ) ??
                              false;

                          if (!shouldLogout) return;

                          final signOut =
                              ref.read(auth_providers.signOutProvider);
                          final result = await signOut();
                          result.fold(
                            (failure) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Erro ao sair'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            },
                            (_) {
                              ref.read(shellTabIndexProvider.notifier).state =
                                  AppBottomNav.indexEditor;
                              ref
                                  .read(authStateProvider.notifier)
                                  .setUser(null);
                              if (context.mounted) {
                                Navigator.of(context).popUntil(
                                  (route) => route.isFirst,
                                );
                              }
                            },
                          );
                        },
                        icon: const Icon(Icons.logout, color: Colors.red),
                        label: Text(
                          'Sair da conta',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // App Version
                    Text(
                      'Editai Mobile v${AppConfig.appVersion} (Build 4482)',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: isDark
                            ? AppColors.textTertiary
                            : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback onTap;

  const _ProfileOption({
    required this.icon,
    required this.label,
    this.trailing,
    this.showChevron = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              icon,
              color: AppColors.primary,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: isDark ? AppColors.textLight : AppColors.textPrimary,
                  fontWeight: label == 'Indique e Ganhe'
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
            ),
            if (trailing != null)
              trailing!
            else if (!showChevron)
              const SizedBox.shrink()
            else
              Icon(
                Icons.chevron_right,
                color:
                    isDark ? AppColors.textTertiary : AppColors.textSecondary,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

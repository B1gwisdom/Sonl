import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/theme/app_theme.dart';
import 'package:sonl/core/theme/colors.dart';
import 'package:sonl/core/theme/decorations.dart';

void main() {
  test('浅色主题暴露统一令牌', () {
    final theme = AppTheme.light();
    final tokens = theme.extension<AppTokens>();

    expect(tokens, isNotNull);
    expect(tokens!.cardRadius, AppRadii.lg);
    expect(tokens.buttonRadius, AppRadii.lg);
    expect(tokens.pagePadding, AppSpacing.page);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.primary, AppColors.primary);
  });

  test('深色主题令牌与浅色可区分', () {
    final tokens = AppTheme.dark().extension<AppTokens>()!;

    expect(tokens.background, AppColors.darkBackground);
    expect(tokens.card, AppColors.darkSurface);
    expect(tokens.textPrimary, AppColors.darkTextPrimary);
  });
}

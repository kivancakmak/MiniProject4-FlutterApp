import 'package:flutter/material.dart';

/// RoboMunch sicak turuncu/kahve paleti. PDF tasarimina sadik kalmak icin
/// tum renkler tek yerde toplandi.
class AppColors {
  AppColors._();

  // Arka plan gradyan: ustte koyu kahve -> altta sicak turuncu/ten.
  static const Color bgTop = Color(0xFF2A1810);
  static const Color bgMid = Color(0xFF6E4326);
  static const Color bgBottom = Color(0xFFC9824A);

  // Vurgu turuncusu (basliklar, ikonlar, kenarliklar).
  static const Color accent = Color(0xFFE8923A);
  static const Color accentSoft = Color(0xFFF0A85B);

  // Kutu/girdi alanlari icin koyu kahve (hafif saydam his).
  static const Color panel = Color(0xFF3A2317);
  static const Color panelBorder = Color(0xFF7A4B2B);

  // Sohbet baloncuklari.
  static const Color youBubble = Color(0xFF4A2E1C);
  static const Color munchBubble = Color(0xFF5C3A22);
}

/// Uygulama genelinde kullanilan arka plan gradyani.
const LinearGradient kBackgroundGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [AppColors.bgTop, AppColors.bgMid, AppColors.bgBottom],
  stops: [0.0, 0.55, 1.0],
);

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bgTop,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.accent,
        secondary: AppColors.accentSoft,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      ),
    );
  }
}

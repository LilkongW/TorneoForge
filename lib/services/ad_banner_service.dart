/// Represents a discrete promotional/sponsor slot shown at app launch.
class AdBannerItem {
  final String id;
  final String badge;
  final String title;
  final String subtitle;
  final String contactEmail;

  const AdBannerItem({
    required this.id,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.contactEmail,
  });
}

/// Modular ad/sponsor manager so local placeholders can later be replaced by
/// remote sponsors or an ad-free Pro entitlement without touching UI code.
class AdBannerService {
  static bool _shownThisSession = false;

  static const Duration defaultDisplayDuration = Duration(seconds: 5);

  static const AdBannerItem defaultPlaceholder = AdBannerItem(
    id: 'rent_this_ad_slot',
    badge: 'ESPACIO',
    title: 'Alquila este anuncio',
    subtitle: 'Publicidad discreta para clubes, ligas o marcas locales',
    contactEmail: 'victoromand@gmail.com',
  );

  /// Returns the startup banner once per app session (or always if [force] is true).
  static AdBannerItem? takeStartupBanner({bool force = false}) {
    if (!force && _shownThisSession) return null;
    _shownThisSession = true;
    return defaultPlaceholder;
  }

  /// Exposed for testing so session state can be reset between tests.
  static void resetSessionForTest() {
    _shownThisSession = false;
  }
}

import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_cloud_sync_service.dart';

/// Represents a discrete promotional/sponsor slot shown at app launch.
class AdBannerItem {
  final String id;
  final String badge;
  final String title;
  final String subtitle;
  final String contactEmail;
  final String? targetUrl;

  const AdBannerItem({
    required this.id,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.contactEmail,
    this.targetUrl,
  });

  factory AdBannerItem.fromJson(Map<String, dynamic> json) {
    final rawTarget =
        (json['target_url'] ?? json['targetUrl']) as String?;
    final cleanTarget = rawTarget?.trim();
    return AdBannerItem(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'remote_sponsor',
      badge: ((json['badge'] as String?)?.trim().isNotEmpty == true)
          ? (json['badge'] as String).trim()
          : 'PATROCINADO',
      title: (json['title'] as String? ?? '').trim(),
      subtitle: (json['subtitle'] as String? ?? '').trim(),
      contactEmail:
          ((json['contact_email'] ?? json['contactEmail']) as String?)
                      ?.trim()
                      .isNotEmpty ==
                  true
              ? ((json['contact_email'] ?? json['contactEmail']) as String)
                  .trim()
              : 'victoromand@gmail.com',
      targetUrl: (cleanTarget != null && cleanTarget.isNotEmpty)
          ? cleanTarget
          : null,
    );
  }
}

/// Modular ad/sponsor manager backed optionally by Supabase `sponsored_banners`.
/// Falls back cleanly to [defaultPlaceholder] when offline or when no remote
/// sponsors are active.
class AdBannerService {
  static bool _shownThisSession = false;
  static AdBannerItem? _cachedRemoteBanner;
  static Future<AdBannerItem?> Function()? remoteFetcherOverride;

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
    return _cachedRemoteBanner ?? defaultPlaceholder;
  }

  /// Queries Supabase for active remote sponsor banners without throwing if offline.
  static Future<AdBannerItem?> fetchRemoteBanner() async {
    try {
      if (remoteFetcherOverride != null) {
        final item = await remoteFetcherOverride!();
        if (item != null && item.title.isNotEmpty) {
          _cachedRemoteBanner = item;
        }
        return item;
      }

      if (!const SupabaseCloudSyncService().isAvailable) {
        return null;
      }

      final rows = await Supabase.instance.client
          .from('sponsored_banners')
          .select('id, badge, title, subtitle, contact_email, target_url, priority')
          .eq('is_active', true)
          .order('priority', ascending: false)
          .order('updated_at', ascending: false)
          .limit(5);

      if (rows.isEmpty) {
        _cachedRemoteBanner = null;
        return null;
      }

      final parsed = rows
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      final topPriority = parsed.first['priority'] as int? ?? 0;
      final topCandidates = parsed
          .where((r) => (r['priority'] as int? ?? 0) == topPriority)
          .toList();
      final chosen = topCandidates.length == 1
          ? topCandidates.first
          : topCandidates[Random().nextInt(topCandidates.length)];

      final item = AdBannerItem.fromJson(chosen);
      if (item.title.isEmpty) return null;
      _cachedRemoteBanner = item;
      return item;
    } catch (_) {
      return null;
    }
  }

  /// Exposed for testing so session & cache state can be reset between tests.
  static void resetSessionForTest({bool clearCache = true}) {
    _shownThisSession = false;
    if (clearCache) {
      _cachedRemoteBanner = null;
      remoteFetcherOverride = null;
    }
  }
}

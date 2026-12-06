import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/ad_banner_service.dart';

/// Non-intrusive bottom slider banner that smoothly enters from below,
/// stays visible for [duration] (default 5 seconds) without blocking app usage,
/// and slides back out automatically (or immediately when dismissed).
class DiscreteAdSlider extends StatefulWidget {
  final AdBannerItem item;
  final Duration duration;
  final VoidCallback onDismissed;

  const DiscreteAdSlider({
    super.key,
    required this.item,
    this.duration = AdBannerService.defaultDisplayDuration,
    required this.onDismissed,
  });

  @override
  State<DiscreteAdSlider> createState() => DiscreteAdSliderState();
}

class DiscreteAdSliderState extends State<DiscreteAdSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  Timer? _autoHideTimer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 280),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _controller.forward();
    _autoHideTimer = Timer(widget.duration, dismiss);
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> dismiss() async {
    if (_closing || !mounted) return;
    _closing = true;
    _autoHideTimer?.cancel();
    await _controller.reverse();
    if (mounted) widget.onDismissed();
  }

  Future<void> _showSponsorInfo() async {
    _autoHideTimer?.cancel();
    final targetUrl = widget.item.targetUrl;
    final hasTargetUrl = targetUrl != null && targetUrl.isNotEmpty;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.item.title),
        content: Text(
          hasTargetUrl
              ? '${widget.item.subtitle}.\n\nSitio: $targetUrl\nContacto: ${widget.item.contactEmail}'
              : '${widget.item.subtitle}.\n\nSi deseas anunciar tu torneo, cancha o marca aquí, escribe a:\n${widget.item.contactEmail}',
        ),
        actions: [
          if (hasTargetUrl)
            TextButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(targetUrl);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Visitar enlace'),
            )
          else
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: widget.item.contactEmail));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Correo ${widget.item.contactEmail} copiado'),
                  ),
                );
              },
              child: const Text('Copiar correo'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
    if (mounted) {
      await dismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final l10n = AppLocalizations.of(context);
    final useDefaultStrings = widget.item.id == AdBannerService.defaultPlaceholder.id;
    final badgeText = useDefaultStrings ? l10n.adBadge : widget.item.badge;
    final titleText = useDefaultStrings ? l10n.adRentTitle : widget.item.title;
    final subtitleText =
        useDefaultStrings ? l10n.adRentSubtitle : widget.item.subtitle;

    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _showSponsorInfo,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.cardTheme.color ?? theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: accent.withValues(alpha: 0.45),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.adCloseTooltip,
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: dismiss,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'banner_cache.dart';
import 'platform_services.dart';

/// Routes lease cached banners; native views belong only to the current route.
class AppBanner extends StatefulWidget {
  const AppBanner({super.key, required this.services, required this.placement})
    : enabled = true;

  const AppBanner.ai({super.key, required this.services, this.enabled = true})
    : placement = 'ai_review';

  final PlatformServices services;
  final String placement;
  final bool enabled;

  @override
  State<AppBanner> createState() => _AppBannerState();
}

class _AppBannerState extends State<AppBanner> {
  static const _aiContentGap = 32.0;
  final _owner = Object();
  CachedBanner? _entry;
  BannerAd? _viewAd;
  BannerCache? _cache;
  bool _routeActive = false;
  int _width = 0;
  bool _syncScheduled = false;

  bool get _isAi => widget.placement == 'ai_review';
  bool get _hasRoom => _isAi ? _width >= AdSize.banner.width : _width > 0;

  @override
  void initState() {
    super.initState();
    widget.services.addListener(_changed);
    widget.services.bannerCache.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeActive =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        (!_isAi || MediaQuery.viewInsetsOf(context).bottom == 0);
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant AppBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.services != widget.services) {
      oldWidget.services.removeListener(_changed);
      oldWidget.services.bannerCache.removeListener(_changed);
      widget.services.addListener(_changed);
      widget.services.bannerCache.addListener(_changed);
      _release();
    }
    _scheduleSync();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _scheduleSync();
  }

  bool get _canDisplay =>
      _routeActive &&
      widget.enabled &&
      _hasRoom &&
      widget.services.supportsBannerPlacement(widget.placement) &&
      widget.services.adsInitialized &&
      !widget.services.adsRemoved &&
      widget.placement != 'none';

  String get _key =>
      '${PlatformServices.bannerUnitFor(widget.placement, production: true)}:'
      '${_isAi ? 'ai:320:nonpersonalized' : 'adaptive:$_width'}';

  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;
      final cache = widget.services.bannerCache;
      if (widget.services.adsRemoved) cache.clear();
      if (!_canDisplay || _entry?.key != _key || _entry?.dead == true) {
        _release();
      }
      if (_canDisplay && _entry == null) {
        final entry = cache.acquire(
          key: _key,
          placement: widget.placement,
          adUnitId: PlatformServices.bannerUnitFor(widget.placement),
          width: _isAi ? AdSize.banner.width : _width,
          ai: _isAi,
          owner: _owner,
        );
        if (entry != null) {
          _cache = cache;
          _entry = entry;
          setState(() {});
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _release() {
    final entry = _entry;
    if (entry != null) _cache?.release(entry, _owner);
    _entry = null;
    _cache = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!_routeActive ||
        !widget.services.supportsBannerPlacement(widget.placement) ||
        widget.services.adsRemoved ||
        widget.placement == 'none' ||
        (!_isAi && (!widget.enabled || !widget.services.adsInitialized))) {
      _viewAd = null;
      return const SizedBox.shrink();
    }
    return SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth.floor()
              : 0;
          if (_width != width) {
            _width = width;
            _scheduleSync();
          }
          if (!_hasRoom || (!_isAi && !_canDisplay)) {
            _viewAd = null;
            return const SizedBox.shrink();
          }
          final entry = _entry;
          final ad = entry?.ad;
          final ready =
              _canDisplay &&
              entry != null &&
              !entry.dead &&
              entry.key == _key &&
              entry.owner == _owner &&
              entry.loaded &&
              ad != null &&
              (!ad.isMounted || identical(_viewAd, ad));
          _viewAd = ready ? ad : null;
          final view = ready ? _adView(ad) : null;
          if (_isAi) {
            return _bottomArea(
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: _aiContentGap),
                  SizedBox(
                    height: AdSize.banner.height.toDouble(),
                    child: Center(child: view),
                  ),
                ],
              ),
            );
          }
          if (view == null) return const SizedBox.shrink();
          return _bottomArea(
            SizedBox(
              width: double.infinity,
              height: ad!.size.height.toDouble(),
              child: Center(child: view),
            ),
          );
        },
      ),
    );
  }

  Widget _adView(BannerAd ad) => SizedBox(
    width: ad.size.width.toDouble(),
    height: ad.size.height.toDouble(),
    child: AdWidget(key: ObjectKey(ad), ad: ad),
  );

  Widget _bottomArea(Widget child) =>
      SafeArea(top: false, left: false, right: false, child: child);

  @override
  void dispose() {
    widget.services.removeListener(_changed);
    widget.services.bannerCache.removeListener(_changed);
    _release();
    super.dispose();
  }
}

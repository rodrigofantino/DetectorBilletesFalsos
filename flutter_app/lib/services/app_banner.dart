import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'platform_services.dart';

/// Bottom banner reserves space only after loading. Each route owns its banner,
/// so popping a route restores the previous placement without covering content.
class AppBanner extends StatefulWidget {
  const AppBanner({super.key, required this.services, required this.placement});
  final PlatformServices services;
  final String placement;

  @override
  State<AppBanner> createState() => _AppBannerState();
}

class _AppBannerState extends State<AppBanner> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _loading = false;
  bool _routeActive = false;
  int _width = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.services.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final width = MediaQuery.sizeOf(context).width.floor();
    // Navigator keeps covered routes mounted. Its TickerMode marks which route
    // is actually visible; hidden routes must not retain or request native ads.
    final active = TickerMode.valuesOf(context).enabled;
    if (width != _width || active != _routeActive) {
      _width = width;
      _routeActive = active;
      _discard();
    }
    _changed();
  }

  @override
  void didUpdateWidget(covariant AppBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.services != widget.services) {
      oldWidget.services.removeListener(_changed);
      widget.services.addListener(_changed);
      _discard();
    }
    if (oldWidget.placement != widget.placement) {
      _discard();
    }
    _changed();
  }

  void _changed() {
    if (!mounted) return;
    final services = widget.services;
    if (!_routeActive || services.adsRemoved || widget.placement == 'none') {
      setState(_discard);
      return;
    }
    if (!services.isAndroid ||
        !services.adsInitialized ||
        _ad != null ||
        _loading ||
        _width <= 0) {
      return;
    }
    _loadAdaptive();
  }

  Future<void> _loadAdaptive() async {
    _loading = true;
    final generation = _generation;
    AdSize size;
    try {
      size =
          await AdSize.getLargeAnchoredAdaptiveBannerAdSize(_width) ??
          AdSize.banner;
    } catch (_) {
      size = AdSize.banner;
    }
    if (!mounted ||
        !_routeActive ||
        generation != _generation ||
        widget.services.adsRemoved) {
      return;
    }
    final ad = BannerAd(
      adUnitId: PlatformServices.bannerUnitFor(widget.placement),
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted &&
              _routeActive &&
              generation == _generation &&
              _ad != null) {
            setState(() {
              _loaded = true;
              _loading = false;
            });
          }
        },
        onAdFailedToLoad: (failed, _) {
          failed.dispose();
          if (mounted && generation == _generation) {
            setState(() {
              _ad = null;
              _loaded = false;
              _loading = false;
            });
          }
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  void _discard() {
    _generation++;
    _ad?.dispose();
    _ad = null;
    _loaded = false;
    _loading = false;
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_routeActive || !_loaded || ad == null || widget.services.adsRemoved) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      top: false,
      child: SizedBox(
        width: double.infinity,
        height: ad.size.height.toDouble(),
        child: Center(
          child: SizedBox(
            width: ad.size.width.toDouble(),
            height: ad.size.height.toDouble(),
            child: AdWidget(ad: ad),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    widget.services.removeListener(_changed);
    _discard();
    super.dispose();
  }
}

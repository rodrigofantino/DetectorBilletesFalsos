import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// A bounded, session-only cache. A banner has at most one mounted owner.
class BannerCache extends ChangeNotifier {
  void _observeLifecycle() {
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        for (final entry in _entries.values) {
          if (_foreground && entry.owner != null) {
            _load(entry);
          } else {
            entry.retry?.cancel();
          }
        }
      },
    );
  }

  static const maxInactive = 4;
  static const retention = Duration(minutes: 10);
  final _entries = <String, CachedBanner>{};
  bool _disposed = false;
  bool _foreground = true;
  AppLifecycleListener? _lifecycle;

  CachedBanner? acquire({
    required String key,
    required String placement,
    required String adUnitId,
    required int width,
    required bool ai,
    required Object owner,
  }) {
    if (_disposed) return null;
    _observeLifecycle();
    final entry = _entries.putIfAbsent(
      key,
      () => CachedBanner(key, placement, adUnitId, width, ai),
    );
    if (entry.releasing || (entry.owner != null && entry.owner != owner)) {
      return null;
    }
    if (entry.ad?.isMounted ?? false) return null;
    entry.expiry?.cancel();
    entry.owner = owner;
    entry.releasing = false;
    entry.idleSince = null;
    _load(entry);
    return entry;
  }

  Future<void> _load(CachedBanner entry) async {
    if (entry.dead || _disposed || !_foreground) return;
    if (entry.failed) {
      _scheduleRetry(entry);
      return;
    }
    if (entry.loading || entry.ad != null) return;
    entry.loading = true;
    var size = AdSize.banner;
    if (!entry.ai) {
      try {
        size =
            await AdSize.getLargeAnchoredAdaptiveBannerAdSize(entry.width) ??
            size;
      } catch (_) {
        // Keep the established standard-size fallback.
      }
    }
    if (entry.dead || _disposed) return;
    entry.loading = false;
    // Sizing alone is not a reason to request an ad after leaving the route.
    if (entry.owner == null || entry.releasing || !_foreground) return;
    if (size.width > entry.width) {
      // A fallback 320dp banner cannot fit a narrower native view.
      entry.failed = true;
      entry.failures = 3;
      return;
    }
    final ad = BannerAd(
      adUnitId: entry.adUnitId,
      size: size,
      request: entry.ai
          ? const AdRequest(nonPersonalizedAds: true)
          : const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (entry.dead || _disposed) return;
          entry.loaded = true;
          entry.loading = false;
          entry.failures = 0;
          if (kDebugMode) debugPrint('Banner ${entry.placement}: loaded');
          notifyListeners();
        },
        onAdImpression: (_) {
          if (kDebugMode) debugPrint('Banner ${entry.placement}: impression');
        },
        onAdFailedToLoad: (_, error) {
          if (entry.dead || _disposed) return;
          if (entry.loaded) {
            if (kDebugMode) {
              debugPrint(
                'Banner ${entry.placement}: refresh failed ${error.domain}/${error.code}',
              );
            }
            return;
          }
          entry.failed = true;
          entry.failures++;
          entry.retryAt = DateTime.now().add(
            Duration(
              seconds: entry.failures == 1
                  ? 30
                  : entry.failures == 2
                  ? 60
                  : 120,
            ),
          );
          entry.loading = false;
          if (kDebugMode) {
            debugPrint(
              'Banner ${entry.placement}: load failed ${error.domain}/${error.code}',
            );
          }
          _disposeAd(entry);
          _scheduleRetry(entry);
          notifyListeners();
        },
      ),
    );
    entry.ad = ad;
    entry.loading = true;
    if (kDebugMode) debugPrint('Banner ${entry.placement}: requesting');
    unawaited(
      ad.load().catchError((Object error) {
        if (entry.dead || _disposed) return;
        entry.failed = true;
        entry.failures++;
        entry.retryAt = DateTime.now().add(
          Duration(
            seconds: entry.failures == 1
                ? 30
                : entry.failures == 2
                ? 60
                : 120,
          ),
        );
        entry.loading = false;
        if (kDebugMode) debugPrint('Banner ${entry.placement}: request failed');
        _disposeAd(entry);
        _scheduleRetry(entry);
        notifyListeners();
      }),
    );
  }

  void _scheduleRetry(CachedBanner entry) {
    if (entry.dead ||
        _disposed ||
        !_foreground ||
        entry.owner == null ||
        entry.releasing ||
        entry.retryAt == null ||
        (entry.retry?.isActive ?? false)) {
      return;
    }
    final delay = entry.retryAt!.difference(DateTime.now());
    entry.retry = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (entry.dead ||
          _disposed ||
          !_foreground ||
          entry.owner == null ||
          entry.releasing) {
        return;
      }
      entry.failed = false;
      _load(entry);
    });
  }

  /// Release only after Flutter has removed the old AdWidget from its tree.
  void release(CachedBanner entry, Object owner) {
    if (entry.owner != owner) return;
    entry.releasing = true;
    entry.retry?.cancel();
    _afterUnmount(entry, () {
      if (entry.owner != owner) return;
      entry.owner = null;
      entry.releasing = false;
      entry.retry?.cancel();
      if (entry.dead || _disposed) return;
      entry.idleSince = DateTime.now();
      entry.expiry = Timer(retention, () => _remove(entry));
      final idle = _entries.values.where((e) => e.owner == null).toList()
        ..sort((a, b) => a.idleSince!.compareTo(b.idleSince!));
      while (idle.length > maxInactive) {
        _remove(idle.removeAt(0));
      }
      notifyListeners();
    });
  }

  void _afterUnmount(CachedBanner entry, VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (entry.ad?.isMounted ?? false) {
        _afterUnmount(entry, action);
      } else {
        action();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _disposeAd(CachedBanner entry) {
    final ad = entry.ad;
    entry.loaded = false;
    _afterUnmount(entry, () {
      ad?.dispose();
      if (identical(entry.ad, ad)) entry.ad = null;
    });
  }

  void _remove(CachedBanner entry) {
    if (entry.dead) return;
    _entries.remove(entry.key);
    entry.dead = true;
    entry.expiry?.cancel();
    entry.retry?.cancel();
    _disposeAd(entry);
  }

  void clear() {
    if (_entries.isEmpty) return;
    for (final entry in _entries.values.toList()) {
      _remove(entry);
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    clear();
    _disposed = true;
    _lifecycle?.dispose();
    super.dispose();
  }
}

class CachedBanner {
  CachedBanner(this.key, this.placement, this.adUnitId, this.width, this.ai);
  final String key, placement, adUnitId;
  final int width;
  final bool ai;
  BannerAd? ad;
  Object? owner;
  bool loading = false, loaded = false, failed = false, dead = false;
  bool releasing = false;
  DateTime? idleSince;
  Timer? expiry;
  Timer? retry;
  int failures = 0;
  DateTime? retryAt;
}

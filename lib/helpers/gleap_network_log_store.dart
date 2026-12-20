import 'dart:async';

import 'package:gleap_sdk/helpers/gleap_network_log_redaction.dart';

/// Pushes the complete list of network log entries to the platform side.
typedef GleapNetworkLogPush = Future<void> Function(
  List<Map<String, dynamic>> networkLogs,
);

/// Shared buffer behind [Gleap.logNetworkRequest] and
/// [Gleap.attachNetworkLogs].
///
/// Keeps the newest [maxEntries] entries (redacted and blacklisted with the
/// local settings when they are added, and again whenever the settings
/// change) and hands the complete list to [push] at most once per
/// [pushDelay] (trailing), never on every request. Every interceptor adds to
/// this one buffer, so several interceptors no longer overwrite each other.
///
/// While [enabled] is false (see [Gleap.stopNetworkLogging]) new entries are
/// ignored; the ones logged before stay.
class GleapNetworkLogStore {
  GleapNetworkLogStore({
    required GleapNetworkLogPush push,
    bool Function()? canPush,
    this.maxEntries = 30,
    this.pushDelay = const Duration(milliseconds: 500),
  })  : _push = push,
        _canPush = canPush ?? (() => true);

  final GleapNetworkLogPush _push;
  final bool Function() _canPush;
  final int maxEntries;
  final Duration pushDelay;

  final List<Map<String, dynamic>> _entries = <Map<String, dynamic>>[];
  List<String> _propsToIgnore = const <String>[];
  List<String> _blacklist = const <String>[];
  List<String> _remotePropsToIgnore = const <String>[];
  List<String> _remoteBlacklist = const <String>[];
  bool _enabled = true;
  Timer? _pushTimer;

  /// The buffered (already redacted) entries, oldest first.
  List<Map<String, dynamic>> get entries =>
      List<Map<String, dynamic>>.unmodifiable(_entries);

  List<String> get propsToIgnore => _propsToIgnore;

  List<String> get blacklist => _blacklist;

  /// Remote props to ignore synced from the Gleap dashboard config.
  List<String> get remotePropsToIgnore => _remotePropsToIgnore;

  /// Remote URL blacklist synced from the Gleap dashboard config.
  List<String> get remoteBlacklist => _remoteBlacklist;

  /// Whether new entries are accepted ([add] and [replaceAll]). Defaults to
  /// true.
  bool get enabled => _enabled;

  /// Accepts (true) or ignores (false) new entries. Entries logged before
  /// stay and are still handed over.
  void setEnabled(bool enabled) {
    _enabled = enabled;
  }

  /// Adds an entry and schedules a push. Ignored while not [enabled]. Never
  /// throws.
  void add(Map<String, dynamic> entry) {
    if (!_enabled) {
      return;
    }

    try {
      final Map<String, dynamic>? redacted = _redact(entry);
      if (redacted == null) {
        return;
      }

      _entries.add(redacted);
      _trim();
      _schedulePush();
    } catch (_) {}
  }

  /// Replaces all entries and pushes the new list right away. Ignored while
  /// not [enabled].
  Future<void> replaceAll(Iterable<Map<String, dynamic>> entries) async {
    if (!_enabled) {
      return;
    }

    _entries.clear();
    try {
      for (final Map<String, dynamic> entry in entries) {
        try {
          final Map<String, dynamic>? redacted = _redact(entry);
          if (redacted != null) {
            _entries.add(redacted);
          }
        } catch (_) {
          // Fail closed: drop any entry that cannot be redacted.
        }
      }
      _trim();
    } catch (_) {
      _entries.clear();
    }

    await flush();
  }

  /// Replaces the local props to ignore (headers, JSON keys, form fields and
  /// query params) and re-applies the redaction to the buffered entries.
  void setPropsToIgnore(Iterable<dynamic>? propsToIgnore) {
    _propsToIgnore = GleapNetworkLogRedaction.normalizeList(propsToIgnore);
    _reapply();
  }

  /// Replaces the local url blacklist and re-applies it to the buffered
  /// entries.
  void setBlacklist(Iterable<dynamic>? blacklist) {
    _blacklist = GleapNetworkLogRedaction.normalizeList(blacklist);
    _reapply();
  }

  /// Replaces the remote redaction settings synced from the Gleap dashboard
  /// config and re-applies them together with local settings to buffered
  /// entries.
  void setRemoteConfig({
    Iterable<dynamic>? propsToIgnore,
    Iterable<dynamic>? blacklist,
  }) {
    _remotePropsToIgnore =
        GleapNetworkLogRedaction.normalizeList(propsToIgnore);
    _remoteBlacklist = GleapNetworkLogRedaction.normalizeList(blacklist);
    _reapply();
  }

  /// Pushes the current list now (cancels a scheduled push). Never throws.
  Future<void> flush() async {
    _pushTimer?.cancel();
    _pushTimer = null;

    if (!_canPush()) {
      return;
    }

    try {
      await _push(List<Map<String, dynamic>>.of(_entries));
    } catch (_) {}
  }

  /// Pushes right away when a push is scheduled, i.e. entries changed since
  /// the last push (e.g. before the native SDK collects the logs for a
  /// capture request). Does nothing when everything was handed over already.
  /// Never throws.
  Future<void> flushPending() async {
    if (_pushTimer == null) {
      return;
    }

    await flush();
  }

  /// Drops all entries and cancels a scheduled push (local settings stay).
  void clear() {
    _pushTimer?.cancel();
    _pushTimer = null;
    _entries.clear();
  }

  List<String> get _effectivePropsToIgnore => _remotePropsToIgnore.isEmpty
      ? _propsToIgnore
      : GleapNetworkLogRedaction.normalizeList(
          <String>[..._propsToIgnore, ..._remotePropsToIgnore],
        );

  List<String> get _effectiveBlacklist => _remoteBlacklist.isEmpty
      ? _blacklist
      : GleapNetworkLogRedaction.normalizeList(
          <String>[..._blacklist, ..._remoteBlacklist],
        );

  Map<String, dynamic>? _redact(Map<String, dynamic> entry) {
    return GleapNetworkLogRedaction.redactEntry(
      entry,
      propsToIgnore: _effectivePropsToIgnore,
      blacklist: _effectiveBlacklist,
    );
  }

  void _reapply() {
    if (_entries.isEmpty) {
      return;
    }

    final List<Map<String, dynamic>> redacted = <Map<String, dynamic>>[];
    try {
      final List<String> props = _effectivePropsToIgnore;
      final List<String> blacklist = _effectiveBlacklist;
      for (final Map<String, dynamic> entry in _entries) {
        try {
          final Map<String, dynamic>? clean =
              GleapNetworkLogRedaction.redactEntry(
            entry,
            propsToIgnore: props,
            blacklist: blacklist,
          );
          if (clean != null) {
            redacted.add(clean);
          }
        } catch (_) {
          // Fail closed: drop any entry that cannot be re-redacted.
        }
      }
      _entries
        ..clear()
        ..addAll(redacted);
    } catch (_) {
      // Fail closed: never leave unredacted entries buffered for push.
      _entries.clear();
    }

    _schedulePush();
  }

  void _trim() {
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
  }

  void _schedulePush() {
    // Trailing throttle: the first change starts the timer, later changes
    // ride along, so a steady stream of requests still gets pushed.
    if (_pushTimer != null || !_canPush()) {
      return;
    }

    _pushTimer = Timer(pushDelay, () {
      _pushTimer = null;
      flush();
    });
  }
}

import 'dart:convert';

/// Redaction and blacklisting for Gleap network log entries.
///
/// Works on entries in the JSON shape Gleap sends (`url`, `request.headers`,
/// `request.payload`, `response.headers`, `response.responseText`). Inputs
/// are never modified; a redacted copy is returned.
///
/// * Entries whose url contains a blacklist entry (or `gleap.io` /
///   `gleap.ai`) are dropped (case-insensitive).
/// * URL userinfo (`https://user:pass@host`) is replaced with `***`, and
///   default sensitive or ignored query and fragment parameters are removed.
/// * Headers named like a prop are removed (case-insensitive).
/// * Credential headers ([maskedHeaders]) are always masked with `[REDACTED]`.
/// * JSON bodies: keys named like a prop are removed at any depth, a prop
///   containing `.` is also applied as a path from the root. JSON bodies
///   that do not parse (cut at the size limit) get scalar values of matching
///   keys masked with `[REDACTED]` and fail closed to [bodyRedactedMarker]
///   when a matching key holds an object, array or unmasked value.
/// * `application/x-www-form-urlencoded` bodies and url query parameters:
///   params named like a prop (including bracketed names like
///   `user[password]`) are removed.
///
/// Prop names match case-insensitively everywhere. Bodies without a match
/// are returned untouched.
class GleapNetworkLogRedaction {
  GleapNetworkLogRedaction._();

  /// Always blacklisted, in addition to the configured blacklist.
  static const List<String> defaultBlacklist = <String>['gleap.io', 'gleap.ai'];

  /// Headers whose values are always replaced with [redactedValue].
  static const List<String> maskedHeaders = <String>[
    'authorization',
    'proxy-authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'api-key',
    'x-auth-token',
    'x-access-token',
    'x-csrf-token',
    'x-xsrf-token',
    'x-session-token',
    'x-amz-security-token',
    'api-token',
    'gleap-hash',
    'gleap-grant',
    'x-file-session',
  ];

  /// Query and fragment parameter names always redacted from URLs.
  static const List<String> defaultSensitiveQueryParams = <String>[
    'token',
    'access_token',
    'id_token',
    'refresh_token',
    'api_key',
    'apikey',
    'password',
    'secret',
    'jwt',
    'x-amz-security-token',
    'x-amz-signature',
    'sig',
  ];

  /// Replacement value for masked headers and unparsed JSON scalar values.
  static const String redactedValue = '[REDACTED]';

  /// Replacement when a body cannot be safely redacted in place.
  static const String bodyRedactedMarker = '[body redacted]';

  /// Trims, drops empty values and dedupes (keeps the first spelling).
  static List<String> normalizeList(Iterable<dynamic>? values) {
    if (values == null) {
      return const <String>[];
    }

    final List<String> normalized = <String>[];
    final Set<String> seen = <String>{};
    for (final dynamic value in values) {
      if (value == null) {
        continue;
      }

      final String trimmed = value.toString().trim();
      if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) {
        continue;
      }

      normalized.add(trimmed);
    }

    return List<String>.unmodifiable(normalized);
  }

  /// True when [url] contains [defaultBlacklist] or [blacklist] entries.
  static bool isBlacklisted(String? url, Iterable<String> blacklist) {
    if (url == null || url.isEmpty) {
      return false;
    }

    final String lowerUrl = url.toLowerCase();
    for (final String entry in <String>[...defaultBlacklist, ...blacklist]) {
      if (entry.isNotEmpty && lowerUrl.contains(entry.toLowerCase())) {
        return true;
      }
    }

    return false;
  }

  /// Applies [redactEntry] to every entry and drops blacklisted ones.
  static List<Map<String, dynamic>> redactEntries(
    Iterable<Map<String, dynamic>> entries, {
    Iterable<String> propsToIgnore = const <String>[],
    Iterable<String> blacklist = const <String>[],
  }) {
    final List<String> props = normalizeList(propsToIgnore);
    final List<String> list = normalizeList(blacklist);
    final List<Map<String, dynamic>> result = <Map<String, dynamic>>[];
    for (final Map<String, dynamic> entry in entries) {
      final Map<String, dynamic>? redacted =
          redactEntry(entry, propsToIgnore: props, blacklist: list);
      if (redacted != null) {
        result.add(redacted);
      }
    }

    return result;
  }

  /// Returns a redacted copy of [entry], or null when it is blacklisted.
  static Map<String, dynamic>? redactEntry(
    Map<String, dynamic> entry, {
    Iterable<String> propsToIgnore = const <String>[],
    Iterable<String> blacklist = const <String>[],
  }) {
    final dynamic url = entry['url'];
    if (isBlacklisted(url is String ? url : null, blacklist)) {
      return null;
    }

    final Set<String> props = normalizeList(propsToIgnore)
        .map((String prop) => prop.toLowerCase())
        .toSet();
    final Map<String, dynamic> redacted = Map<String, dynamic>.of(entry);

    if (url is String) {
      redacted['url'] = redactUrl(url, props);
    }

    final dynamic request = entry['request'];
    if (request is Map) {
      redacted['request'] = _redactMessage(
        request,
        bodyKey: 'payload',
        props: props,
      );
    }

    final dynamic response = entry['response'];
    if (response is Map) {
      redacted['response'] = _redactMessage(
        response,
        bodyKey: 'responseText',
        props: props,
      );
    }

    return redacted;
  }

  static Map<String, dynamic> _redactMessage(
    Map<dynamic, dynamic> message, {
    required String bodyKey,
    required Set<String> props,
  }) {
    final Map<String, dynamic> redacted = <String, dynamic>{};
    message.forEach((dynamic key, dynamic value) {
      redacted[key.toString()] = value;
    });

    final dynamic headers = message['headers'];
    if (headers is Map) {
      redacted['headers'] = redactHeaders(headers, props);
    }

    final dynamic body = message[bodyKey];
    if (body is String && props.isNotEmpty) {
      final String? contentType =
          headers is Map ? _headerValue(headers, 'content-type') : null;
      redacted[bodyKey] = redactBody(body, props, contentType: contentType);
    }

    return redacted;
  }

  /// Removes headers named like a prop and masks credential headers.
  /// [props] must be lower case.
  static Map<String, dynamic> redactHeaders(
    Map<dynamic, dynamic> headers,
    Set<String> props,
  ) {
    final Map<String, dynamic> redacted = <String, dynamic>{};
    headers.forEach((dynamic key, dynamic value) {
      final String name = key.toString();
      final String lowerName = name.toLowerCase();
      if (props.contains(lowerName)) {
        return;
      }

      redacted[name] = maskedHeaders.contains(lowerName) ? redactedValue : value;
    });

    return redacted;
  }

  /// Redacts a JSON or form-urlencoded body. Returns [body] untouched when
  /// nothing matched. [props] must be lower case.
  static String redactBody(
    String body,
    Set<String> props, {
    String? contentType,
  }) {
    if (props.isEmpty || body.isEmpty) {
      return body;
    }

    final String trimmed = body.trimLeft();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      dynamic decoded;
      try {
        decoded = jsonDecode(body);
      } catch (_) {
        // Cut at the size limit (or otherwise broken): mask what is visible.
        return _maskUnparsedJson(body, props);
      }

      return _redactJson(decoded, props) ?? body;
    }

    if (contentType != null &&
        contentType.toLowerCase().contains('x-www-form-urlencoded')) {
      return _redactQuery(body, props) ?? body;
    }

    return body;
  }

  /// Strips URL userinfo and removes sensitive or ignored query and fragment
  /// parameters. [props] must be lower case.
  static String redactUrl(String url, Set<String> props) {
    final String result = _stripUrlUserinfo(url);
    final Set<String> effectiveProps = <String>{
      ...defaultSensitiveQueryParams,
      ...props,
    };

    final int fragmentStart = result.indexOf('#');
    final String beforeFragment =
        fragmentStart >= 0 ? result.substring(0, fragmentStart) : result;
    final String? rawFragment =
        fragmentStart >= 0 ? result.substring(fragmentStart + 1) : null;

    final int queryStart = beforeFragment.indexOf('?');
    String updatedBefore = beforeFragment;
    if (queryStart >= 0) {
      final String? redactedQuery = _redactQuery(
        beforeFragment.substring(queryStart + 1),
        effectiveProps,
      );
      if (redactedQuery != null) {
        updatedBefore = beforeFragment.substring(0, queryStart) +
            (redactedQuery.isEmpty ? '' : '?$redactedQuery');
      }
    }

    if (rawFragment == null) {
      return updatedBefore;
    }

    final String? redactedFragment = _redactFragment(
      rawFragment,
      effectiveProps,
    );
    if (redactedFragment == null) {
      return '$updatedBefore#$rawFragment';
    }

    return redactedFragment.isEmpty
        ? updatedBefore
        : '$updatedBefore#$redactedFragment';
  }

  static String _stripUrlUserinfo(String url) {
    final int schemeEnd = url.indexOf('://');
    if (schemeEnd < 0) {
      return url;
    }

    final int authorityStart = schemeEnd + 3;
    int authorityEnd = url.length;
    for (int i = authorityStart; i < url.length; i++) {
      final int unit = url.codeUnitAt(i);
      if (unit == 0x2F || unit == 0x3F || unit == 0x23) {
        authorityEnd = i;
        break;
      }
    }

    final String authority = url.substring(authorityStart, authorityEnd);
    final int atIndex = authority.lastIndexOf('@');
    if (atIndex < 0) {
      return url;
    }

    return '${url.substring(0, authorityStart)}***'
        '${url.substring(authorityStart + atIndex)}';
  }

  /// Removes matching keys from a decoded JSON body. Returns null when
  /// nothing was removed.
  static String? _redactJson(dynamic decoded, Set<String> props) {
    if (decoded is! Map && decoded is! List) {
      return null;
    }

    bool changed = _removeKeys(decoded, props);
    for (final String prop in props) {
      if (!prop.contains('.')) {
        continue;
      }

      final List<String> path = prop.split('.');
      if (path.any((String segment) => segment.isEmpty)) {
        continue;
      }

      if (_removePath(decoded, path, 0)) {
        changed = true;
      }
    }

    if (!changed) {
      return null;
    }

    try {
      return jsonEncode(decoded);
    } catch (_) {
      return bodyRedactedMarker;
    }
  }

  static final RegExp _truncationNote =
      RegExp(r'\n… \[truncated, (?:\d+|more than \d+) bytes\]$');

  /// Masks the values of matching keys in a JSON body that does not parse
  /// (e.g. cut at the size limit): every prop, plus the last segment of a
  /// dotted prop, case-insensitive. String, number, boolean and null values
  /// become `"[REDACTED]"` (a string cut at the end too). When a matching key
  /// holds an object, array or other value that could not be masked in place,
  /// fails closed by returning [bodyRedactedMarker]. A trailing truncation
  /// note is kept. Returns [body] itself when nothing matched.
  static String _maskUnparsedJson(String body, Set<String> props) {
    final Set<String> keys = <String>{};
    for (final String prop in props) {
      keys.add(prop);
      final int lastDot = prop.lastIndexOf('.');
      if (lastDot >= 0 && lastDot < prop.length - 1) {
        keys.add(prop.substring(lastDot + 1));
      }
    }

    // Keep the truncation note out of reach of a string value cut at the end.
    final RegExpMatch? note = _truncationNote.firstMatch(body);
    String head = note == null ? body : body.substring(0, note.start);
    final String tail = note == null ? '' : body.substring(note.start);

    bool changed = false;
    for (final String key in keys) {
      final RegExp pattern = RegExp(
        '"(${RegExp.escape(key)})"'
        r'(\s*:\s*)("(?:[^"\\]|\\.)*"?|-?\d[0-9.eE+-]*|true|false|null)',
        caseSensitive: false,
      );
      head = head.replaceAllMapped(pattern, (Match match) {
        changed = true;
        return '"${match[1]}"${match[2]}"$redactedValue"';
      });
    }

    // Fail closed if an ignored key still holds an object, array or partial
    // value that could not be safely masked in place.
    for (final String key in keys) {
      final RegExp unmaskedPattern = RegExp(
        '"${RegExp.escape(key)}"'
        r'\s*:\s*(?!"\[REDACTED\]")',
        caseSensitive: false,
      );
      if (unmaskedPattern.hasMatch(head)) {
        return bodyRedactedMarker;
      }
    }

    return changed ? head + tail : body;
  }

  static bool _removeKeys(dynamic node, Set<String> props) {
    bool changed = false;
    if (node is Map) {
      final List<dynamic> keys = node.keys
          .where((dynamic key) => props.contains(key.toString().toLowerCase()))
          .toList();
      for (final dynamic key in keys) {
        node.remove(key);
        changed = true;
      }

      for (final dynamic value in node.values) {
        if (_removeKeys(value, props)) {
          changed = true;
        }
      }
    } else if (node is List) {
      for (final dynamic value in node) {
        if (_removeKeys(value, props)) {
          changed = true;
        }
      }
    }

    return changed;
  }

  static bool _removePath(dynamic node, List<String> path, int index) {
    if (node is List) {
      bool changed = false;
      for (final dynamic value in node) {
        if (_removePath(value, path, index)) {
          changed = true;
        }
      }
      return changed;
    }

    if (node is! Map) {
      return false;
    }

    final String segment = path[index];
    final List<dynamic> keys = node.keys
        .where((dynamic key) => key.toString().toLowerCase() == segment)
        .toList();
    if (keys.isEmpty) {
      return false;
    }

    if (index == path.length - 1) {
      for (final dynamic key in keys) {
        node.remove(key);
      }
      return true;
    }

    bool changed = false;
    for (final dynamic key in keys) {
      if (_removePath(node[key], path, index + 1)) {
        changed = true;
      }
    }

    return changed;
  }

  static String? _redactFragment(String fragment, Set<String> props) {
    if (fragment.isEmpty || !fragment.contains('=')) {
      return null;
    }

    return _redactQuery(fragment, props, requireEquals: true);
  }

  /// Removes `name=value` pairs whose (decoded) name matches a prop,
  /// including bracketed names such as `user[password]`.
  /// Returns null when nothing was removed.
  static String? _redactQuery(
    String query,
    Set<String> props, {
    bool requireEquals = false,
  }) {
    bool changed = false;
    final List<String> kept = <String>[];
    for (final String pair in query.split('&')) {
      final int separator = pair.indexOf('=');
      if (requireEquals && separator < 0) {
        kept.add(pair);
        continue;
      }

      final String rawName =
          separator >= 0 ? pair.substring(0, separator) : pair;
      String name = rawName;
      try {
        name = Uri.decodeQueryComponent(rawName);
      } catch (_) {}

      if (name.isNotEmpty && _matchesParamName(name, props)) {
        changed = true;
        continue;
      }

      kept.add(pair);
    }

    return changed ? kept.join('&') : null;
  }

  static final RegExp _bracketSeparators = RegExp(r'[\[\]]+');

  static bool _matchesParamName(String name, Set<String> props) {
    final String lower = name.toLowerCase();
    if (props.contains(lower)) {
      return true;
    }
    if (!lower.contains('[')) {
      return false;
    }

    final List<String> segments = lower
        .split(_bracketSeparators)
        .where((String segment) => segment.isNotEmpty)
        .toList();
    if (segments.isEmpty) {
      return false;
    }
    if (props.contains(segments.join('.'))) {
      return true;
    }
    for (final String segment in segments) {
      if (props.contains(segment)) {
        return true;
      }
    }

    return false;
  }

  static String? _headerValue(Map<dynamic, dynamic> headers, String name) {
    for (final MapEntry<dynamic, dynamic> entry in headers.entries) {
      if (entry.key.toString().toLowerCase() == name) {
        final dynamic value = entry.value;
        return value is Iterable ? value.join(', ') : value?.toString();
      }
    }

    return null;
  }
}

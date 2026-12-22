import 'dart:convert';

/// Redaction and blacklisting for Gleap network log entries.
///
/// Works on entries in the JSON shape Gleap sends (`url`, `request.headers`,
/// `request.payload`, `response.headers`, `response.responseText`). Inputs
/// are never modified; a redacted copy is returned.
///
/// * Entries whose url contains a blacklist entry (or `gleap.io` /
///   `gleap.ai`) are dropped (case-insensitive).
/// * URLs: userinfo (`https://user:pass@host`) becomes `***@`, the values of
///   [defaultSensitiveQueryParams] become `[REDACTED]` and params named like
///   a prop are removed, in the query and in a fragment that holds params.
/// * Headers named like a prop are removed (case-insensitive).
/// * Credential headers ([maskedHeaders]) are always masked with `[REDACTED]`.
/// * JSON bodies: keys named like a prop are removed at any depth, a prop
///   containing `.` is also applied as a path from the root. JSON bodies
///   that do not parse (cut at the size limit) get the whole value of a
///   matching key, object and array included, masked with `[REDACTED]`.
/// * `application/x-www-form-urlencoded` bodies: params named like a prop
///   are removed.
///
/// A bracketed param name (`user[password]`) also matches by its last part.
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

  /// Replacement value for masked headers, URL params and the values in
  /// JSON bodies that do not parse.
  static const String redactedValue = '[REDACTED]';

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
      return _redactParams(body, props) ?? body;
    }

    return body;
  }

  /// Strips URL userinfo, masks [defaultSensitiveQueryParams] and removes
  /// params named like a prop, in the query and in a fragment that holds
  /// params (`#a=1`, `#/route?a=1`). [props] must be lower case.
  static String redactUrl(String url, Set<String> props) {
    final String stripped = _stripUrlUserinfo(url);
    final int hash = stripped.indexOf('#');
    if (hash < 0) {
      return _redactQueryPart(stripped, props);
    }

    final String beforeFragment =
        _redactQueryPart(stripped.substring(0, hash), props);
    final String fragment = stripped.substring(hash + 1);
    final String redactedFragment;
    if (fragment.contains('?')) {
      redactedFragment = _redactQueryPart(fragment, props);
    } else if (fragment.contains('=')) {
      redactedFragment = _redactParams(
            fragment,
            props,
            maskDefaults: true,
            requireEquals: true,
          ) ??
          fragment;
    } else {
      redactedFragment = fragment;
    }

    if (redactedFragment.isEmpty && fragment.isNotEmpty) {
      return beforeFragment;
    }
    return '$beforeFragment#$redactedFragment';
  }

  /// Redacts the params after the first `?` of [text]; drops the `?` when
  /// no param is left.
  static String _redactQueryPart(String text, Set<String> props) {
    final int queryStart = text.indexOf('?');
    if (queryStart < 0) {
      return text;
    }

    final String? query = _redactParams(
      text.substring(queryStart + 1),
      props,
      maskDefaults: true,
    );
    if (query == null) {
      return text;
    }

    final String path = text.substring(0, queryStart);
    return query.isEmpty ? path : '$path?$query';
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

    // Re-encodes what jsonDecode returned, so it cannot fail.
    return jsonEncode(decoded);
  }

  static final RegExp _truncationNote =
      RegExp(r'\n… \[truncated, (?:\d+|more than \d+) bytes\]$');

  /// Masks the values of matching keys in a JSON body that does not parse
  /// (e.g. cut at the size limit): every prop, plus the last segment of a
  /// dotted prop, case-insensitive. The whole value becomes `"[REDACTED]"`,
  /// a string, number or literal as well as an object or array, also when it
  /// is cut at the end. A trailing truncation note is kept. Returns [body]
  /// itself when nothing matched.
  static String _maskUnparsedJson(String body, Set<String> props) {
    final Set<String> keys = <String>{};
    for (final String prop in props) {
      keys.add(prop);
      final int lastDot = prop.lastIndexOf('.');
      if (lastDot >= 0 && lastDot < prop.length - 1) {
        keys.add(prop.substring(lastDot + 1));
      }
    }

    // Keep the truncation note out of reach of a value cut at the end.
    final RegExpMatch? note = _truncationNote.firstMatch(body);
    final String head = note == null ? body : body.substring(0, note.start);
    final String tail = note == null ? '' : body.substring(note.start);

    final RegExp keyPattern = RegExp(
      '"(?:${keys.map(RegExp.escape).join('|')})"' r'\s*:\s*',
      caseSensitive: false,
    );
    final StringBuffer out = StringBuffer();
    int position = 0;
    bool changed = false;
    while (position < head.length) {
      final Iterator<RegExpMatch> matches =
          keyPattern.allMatches(head, position).iterator;
      if (!matches.moveNext()) {
        break;
      }

      final int valueStart = matches.current.end;
      final int valueEnd = _jsonValueEnd(head, valueStart);
      out.write(head.substring(position, valueStart));
      if (valueEnd > valueStart) {
        out.write('"$redactedValue"');
        changed = true;
      }
      position = valueEnd;
    }

    if (!changed) {
      return body;
    }

    out
      ..write(head.substring(position))
      ..write(tail);
    return out.toString();
  }

  /// The end of the JSON value starting at [start] in [text], or the end of
  /// [text] when the value is cut. Returns [start] when no value starts there.
  static int _jsonValueEnd(String text, int start) {
    if (start >= text.length) {
      return start;
    }

    final int first = text.codeUnitAt(start);
    if (first == 0x22) {
      return _jsonStringEnd(text, start);
    }

    if (first == 0x7B || first == 0x5B) {
      int depth = 0;
      int index = start;
      while (index < text.length) {
        final int unit = text.codeUnitAt(index);
        if (unit == 0x22) {
          index = _jsonStringEnd(text, index);
          continue;
        }
        if (unit == 0x7B || unit == 0x5B) {
          depth++;
        } else if (unit == 0x7D || unit == 0x5D) {
          depth--;
          if (depth == 0) {
            return index + 1;
          }
        }
        index++;
      }
      return text.length;
    }

    // A number or literal ends at the next separator.
    int index = start;
    while (index < text.length && !',}] \t\r\n'.contains(text[index])) {
      index++;
    }
    return index;
  }

  /// The index after the closing quote of the JSON string starting at
  /// [start], or the end of [text] when the string is cut.
  static int _jsonStringEnd(String text, int start) {
    int index = start + 1;
    while (index < text.length) {
      final int unit = text.codeUnitAt(index);
      if (unit == 0x5C) {
        index += 2;
      } else if (unit == 0x22) {
        return index + 1;
      } else {
        index++;
      }
    }
    return text.length;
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

  static final Set<String> _sensitiveParams =
      defaultSensitiveQueryParams.toSet();

  /// Removes `name=value` pairs whose (decoded) name matches a prop and,
  /// with [maskDefaults], masks the non-empty values of
  /// [defaultSensitiveQueryParams]. A bracketed name (`user[password]`)
  /// also matches by its last part or as a dotted path. Returns null when
  /// nothing changed.
  static String? _redactParams(
    String query,
    Set<String> props, {
    bool maskDefaults = false,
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

      if (name.isEmpty) {
        kept.add(pair);
      } else if (_matchesParamName(name, props)) {
        changed = true;
      } else if (maskDefaults &&
          separator >= 0 &&
          separator < pair.length - 1 &&
          _matchesParamName(name, _sensitiveParams)) {
        kept.add('$rawName=$redactedValue');
        changed = true;
      } else {
        kept.add(pair);
      }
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
    return segments.isNotEmpty &&
        (props.contains(segments.last) || props.contains(segments.join('.')));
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

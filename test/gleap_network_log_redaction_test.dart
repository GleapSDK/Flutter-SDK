import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gleap_sdk/gleap_sdk.dart';
import 'package:gleap_sdk/helpers/gleap_network_log_redaction.dart';
import 'package:gleap_sdk/helpers/gleap_network_log_store.dart';

Map<String, dynamic> entry({
  String url = 'https://api.example.com/v1/items',
  Map<String, dynamic>? requestHeaders,
  String payload = '',
  Map<String, dynamic>? responseHeaders,
  String? responseText,
}) {
  return <String, dynamic>{
    'type': 'POST',
    'url': url,
    'date': '2026-09-27T10:00:00.123Z',
    'duration': 12,
    'success': true,
    'request': <String, dynamic>{
      'headers': requestHeaders ?? <String, dynamic>{},
      'payload': payload,
    },
    'response': <String, dynamic>{
      'status': 200,
      'statusText': 'OK',
      'headers': responseHeaders ?? <String, dynamic>{},
      if (responseText != null) 'responseText': responseText,
    },
  };
}

Map<String, dynamic> redact(
  Map<String, dynamic> input, {
  List<String> props = const <String>[],
  List<String> blacklist = const <String>[],
}) {
  final Map<String, dynamic>? result = GleapNetworkLogRedaction.redactEntry(
    input,
    propsToIgnore: props,
    blacklist: blacklist,
  );
  expect(result, isNotNull);
  return result!;
}

class _ThrowingHeaderValue {
  @override
  String toString() => throw StateError('unreadable header');
}

void main() {
  group('blacklist', () {
    test('always drops gleap.io and gleap.ai urls, case-insensitive', () {
      for (final String url in <String>[
        'https://api.gleap.io/bugs/v2',
        'https://API.GLEAP.AI/sessions',
        'wss://ws.gleap.io/',
      ]) {
        expect(
          GleapNetworkLogRedaction.redactEntry(entry(url: url)),
          isNull,
          reason: url,
        );
      }
    });

    test('drops urls containing a configured entry', () {
      expect(
        GleapNetworkLogRedaction.redactEntry(
          entry(url: 'https://api.example.com/v1/secret/tokens'),
          blacklist: <String>['/secret/'],
        ),
        isNull,
      );
      expect(
        GleapNetworkLogRedaction.redactEntry(
          entry(url: 'https://api.example.com/v1/items'),
          blacklist: <String>['/secret/'],
        ),
        isNotNull,
      );
    });

    test('matches configured blacklist entries case-insensitively', () {
      expect(
        GleapNetworkLogRedaction.redactEntry(
          entry(url: 'https://api.example.com/v1/SECRET/Tokens'),
          blacklist: <String>['secret/tokens'],
        ),
        isNull,
      );
      expect(
        GleapNetworkLogRedaction.redactEntry(
          entry(url: 'https://api.example.com/v1/secret/tokens'),
          blacklist: <String>['SECRET/TOKENS'],
        ),
        isNull,
      );
    });

    test('redactEntries keeps the order and removes blacklisted entries', () {
      final List<Map<String, dynamic>> result =
          GleapNetworkLogRedaction.redactEntries(
        <Map<String, dynamic>>[
          entry(url: 'https://a.example.com/1'),
          entry(url: 'https://api.gleap.io/x'),
          entry(url: 'https://b.example.com/2'),
        ],
      );
      expect(
        result.map((Map<String, dynamic> e) => e['url']),
        <String>['https://a.example.com/1', 'https://b.example.com/2'],
      );
    });
  });

  group('headers', () {
    test('always masks credential headers on request and response', () {
      final Map<String, dynamic> result = redact(entry(
        requestHeaders: <String, dynamic>{
          'Authorization': 'Bearer abc',
          'proxy-authorization': 'Basic xyz',
          'COOKIE': 'sid=1',
          'Accept': 'application/json',
        },
        responseHeaders: <String, dynamic>{
          'Set-Cookie': 'sid=2; HttpOnly',
          'Content-Type': 'application/json',
        },
      ));

      expect(result['request']['headers'], <String, dynamic>{
        'Authorization': '[REDACTED]',
        'proxy-authorization': '[REDACTED]',
        'COOKIE': '[REDACTED]',
        'Accept': 'application/json',
      });
      expect(result['response']['headers'], <String, dynamic>{
        'Set-Cookie': '[REDACTED]',
        'Content-Type': 'application/json',
      });
    });

    test('masks expanded default credential and session headers', () {
      final Map<String, dynamic> result = redact(
        entry(
          requestHeaders: <String, dynamic>{
            'X-Api-Key': 'k1',
            'Api-Key': 'k2',
            'X-Auth-Token': 't1',
            'X-Access-Token': 't2',
            'X-Csrf-Token': 'c1',
            'X-Xsrf-Token': 'c2',
            'X-Session-Token': 's1',
            'X-Amz-Security-Token': 'a1',
            'Api-Token': 't3',
            'Gleap-Hash': 'h1',
            'Gleap-Grant': 'g1',
            'X-File-Session': 'f1',
            'Accept': 'application/json',
          },
          responseHeaders: <String, dynamic>{
            'x-api-key': 'rk1',
            'gleap-grant': 'rg1',
            'X-Request-Id': 'req-1',
          },
        ),
      );

      final Map<String, dynamic> request =
          result['request'] as Map<String, dynamic>;
      final Map<String, dynamic> response =
          result['response'] as Map<String, dynamic>;

      expect(request['headers'], <String, dynamic>{
        'X-Api-Key': '[REDACTED]',
        'Api-Key': '[REDACTED]',
        'X-Auth-Token': '[REDACTED]',
        'X-Access-Token': '[REDACTED]',
        'X-Csrf-Token': '[REDACTED]',
        'X-Xsrf-Token': '[REDACTED]',
        'X-Session-Token': '[REDACTED]',
        'X-Amz-Security-Token': '[REDACTED]',
        'Api-Token': '[REDACTED]',
        'Gleap-Hash': '[REDACTED]',
        'Gleap-Grant': '[REDACTED]',
        'X-File-Session': '[REDACTED]',
        'Accept': 'application/json',
      });
      expect(response['headers'], <String, dynamic>{
        'x-api-key': '[REDACTED]',
        'gleap-grant': '[REDACTED]',
        'X-Request-Id': 'req-1',
      });
    });

    test('removes headers named like a prop, case-insensitive', () {
      final Map<String, dynamic> result = redact(
        entry(
          requestHeaders: <String, dynamic>{
            'X-Api-Key': 'k1',
            'Accept': '*/*',
          },
          responseHeaders: <String, dynamic>{
            'x-api-key': 'k2',
            'X-Request-Id': 'r1',
          },
        ),
        props: <String>['x-API-key'],
      );

      expect(result['request']['headers'], <String, dynamic>{'Accept': '*/*'});
      expect(
        result['response']['headers'],
        <String, dynamic>{'X-Request-Id': 'r1'},
      );
    });
  });

  group('JSON bodies', () {
    test('removes matching keys at any depth, also inside arrays', () {
      final Map<String, dynamic> result = redact(
        entry(
          payload: jsonEncode(<String, dynamic>{
            'Password': 'p1',
            'name': 'a',
            'nested': <String, dynamic>{
              'password': 'p2',
              'list': <dynamic>[
                <String, dynamic>{'PASSWORD': 'p3', 'keep': 1},
                'password',
              ],
            },
          }),
          responseText: '[{"token":"t1","id":1},{"id":2,"deep":{"Token":"t2"}}]',
        ),
        props: <String>['password', 'TOKEN'],
      );

      expect(
        result['request']['payload'],
        '{"name":"a","nested":{"list":[{"keep":1},"password"]}}',
      );
      expect(result['response']['responseText'], '[{"id":1},{"id":2,"deep":{}}]');
    });

    test('a dotted prop is a path from the root and a whole key', () {
      final Map<String, dynamic> result = redact(
        entry(
          payload: jsonEncode(<String, dynamic>{
            'User': <String, dynamic>{'Password': 'p1', 'name': 'a'},
            'other': <String, dynamic>{'password': 'kept'},
            'user.password': 'p2',
            'items': <dynamic>[
              <String, dynamic>{'user.PASSWORD': 'p3', 'id': 1},
            ],
          }),
          responseText: jsonEncode(<dynamic>[
            <String, dynamic>{
              'user': <String, dynamic>{'password': 'p4', 'id': 7},
            },
          ]),
        ),
        props: <String>['user.password'],
      );

      expect(
        jsonDecode(result['request']['payload'] as String),
        <String, dynamic>{
          'User': <String, dynamic>{'name': 'a'},
          'other': <String, dynamic>{'password': 'kept'},
          'items': <dynamic>[
            <String, dynamic>{'id': 1},
          ],
        },
      );
      expect(result['response']['responseText'], '[{"user":{"id":7}}]');
    });

    test('leaves bodies without a match untouched (parsed or truncated)', () {
      const String truncated = '{"name":"a","data":"aaaa\n… [truncated, '
          '200000 bytes]';
      const String unchanged = '{ "name": "a",\n  "list": [1, 2] }';
      final Map<String, dynamic> result = redact(
        entry(payload: truncated, responseText: unchanged),
        props: <String>['password'],
      );

      expect(result['request']['payload'], same(truncated));
      expect(result['response']['responseText'], same(unchanged));
    });

    test('masks ignored keys in JSON bodies cut at the size limit', () {
      const String note = '\n… [truncated, 200000 bytes]';
      final Map<String, dynamic> result = redact(
        entry(
          payload: '{"user":{"password":"pw-0","name":"n"},"token":"abc",'
              '"items":[{"Token":"x"$note',
          responseText: '{"user":{"id":1,"Secret":"s3cr$note',
        ),
        props: <String>['password', 'token', 'user.secret'],
      );

      expect(
        result['request']['payload'],
        '{"user":{"password":"[REDACTED]","name":"n"},"token":"[REDACTED]",'
        '"items":[{"Token":"[REDACTED]"$note',
      );
      // A string value cut at the end is masked, the truncation note kept.
      expect(
        result['response']['responseText'],
        '{"user":{"id":1,"Secret":"[REDACTED]"$note',
      );
    });

    test('masks whole objects and arrays under ignored keys in cut JSON',
        () {
      const String note = '\n… [truncated, 200000 bytes]';
      final Map<String, dynamic> result = redact(
        entry(
          payload: '{"credentials":{"password":"p1","apiKey":"k1"$note',
          responseText: '{"tokens":["t1","t2"$note',
        ),
        props: <String>['credentials', 'tokens'],
      );
      final Map<String, dynamic> request =
          result['request'] as Map<String, dynamic>;
      final Map<String, dynamic> response =
          result['response'] as Map<String, dynamic>;

      expect(request['payload'], '{"credentials":"[REDACTED]"$note');
      expect(response['responseText'], '{"tokens":"[REDACTED]"$note');

      final Map<String, dynamic> closedObject = redact(
        entry(
          payload: '{"auth": {"pw":"a}b","list":[1,{"x":"]"}]}, "keep": 1,'
              ' "data":"aaa$note',
        ),
        props: <String>['auth'],
      );
      expect(
        (closedObject['request'] as Map<String, dynamic>)['payload'],
        '{"auth": "[REDACTED]", "keep": 1, "data":"aaa$note',
        reason: 'brackets and quotes inside strings do not end the value',
      );
    });

    test('masks pretty-printed and literal values in cut JSON', () {
      const String note = '\n… [truncated, 200000 bytes]';
      final Map<String, dynamic> result = redact(
        entry(
          payload: '{\n  "password" : "p1",\n  "pin": 1234,\n'
              '  "otp": undefined,\n  "name": "n"$note',
        ),
        props: <String>['password', 'pin', 'otp'],
      );

      expect(
        (result['request'] as Map<String, dynamic>)['payload'],
        '{\n  "password" : "[REDACTED]",\n  "pin": "[REDACTED]",\n'
        '  "otp": "[REDACTED]",\n  "name": "n"$note',
      );
    });

    test('does not double-encode plain text or JSON scalars', () {
      final Map<String, dynamic> result = redact(
        entry(payload: '"password"', responseText: 'password=1'),
        props: <String>['password'],
      );

      expect(result['request']['payload'], '"password"');
      expect(result['response']['responseText'], 'password=1');
    });
  });

  group('form bodies and query params', () {
    test('removes form fields named like a prop, case-insensitive', () {
      final Map<String, dynamic> result = redact(
        entry(
          requestHeaders: <String, dynamic>{
            'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
          },
          payload: 'username=alice&Pass%77ord=s3cret&remember=1',
          responseHeaders: <String, dynamic>{
            'content-type': 'application/x-www-form-urlencoded',
          },
          responseText: 'access_token=abc&expires=3600',
        ),
        props: <String>['PASSWORD', 'access_token'],
      );

      expect(result['request']['payload'], 'username=alice&remember=1');
      expect(result['response']['responseText'], 'expires=3600');
    });

    test('removes query params from the url and keeps the rest', () {
      expect(
        redact(
          entry(url: 'https://api.example.com/a?Token=1&page=2&token=3#frag'),
          props: <String>['token'],
        )['url'],
        'https://api.example.com/a?page=2#frag',
      );
      expect(
        redact(
          entry(url: 'https://api.example.com/a?api_key=1'),
          props: <String>['API_KEY'],
        )['url'],
        'https://api.example.com/a',
      );
      expect(
        redact(
          entry(url: 'https://api.example.com/a#x?token=1&b=2'),
          props: <String>['token'],
        )['url'],
        'https://api.example.com/a#x?b=2',
      );
    });
    test('strips URL userinfo and preserves @ in paths', () {
      expect(
        redact(
          entry(url: 'https://alice:s3cret@api.example.com/v1/users/bob@co.io'),
        )['url'],
        'https://***@api.example.com/v1/users/bob@co.io',
      );
      expect(
        redact(
          entry(url: 'https://api.example.com/v1/users/bob@co.io'),
        )['url'],
        'https://api.example.com/v1/users/bob@co.io',
      );
    });

    test('masks default sensitive query and fragment parameters', () {
      expect(
        redact(
          entry(
            url: 'https://api.example.com/cb'
                '?access_token=a&api_key=b&page=2&jwt=c&sig=d'
                '#id_token=e&state=ok',
          ),
        )['url'],
        'https://api.example.com/cb?access_token=[REDACTED]&api_key=[REDACTED]'
        '&page=2&jwt=[REDACTED]&sig=[REDACTED]#id_token=[REDACTED]&state=ok',
      );
      expect(
        redact(
          entry(url: 'https://api.example.com/cb#access_token=secret'),
        )['url'],
        'https://api.example.com/cb#access_token=[REDACTED]',
      );
      expect(
        redact(
          entry(url: 'https://api.example.com/docs#section-1'),
        )['url'],
        'https://api.example.com/docs#section-1',
      );
    });

    test('removes bracketed query and form parameters', () {
      final Map<String, dynamic> result = redact(
        entry(
          url: 'https://api.example.com/users'
              '?user[password]=p1&user%5Bname%5D=alice&items[0][secret]=s1',
          requestHeaders: <String, dynamic>{
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          payload: 'user[password]=p1&user[email]=a@b.com&meta[secret]=s1',
        ),
        props: <String>['user.password', 'secret'],
      );
      final Map<String, dynamic> request =
          result['request'] as Map<String, dynamic>;

      expect(
        result['url'],
        'https://api.example.com/users?user%5Bname%5D=alice',
      );
      expect(request['payload'], 'user[email]=a@b.com');
    });
  });

  group('logging contract (shared by all Gleap SDKs)', () {
    const List<List<String>> urlCases = <List<String>>[
      <String>[
        'https://user:pass@a.com/x',
        'https://***@a.com/x',
      ],
      <String>[
        'https://a.com/x?token=abc&tab=1',
        'https://a.com/x?token=[REDACTED]&tab=1',
      ],
      <String>[
        'https://a.com/x?TOKEN=abc&tab=1',
        'https://a.com/x?TOKEN=[REDACTED]&tab=1',
      ],
      <String>[
        'https://a.com/x?user%5Bpassword%5D=abc&user[name]=x',
        'https://a.com/x?user%5Bpassword%5D=[REDACTED]&user[name]=x',
      ],
      <String>[
        'https://a.com/cb#access_token=abc&state=1',
        'https://a.com/cb#access_token=[REDACTED]&state=1',
      ],
      <String>[
        'https://a.com/#/route?token=abc&x=1',
        'https://a.com/#/route?token=[REDACTED]&x=1',
      ],
      <String>[
        '/api/me?api_key=abc',
        '/api/me?api_key=[REDACTED]',
      ],
      <String>[
        'https://a.com/p@2x.png?q=x#section',
        'https://a.com/p@2x.png?q=x#section',
      ],
      <String>[
        'https://a.com/x?token=',
        'https://a.com/x?token=',
      ],
      <String>[
        'https://a.com/x?mytoken=abc',
        'https://a.com/x?mytoken=abc',
      ],
    ];

    test('urls', () {
      for (final List<String> urlCase in urlCases) {
        expect(
          GleapNetworkLogRedaction.redactUrl(urlCase[0], <String>{}),
          urlCase[1],
          reason: urlCase[0],
        );
      }
    });
  });

  test('never modifies the input entry', () {
    final Map<String, dynamic> input = entry(
      url: 'https://api.example.com/a?token=1',
      requestHeaders: <String, dynamic>{'Authorization': 'Bearer abc'},
      payload: '{"password":"p1"}',
    );
    final String before = jsonEncode(input);

    redact(input, props: <String>['password', 'token']);

    expect(jsonEncode(input), before);
  });

  test('normalizeList trims, drops empty values and dedupes', () {
    expect(
      GleapNetworkLogRedaction.normalizeList(
        <dynamic>[' token ', 'TOKEN', '', null, 'password'],
      ),
      <String>['token', 'password'],
    );
  });

  group('GleapNetworkLogStore', () {
    GleapNetworkLogStore store() => GleapNetworkLogStore(
          push: (_) async {},
          canPush: () => false,
        );

    test('redacts entries when they are added', () {
      final GleapNetworkLogStore logs = store()
        ..setPropsToIgnore(<String>['password']);
      logs.add(entry(payload: '{"password":"p1","a":1}'));
      logs.add(entry(url: 'https://api.gleap.io/bugs'));

      expect(logs.entries, hasLength(1));
      expect(logs.entries.single['request']['payload'], '{"a":1}');
    });

    test('settings changed later apply to buffered entries', () {
      final GleapNetworkLogStore logs = store();
      logs.add(entry(
        url: 'https://api.example.com/a?token=1',
        payload: '{"password":"p1","a":1}',
      ));
      logs.add(entry(url: 'https://internal.example.com/metrics'));

      logs.setPropsToIgnore(<String>['password', 'token']);
      logs.setBlacklist(<String>['internal.example.com']);

      expect(logs.entries, hasLength(1));
      expect(logs.entries.single['url'], 'https://api.example.com/a');
      expect(logs.entries.single['request']['payload'], '{"a":1}');
    });

    test('replaceAll redacts the attached entries too', () async {
      final List<List<Map<String, dynamic>>> pushed =
          <List<Map<String, dynamic>>>[];
      final GleapNetworkLogStore logs = GleapNetworkLogStore(
        push: (List<Map<String, dynamic>> networkLogs) async {
          pushed.add(networkLogs);
        },
      );

      await logs.replaceAll(<Map<String, dynamic>>[
        entry(requestHeaders: <String, dynamic>{'cookie': 'sid=1'}),
        entry(url: 'https://gleap.ai/x'),
      ]);

      expect(pushed, hasLength(1));
      expect(pushed.single, hasLength(1));
      expect(pushed.single.single['request']['headers'], <String, dynamic>{
        'cookie': '[REDACTED]',
      });
    });

    test('flushPending pushes held-back entries right away, else nothing',
        () async {
      final List<List<Map<String, dynamic>>> pushed =
          <List<Map<String, dynamic>>>[];
      final GleapNetworkLogStore logs = GleapNetworkLogStore(
        push: (List<Map<String, dynamic>> networkLogs) async {
          pushed.add(networkLogs);
        },
        pushDelay: const Duration(hours: 1),
      );

      await logs.flushPending();
      expect(pushed, isEmpty);

      logs.add(entry(url: 'https://api.example.com/held-back'));
      await logs.flushPending();

      expect(pushed, hasLength(1));
      expect(pushed.single.single['url'], 'https://api.example.com/held-back');

      // Everything was handed over: nothing to push.
      await logs.flushPending();
      expect(pushed, hasLength(1));
    });

    test('ignores new entries while disabled and keeps the logged ones',
        () async {
      final GleapNetworkLogStore logs = store();
      expect(logs.enabled, isTrue);

      logs.add(entry(url: 'https://api.example.com/before'));
      logs.setEnabled(false);
      logs.add(entry(url: 'https://api.example.com/while-stopped'));
      await logs.replaceAll(<Map<String, dynamic>>[
        entry(url: 'https://api.example.com/attached-while-stopped'),
      ]);

      expect(logs.entries.map((Map<String, dynamic> e) => e['url']),
          <String>['https://api.example.com/before']);

      logs.setEnabled(true);
      logs.add(entry(url: 'https://api.example.com/after'));

      expect(logs.entries.map((Map<String, dynamic> e) => e['url']),
          <String>[
            'https://api.example.com/before',
            'https://api.example.com/after',
          ]);
    });
    test('fails closed by dropping entries that throw during reapply', () {
      final GleapNetworkLogStore logs = store();
      logs.add(
        entry(
          url: 'https://api.example.com/bad',
          requestHeaders: <String, dynamic>{
            'Content-Type': _ThrowingHeaderValue(),
          },
          payload: '{"password":"p1"}',
        ),
      );
      logs.add(
        entry(
          url: 'https://api.example.com/good',
          payload: '{"password":"p2","ok":1}',
        ),
      );

      logs.setPropsToIgnore(<String>['password']);

      expect(logs.entries, hasLength(1));
      final Map<String, dynamic> buffered = logs.entries.single;
      final Map<String, dynamic> request =
          buffered['request'] as Map<String, dynamic>;
      expect(buffered['url'], 'https://api.example.com/good');
      expect(request['payload'], '{"ok":1}');
    });

    test('fails closed by dropping entries that throw during replaceAll',
        () async {
      final GleapNetworkLogStore logs = store()
        ..setPropsToIgnore(<String>['password']);

      await logs.replaceAll(<Map<String, dynamic>>[
        entry(
          url: 'https://api.example.com/bad',
          requestHeaders: <String, dynamic>{
            'Content-Type': _ThrowingHeaderValue(),
          },
          payload: '{"password":"p1"}',
        ),
        entry(
          url: 'https://api.example.com/good',
          payload: '{"password":"p2","ok":1}',
        ),
      ]);

      expect(logs.entries, hasLength(1));
      final Map<String, dynamic> buffered = logs.entries.single;
      final Map<String, dynamic> request =
          buffered['request'] as Map<String, dynamic>;
      expect(buffered['url'], 'https://api.example.com/good');
      expect(request['payload'], '{"ok":1}');
    });
  });

  group('Gleap.startNetworkLogging / stopNetworkLogging', () {
    GleapNetworkLog log(String url) => GleapNetworkLog(
          type: 'GET',
          url: url,
          date: DateTime.utc(2026, 9, 29),
          duration: 5,
          success: true,
        );

    tearDown(() async {
      await Gleap.startNetworkLogging();
      Gleap.debugClearNetworkLogs();
    });

    test('logNetworkRequest is accepted by default', () {
      Gleap.logNetworkRequest(log('https://api.example.com/default'));

      expect(Gleap.debugNetworkLogs.single['url'],
          'https://api.example.com/default');
    });

    test('stop ignores new requests until start, logged ones stay', () async {
      Gleap.logNetworkRequest(log('https://api.example.com/before'));
      await Gleap.stopNetworkLogging();
      Gleap.logNetworkRequest(log('https://api.example.com/while-stopped'));

      expect(Gleap.debugNetworkLogs.map((Map<String, dynamic> e) => e['url']),
          <String>['https://api.example.com/before']);

      await Gleap.startNetworkLogging();
      Gleap.logNetworkRequest(log('https://api.example.com/after'));

      expect(Gleap.debugNetworkLogs.map((Map<String, dynamic> e) => e['url']),
          <String>[
            'https://api.example.com/before',
            'https://api.example.com/after',
          ]);
    });
  });
}

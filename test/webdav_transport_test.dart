// A bounded DAV fixture exercises real Request objects and scoped credentials.
// Successful directory reads never grant write permission.
// No production servers or local accounts are touched.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/database/sync_ledger.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_listing.dart';
import 'package:qinghui_tasks/data/sync/webdav_wire.dart';

const writer = '9d8409bb-f22e-477c-984e-37b2ce926b47';
WebDavConfig config({
  String? address,
  String user = 'account',
  String dir = '清辉 + 100%',
}) => WebDavConfig(
  address: address ?? 'https://dav.example.org:5006/proxy/data/',
  username: user,
  directory: dir,
);
String entry(
  String href, {
  bool folder = false,
  String tag = '"1"',
  int status = 200,
}) =>
    '<d:response><d:href>$href</d:href><d:propstat><d:prop><d:resourcetype>${folder ? '<d:collection/>' : ''}</d:resourcetype><d:getetag>$tag</d:getetag></d:prop><d:status>HTTP/1.1 $status Result</d:status></d:propstat></d:response>';
String listing(String content) =>
    '<d:multistatus xmlns:d="DAV:">$content</d:multistatus>';
void main() {
  test('normalized DAV directory cannot resolve outside the supplied base', () {
    for (final d in [
      ' ../outside',
      '/ .. /a',
      'a/.. ',
      ' %2e%2e/a',
      '/ ./b',
      ' /%252e%252e /a',
    ]) {
      expect(() => config(dir: d), throwsA(isA<S3Error>()), reason: d);
    }
    expect(config(dir: ' /我的 文件/ ').target.pathSegments, [
      'proxy',
      'data',
      '我的 文件',
      '',
    ]);
  });
  test(
    'DAV address preserves proxy path, literal spaces, plus, percent and account scope',
    () {
      final c = config();
      expect(c.target.pathSegments, ['proxy', 'data', '清辉 + 100%', '']);
      expect(c.target.port, 5006);
      expect(
        c.source,
        config(
          address: 'https://DAV.example.org:5006/proxy/data',
          dir: '/清辉 + 100%/',
        ).source,
      );
      expect(c.source, isNot(config(user: 'Account').source));
      for (final url in [
        'http://dav.example.org',
        'https://u:p@dav.example.org',
        'https://dav.example.org/a/../b',
        'https://dav.example.org/%252e%252e/b',
        'https://dav.example.org/%2F',
        'https://dav.example.org/x?query',
        'https://dav.example.org/#f',
      ]) {
        expect(() => config(address: url), throwsA(isA<S3Error>()));
      }
    },
  );
  test(
    '304 only reuses intact same-object cache after a conditional GET',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final ledger = SyncLedger(db.raw), c = config();
      final key = c.slotKey(writer);
      const body = '{"sample":1}';
      ledger.put(
        c.source,
        'cache:$key',
        jsonEncode({'tag': '"known"', 'hash': s3Hash(body), 'body': body}),
      );
      var calls = 0;
      final wire = WebDavWire(
        c,
        'fixture',
        ledger: ledger,
        client: MockClient((req) async {
          if (req.method == 'PROPFIND') {
            return http.Response.bytes(
              utf8.encode(
                listing(
                  entry(req.url.path, folder: true) + entry(key, tag: ''),
                ),
              ),
              207,
            );
          }
          calls++;
          if (calls == 1) expect(req.headers['if-none-match'], '"known"');
          return http.Response(
            '',
            304,
            headers: {
              'etag': '"known"',
              'Location': 'https://outside.example.org/',
            },
          );
        }),
      );
      await wire.list();
      expect(await wire.read(key), body);
      ledger.put(c.source, 'cache:$key', null);
      await expectLater(wire.read(key), throwsA(isA<S3Error>()));
      expect(calls, 2);
    },
  );
  test('mixed propstat responses never hide an incomplete resource', () {
    final url = config().target;
    final self = entry(url.path, folder: true);
    final slot = entry('$writer.json');
    final optional = slot.replaceAll(
      '</d:response>',
      '<d:propstat><d:prop><d:quota/></d:prop><d:status>HTTP/1.1 404 Missing</d:status></d:propstat></d:response>',
    );
    expect(
      parseDavListing(
        listing(self + optional),
        url,
        children: true,
      ).keys.single,
      '$writer.json',
    );
    for (final other in [
      slot + slot,
      entry('../escape'),
      entry('https://other.example.org/a'),
      entry('sub/child'),
      entry('denied', status: 403),
    ]) {
      expect(
        () => parseDavListing(listing(self + other), url, children: true),
        throwsA(isA<S3Error>()),
      );
    }
  });
  test(
    'test connection is read-only, no redirect, forbidden is never an empty remote',
    () async {
      for (final code in [207, 301, 401, 403, 429, 507]) {
        final requests = <http.Request>[];
        final wire = WebDavWire(
          config(),
          'test password',
          client: MockClient((req) async {
            requests.add(req);
            expect(req.followRedirects, isFalse);
            expect(
              req.headers['authorization'],
              'Basic ${base64Encode(utf8.encode("account:test password"))}',
            );
            return http.Response.bytes(
              utf8.encode(listing(entry(req.url.path, folder: true))),
              code,
              headers: {'location': 'https://other.example.org/'},
            );
          }),
        );
        if (code == 207) {
          expect(await wire.list(), isEmpty);
        } else {
          await expectLater(wire.list(), throwsA(isA<S3Error>()));
        }
        expect(
          requests.every(
            (r) => r.method == 'PROPFIND' && r.url.host == 'dav.example.org',
          ),
          isTrue,
        );
        expect(requests, isNotEmpty);
      }
    },
  );
}

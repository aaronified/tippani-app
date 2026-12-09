import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/settings/address_parts.dart';

void main() {
  group('joining the parts into the address', () {
    test('HTTPS with no port is just the host, as behind Caddy', () {
      const p = AddressParts(host: 'abs.example.net', https: true);
      expect(p.address, 'https://abs.example.net');
    });

    test('plain HTTP with no port is just the host', () {
      const p = AddressParts(host: 'nas.lan', https: false);
      expect(p.address, 'http://nas.lan');
    });

    test('a port is added, with HTTPS or without', () {
      expect(
        const AddressParts(host: 'nas', port: '8443', https: true).address,
        'https://nas:8443',
      );
      expect(
        const AddressParts(
          host: '192.168.0.75',
          port: '3014',
          https: false,
        ).address,
        'http://192.168.0.75:3014',
      );
    });

    test('the port the scheme already means adds nothing', () {
      expect(
        const AddressParts(host: 'a.b', port: '443', https: true).address,
        'https://a.b',
      );
      expect(
        const AddressParts(host: 'a.b', port: '80', https: false).address,
        'http://a.b',
      );
      // 443 on plain http is a real port
      expect(
        const AddressParts(host: 'a.b', port: '443', https: false).address,
        'http://a.b:443',
      );
    });

    test('a path the service is under is kept, with a slash in front', () {
      expect(
        const AddressParts(host: 'a.b', basePath: 'abs').address,
        'https://a.b/abs',
      );
      expect(
        const AddressParts(host: 'a.b', basePath: '/abs/').address,
        'https://a.b/abs',
      );
    });

    test('an IPv6 address is bracketed', () {
      expect(
        const AddressParts(host: '::1', port: '8080', https: false).address,
        'http://[::1]:8080',
      );
    });

    test('no address while the host or the port cannot be used', () {
      expect(const AddressParts().address, isNull);
      expect(const AddressParts(host: 'bad host').address, isNull);
      expect(const AddressParts(host: 'a.b', port: 'x').address, isNull);
      expect(const AddressParts(host: 'a.b', port: '0').address, isNull);
      expect(const AddressParts(host: 'a.b', port: '70000').address, isNull);
      expect(const AddressParts(host: 'https://a.b').address, isNull);
    });

    test('the host is lower case in the address', () {
      expect(
        const AddressParts(host: 'ABS.Example.NET').address,
        'https://abs.example.net',
      );
    });
  });

  group('splitting what was typed, pasted or stored', () {
    test('a whole address fills the host, the port and the switch', () {
      expect(
        AddressParts.parse('http://192.168.0.75:3015'),
        const AddressParts(host: '192.168.0.75', port: '3015', https: false),
      );
      expect(
        AddressParts.parse('https://abs.example.net'),
        const AddressParts(host: 'abs.example.net', https: true),
      );
      expect(
        AddressParts.parse('https://nas:8443'),
        const AddressParts(host: 'nas', port: '8443', https: true),
      );
    });

    test('with no scheme the switch the reader had is kept', () {
      expect(AddressParts.parse('nas.lan:8124', https: false).https, isFalse);
      expect(AddressParts.parse('nas.lan:8124', https: true).https, isTrue);
      expect(AddressParts.parse('nas.lan:8124').port, '8124');
      expect(AddressParts.parse('nas.lan').host, 'nas.lan');
    });

    test('upper case, spaces and a trailing slash are tidied', () {
      final p = AddressParts.parse('  HTTPS://ABS.Example.NET:8443/  ');
      expect(p.host, 'abs.example.net');
      expect(p.port, '8443');
      expect(p.https, isTrue);
      expect(p.basePath, '');
    });

    test('a path is kept as the URL base and a query is dropped', () {
      final p = AddressParts.parse('https://a.b/abs/?x=1#top');
      expect(p.basePath, '/abs');
      expect(p.host, 'a.b');
    });

    test('a user name or password in the address is dropped', () {
      final p = AddressParts.parse('https://aro:secret@a.b:9000');
      expect(p.host, 'a.b');
      expect(p.port, '9000');
      expect(p.address, 'https://a.b:9000');
      expect(p.toString(), isNot(contains('secret')));
    });

    test('an IPv6 address with brackets and a port', () {
      final p = AddressParts.parse('http://[fe80::1]:3014');
      expect(p.host, 'fe80::1');
      expect(p.port, '3014');
      expect(p.https, isFalse);
      expect(p.address, 'http://[fe80::1]:3014');
    });

    test('a bare IPv6 address is a host with no port', () {
      final p = AddressParts.parse('fe80::1');
      expect(p.host, 'fe80::1');
      expect(p.port, '');
    });

    test('a scheme this app cannot use is kept so the form can say so', () {
      final p = AddressParts.parse('ftp://a.b');
      expect(p.address, isNull);
    });

    test('nothing typed is an empty form that keeps the switch', () {
      expect(
        AddressParts.parse('   ', https: false),
        const AddressParts(https: false),
      );
    });

    test('a port that is not a number is kept as typed and refused', () {
      final p = AddressParts.parse('a.b:80a');
      expect(p.port, '80a');
      expect(p.portIsValid, isFalse);
      expect(p.address, isNull);
    });
  });

  group('round trips', () {
    const addresses = [
      'https://abs.example.net',
      'http://192.168.0.75:3015',
      'https://nas:8443',
      'http://nas.lan',
      'https://a.b/abs',
      'http://[::1]:8080',
      'http://localhost:8080',
    ];
    for (final a in addresses) {
      test('$a splits and joins back to itself', () {
        expect(AddressParts.parse(a).address, a);
      });
    }

    test(
      'the implied port is dropped on the way round, to the same address',
      () {
        expect(AddressParts.parse('https://a.b:443').address, 'https://a.b');
        expect(AddressParts.parse('http://a.b:80').address, 'http://a.b');
      },
    );
  });

  group('what counts as a pasted address', () {
    test('a scheme, a path, a space or one colon is more than a host', () {
      expect(AddressParts.isComposite('https://a.b'), isTrue);
      expect(AddressParts.isComposite('a.b:3014'), isTrue);
      expect(AddressParts.isComposite('a.b/abs'), isTrue);
      expect(AddressParts.isComposite('a.b c'), isTrue);
    });

    test('a plain host, and a bare IPv6 address, are not', () {
      expect(AddressParts.isComposite('abs.example.net'), isFalse);
      expect(AddressParts.isComposite('192.168.0.75'), isFalse);
      expect(AddressParts.isComposite('fe80::1'), isFalse);
    });
  });
}

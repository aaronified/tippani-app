/// A service address as the arr-style forms ask for it: a host, an optional port, a switch for HTTPS, and, rarely, a path
/// the service lives under (ADR-0078). It is the same address the app has always sent, only asked for in parts.
///
/// The owner's words, 9 December 2026: "The app should ask the same questions that the arr does", "if i use the caddy
/// https path, there is NO PORT", and that the port is optional but still there for someone whose HTTPS is on a port.
/// So an empty port adds nothing: `https://abs.example.net` behind a proxy, `http://192.168.0.75:3014` on the home network.
///
/// Pure Dart, so every shape of address is tested both ways.
library;

/// What a form asks for, and what the address it makes is.
class AddressParts {
  const AddressParts({
    this.host = '',
    this.port = '',
    this.https = true,
    this.basePath = '',
  });

  /// A name or an address, with no scheme, port or path. An IPv6 address has no brackets here.
  final String host;

  /// Digits, or empty for none. Kept as typed so a wrong one can be said, not lost.
  final String port;
  final bool https;

  /// The path the service is under (`/abs`), or empty. Starts with a slash when there is one.
  final String basePath;

  static final _scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.\-]*)://');
  static final _digits = RegExp(r'^[0-9]+$');
  static final _hostChars = RegExp(r'^[A-Za-z0-9._\-]+$');
  static final _ipv6Chars = RegExp(r'^[0-9A-Fa-f:.]+$');

  /// Splits what a reader typed or pasted, or what is stored, into its parts. [https] is the switch the reader had, kept
  /// when the text names no scheme. Anything after the host and port that is not a path (a query, a fragment) is dropped,
  /// and so is a user name or password written into the address: a credential has no place in a saved address.
  static AddressParts parse(String raw, {bool https = true}) {
    var text = raw.trim();
    if (text.isEmpty) return AddressParts(https: https);
    var secure = https;
    final m = _scheme.firstMatch(text);
    if (m != null) {
      final scheme = m.group(1)!.toLowerCase();
      if (scheme == 'https') {
        secure = true;
      } else if (scheme == 'http') {
        secure = false;
      } else {
        // not an address this app can use: keep the text so the form can say so
        return AddressParts(host: text, https: https);
      }
      text = text.substring(m.end);
    }
    var cut = text.length;
    for (final c in ['/', '?', '#']) {
      final i = text.indexOf(c);
      if (i >= 0 && i < cut) cut = i;
    }
    var authority = text.substring(0, cut);
    var path = '';
    if (cut < text.length && text[cut] == '/') {
      final q = text.indexOf(RegExp(r'[?#]'), cut);
      path = text.substring(cut, q < 0 ? text.length : q);
    }
    final at = authority.lastIndexOf('@');
    if (at >= 0) authority = authority.substring(at + 1);
    var host = authority;
    var port = '';
    if (authority.startsWith('[')) {
      final end = authority.indexOf(']');
      if (end > 0) {
        host = authority.substring(1, end);
        final rest = authority.substring(end + 1);
        if (rest.startsWith(':')) port = rest.substring(1);
      }
    } else if (':'.allMatches(authority).length == 1) {
      final i = authority.indexOf(':');
      host = authority.substring(0, i);
      port = authority.substring(i + 1);
    }
    while (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path == '/') path = '';
    return AddressParts(
      host: host.toLowerCase(),
      port: port.trim(),
      https: secure,
      basePath: path,
    );
  }

  /// True when [text] holds more than a host: a scheme, a port, a path or a space. A form splits such text into its fields.
  static bool isComposite(String text) {
    final t = text.trim();
    if (t.contains('://') || t.contains('/') || t.contains(' ')) return true;
    return ':'.allMatches(t).length == 1;
  }

  /// The port as a number, null for none, or -1 when what is typed is not a port.
  int? get portNumber {
    final p = port.trim();
    if (p.isEmpty) return null;
    if (!_digits.hasMatch(p)) return -1;
    final n = int.tryParse(p);
    if (n == null || n < 1 || n > 65535) return -1;
    return n;
  }

  /// True when the host is a name or an address this app can put in a URL.
  bool get hostIsValid {
    final h = host.trim();
    if (h.isEmpty) return false;
    if (h.contains(':')) return _ipv6Chars.hasMatch(h);
    return _hostChars.hasMatch(h);
  }

  bool get portIsValid => portNumber != -1;

  /// The address to send, or null while the host or port is not usable. An empty port adds nothing, and so does the port
  /// the scheme already means (443 with HTTPS, 80 without), which is the same address.
  String? get address {
    if (!hostIsValid || !portIsValid) return null;
    final h = host.trim().toLowerCase();
    final n = portNumber;
    final scheme = https ? 'https' : 'http';
    final implied = https ? 443 : 80;
    final hostText = h.contains(':') ? '[$h]' : h;
    final portText = n == null || n == implied ? '' : ':$n';
    var path = basePath.trim();
    if (path.isNotEmpty && !path.startsWith('/')) path = '/$path';
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return '$scheme://$hostText$portText$path';
  }

  /// The same parts with some fields changed.
  AddressParts copyWith({
    String? host,
    String? port,
    bool? https,
    String? basePath,
  }) => AddressParts(
    host: host ?? this.host,
    port: port ?? this.port,
    https: https ?? this.https,
    basePath: basePath ?? this.basePath,
  );

  @override
  bool operator ==(Object other) =>
      other is AddressParts &&
      other.host == host &&
      other.port == port &&
      other.https == https &&
      other.basePath == basePath;

  @override
  int get hashCode => Object.hash(host, port, https, basePath);

  @override
  String toString() => 'AddressParts($address)';
}

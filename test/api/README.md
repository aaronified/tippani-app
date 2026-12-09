# test/api

Tests for `lib/api`.

- `grimmory_gateway_test.dart`: the Grimmory routes as the app calls them, through a mock HTTP client.
- `abs_gateway_test.dart`: the Audiobookshelf routes as the app calls them, through a mock HTTP client.
- `cache_first_test.dart`: a screen draws the kept copy first, then the server's answer.
- `offline_cache_test.dart`: what the phone keeps of server answers.
- `offline_writes_test.dart`, `offline_writes_wire_test.dart`: queued writes, with a fake and over a real loopback connection.
- `ratings_write_test.dart`: a rating of a book or its audiobook sent to the server, kept when there is none, refused in its words, and not sent to a server without the `ratings` feature (ADR-0075).

# lib/library

The app's own library of works and quotes, kept on the phone, and the plain-Dart rules that work on it. Nothing here draws a screen; the screens are in [lib/screens](../screens).

| File | What it holds |
|---|---|
| `models.dart` | `Work`, `WorkDetails`, `Quote`, `Board` and the other records the library keeps. |
| `library_store.dart` | The SQLite store: capture, browse, search, edit, tag. Everything the app does with no server reads and writes this. |
| `work_rating.dart` | The two ratings of a work (the book's and the audiobook's), the ones inherited from Grimmory or Audiobookshelf, the file types the server names, and the reading of a server answer into them. Pure. ADR-0075. |
| `works_index.dart` | Every work by title, read once and shared by all screens until a work is written. |
| `work_filters.dart` | The Library and Catalogue filters (form, state, era, rating, kind), their counts, the lenses, and how a choice is kept. Pure. ADR-0074, and ADR-0075 for the file types and the rating scope. |
| `work_stacks.dart` | Works of one series piled into a stack on a shelf: a show's episodes, a book's parts, a series on the switch (ADR-0040, ADR-0120). |
| `filing.dart` | How a name files on a shelf: what the sort goes by and what the A–Z rail says, so the two agree (ADR-0129). |
| `work_order.dart` | Ordering and grouping of a work's quotes in reading order. |
| `work_keeper.dart` | Keeps covers and details on the phone so a shelf reads with no server. |
| `duplicates.dart`, `dismissed_duplicates.dart` | Finding works held twice, and the groups the reader said are not duplicates. |
| `search_match.dart` | Where a search matched, so a result can say why it is there. |
| `quote_chips.dart`, `quote_text.dart` | The people on a quote, and the one-line source of a quote. |
| `kind_fields.dart` | What kind of thing a standalone quote is. |
| `suggestions.dart` | Which characters to offer for a work, including its series. |
| `bulk_ops.dart` | Drafts of quotes and works, so an edit starts from what exists. |
| `cover_cache.dart` | Where a work's cover comes from (disk or server) and what size to ask for. |
| `poster.dart` | How a picture is framed in a box that is not its shape. |
| `library_backup.dart`, `markdown_export.dart` | The app's own backup, and the library as Tippani Markdown for the server's importer. |
| `share_format.dart` | The ways a quote or work can be shared. |
| `follow_library.dart` | A load that never runs twice at once. |

Tests are in [test/library](../../test/library).

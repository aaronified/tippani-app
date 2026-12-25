# ADR-0153: The server's own sentences are said in the reader's language by matching their words

- **Status:** Accepted and built (issue #416). The Bengali written for it is not yet reviewed. **Not verified on a phone.**

## Decision

1. **The app tells the server's sentences by their words.** The server writes why something failed, and what a Grimmory
   run did, as finished English. `lib/l10n/server_words.dart` holds a list of tokens whose English is one such sentence,
   with a `{name}` where the server fills something in, and shows the token's words in the app's language. The web does
   the same for lookups and checks, and the app takes the web's tokens for those.
2. **A run's summary is read clause by clause**, so a clause the app does not know stays in English and the rest do not.
3. **Words it does not know are shown as written**, as are the parts the server takes from elsewhere: a title, a host,
   a database's own error.
4. **It covers** why a lookup or a check failed, the Grimmory and Audiobookshelf screens, Grimmory's database login, a
   speech model's download, and the Grimmory run summary. `ServerException.detail` and "What the server said" keep the
   server's own words.

## Why not

- **A change to the server, sending a key and its values beside each sentence.** It reaches every sentence and does not
  break when one is reworded, but it needs a new server before the reader sees anything, and the app would still need
  this for older ones. If the server comes to send keys, they replace the matching.
- **Showing the app's own general sentence in Bengali instead.** The reader would lose why it failed.

## Consequences

A sentence the server rewords, or a new one, shows in English until its token's English follows. Nothing checks this
against the server: `test/l10n/server_words_test.dart` holds copies of the sentences.

Job logs, the jobs list, and the other screens that show the server's refusal as sent are not covered.

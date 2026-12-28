# ADR-0161: The car has two tabs, Downloads and one list of the Library, with a poster on every book

- **Status:** Accepted and built. **Not verified on a head unit.** Replaces the tabs and folders of the browse tree, and changes points 1, 2, 4 and 6 of
  [ADR-0084](ADR-0084-Android-Autos-Folders-Answer-Within-A-Few-Seconds-And-Keep-Loading-Behind.md).

The owner: *"Also, android auto should directly open the downloads. A \"library\" option will be given which will say \"connecting\" and will show all books
if and when connected. And in these lists, the poster must be shown."*

## Decision

1. **Two tabs, Downloads first**, so it is what opens. The root needs no network and is the same online or off. Continue, Recent, Libraries and the Authors,
   Series, Collections and Discovery folders are gone, with their settings (`auto.drawdownLimit`, `auto.seriesAscending`), which nothing ever set. A search
   answers books only. "Play my audiobook" still takes the latest book in progress, and the resume row is unchanged.
2. **Library is one list** of every book of every book library, sorted by title, with no first-letter folders.
3. **Its books come from a server that has answered.** No copy is kept on disk and none answers when a call fails. While the server is being asked the one row
   says "Connecting…"; when it cannot be had the row says why (no signal, Tippani unreachable, Audiobookshelf unreachable, sign in on your phone).
4. **A list opened before in this run is shown again at once** and checked behind it (ADR-0084), but not with no signal, and the copy is dropped when a call
   fails or the network changes.
5. **A change of network tries again.** The phone's `ConnectivityManager` callback forgets the gateway's "not in use" answer, drops the copy and tells the
   car, which asks again. Nothing polls and no timer wakes. A server that comes back with no change of network is tried the next time Library is opened.
6. **A reason just told is the answer to the ask that follows it** (5 seconds). Telling the car makes it ask again, and a call that fails slower than the 2.5
   second budget would otherwise be tried and announced over and over while the folder stayed open.
7. **A long list is cut into rows of 250.** Android Auto reads the tree through Media3's legacy path, which in 1.8.0 cuts an answer at 256 KB
   (`MediaUtils.truncateListBySize`) and says nothing; a row is about 600 to 900 bytes, so a flat list of thousands would stop at a few hundred books. The
   first 250 are the list; rows at its foot, "Books 251 to 500" and so on with the first title under each, hold the rest in the same order.
8. **Every book row carries the address this app serves its poster at** (`content://<app>.artwork/cover/<id>`): the car can open neither a file in the app's
   folder nor an address it cannot sign in to. The player and the widget keep the cover's own address, as before.
9. **The provider fetches a cover it does not have, for a listed book only.** It is open to other apps, so an id it is merely asked for calls no server. The
   fetch has 8 seconds, writes a small copy under `cacheDir` and nowhere else, so the poster kept for the book being continued is not replaced.

## Rejected

- **One answer with every book.** Silently short, as above.
- **First-letter folders.** The owner asked for the books in one list.
- **Keeping the last Library on disk.** It would show books the server has not been reached for.

## Costs

- Past 250 books the rest are one press away, at the foot of the list, where a car that limits a list while moving may not reach.
- A large library takes a request per 500 books, each time it is read afresh.
- A cover that cannot be had is asked for again the next time the car shows the row.

## Not verified

There was no head unit. To check: the car opens on Downloads; Library says "Connecting…" and fills by itself; posters show in both lists; the last row of a
long list opens the next books; losing and regaining the network changes the Library by itself. The row size in point 7 is worked out from Media3's source,
not measured on a device.

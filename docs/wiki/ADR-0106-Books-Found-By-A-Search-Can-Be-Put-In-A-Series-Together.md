# ADR-0106: Books found by a search can be put in a series together

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built, in part. The owner, 14 December 2026: "i also want to be able to search books in the board search and add them to a series if i want."

**What was decided.** The reader searches the Library, long-presses a result, selects more, and presses **Add to a series…** in the selection bar (books only). A dialog asks for the series name and offers the names the library already has. Each selected book not already in that series is given the next number after the highest one the series holds, on the server and on the phone, as Accept on the Series tab does. 

**Rejected.** A new Series screen: the Library's search and selection already do the finding. Numbering by the order the books were picked: the list's own order is what the reader sees.

**Not done.** Searching online from a series is [ADR-0107](ADR-0107-A-Series-Has-A-Plus-That-Searches-The-Library-Then-Online.md), which also lets this work for a book the server does not hold yet.

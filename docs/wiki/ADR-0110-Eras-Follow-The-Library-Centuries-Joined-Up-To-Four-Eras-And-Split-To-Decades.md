# ADR-0110: Eras follow the library: centuries, joined up to four eras, split to decades

- **Status:** Accepted. The owner, 16 December 2026: "The eras, like ancient, medieval should also note their date range in bracket. And what is 'to 1949'? … the era groupings should be dynamic and based on the library counts." Then: "Anchor bands should be each century, before and after 1 CE. and then merge / split as needed. merges will go till ancient, medieval, early modern, and modern. splits will go till decades."

## Decision

1. **Every century is a band to begin with.** 1800 to 1899 is "1800s"; 1 to 99 is the first; before 1 CE they count back (-100 to -1 is the first century BCE). There is no year 0.
2. **A band with fewer than 3 works joins its neighbour with fewer works**, never across an edge of Ancient (before 500), Medieval (500 to 1499), Early modern (1500 to 1799) or Modern (1800 on). If a whole era comes down to one joined band it is the era, named with its years in brackets.
3. **A single century with more than 24 works is cut into decades**, and thin decades join within it. Decades are the finest split.
4. **The bounds come from the whole library**, so the groups, the Era filter bars and the saved filter agree. A saved filter keeps the years, not a name, so a later re-split does not lose it.
5. A band is named by its years: "1800s", "1950s", "1500–1699", "100–1 BCE"; only the four eras have names.

## Why not

The old seven fixed steps (ending in "To 1949", which meant 1900 to 1949) put every work of a small library in one or two bars and gave a big library no finer view of its crowded century.

## Consequences

The heading for the same work can change as the library grows. The Era filter bars are as many as the library needs, not seven.

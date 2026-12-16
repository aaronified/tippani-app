# ADR-0111: Every cover and detail is kept on the phone unless the reader turns it off

- **Status:** Accepted. The owner, 16 December 2026: "and cache all covers and metadata in the app (add a setting for this as well)." Builds on [ADR-0022](ADR-0022-Everything-Reads-Offline-And-Changes-Wait-For-The-Server.md), which keeps what a shelf and a work page draw.

## Decision

1. A setting, **Keep every cover and detail on this phone** (Settings, Servers and sync), is **on by default**.
2. On: a sync keeps every work's shelf-sized cover, its full-size original and its details and cast, with no limit on how many in one run. Off: the earlier behaviour, shelf-sized covers and details about sixty requests a sync, the rest following at later syncs.
3. Details are still read again after fourteen days either way.

## Cost

A large library downloads every original once. The switch is there for a phone with little room or a metered connection.

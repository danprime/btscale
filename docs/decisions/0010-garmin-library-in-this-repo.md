---
title: "0010: Keep the Garmin library here, using BOOKOO's own protocol"
date: 2026-12-27
status: accepted
---

# 0010: Keep the Garmin library here, using BOOKOO's own protocol

## Context

The owner wants to read the scale and send tare, start and stop from a Garmin watch (Fenix 6). The original brief asked for the standard Bluetooth Weight Service (`0x181D`) and for use in a watch face.

## Decision

- Build a Connect IQ library (a Monkey Barrel) and a small demo watch app, in `garmin/` in this repo.
- Support only the BOOKOO protocol, in grams.
- Exclude `garmin/` from the published site.

## Alternatives

- The standard Weight Service: the BOOKOO doesn't use it, and it has no tare, start or stop.
- A separate repo: keeps toolchains apart, but the owner preferred one place, next to the protocol notes.
- A watch face: Garmin doesn't give watch faces Bluetooth access.

## Consequences

The repo now holds code that needs Garmin's SDK to build, and CI doesn't build it. The packet parser exists twice, in JavaScript and Monkey C, so a protocol fix has to be made in both.

## Links

- `garmin/README.md`
- `bookoo_protocols.md`

# lib/components/ - shared UI widgets

**Responsibility:** small, reusable, presentation-only widgets (buttons, cards, empty/error states, QR display).

## File map

```
app_scaffold.dart - AppScaffold: app bar, SafeArea, content capped at 1100 dp, 16 dp gutter
breakpoints.dart  - isWide(context): true at >= 840 dp
```

## Who calls whom

Pages -> components. Components depend on Flutter and `AppLocalizations` only; they receive data and callbacks as parameters.

## Invariants

- No controller, service or Supabase access inside a component.
- No hardcoded user-facing strings; accept text parameters or use `AppLocalizations`.
- Each component gets a widget test in test/components when it has behaviour.

## Where new behaviour goes

A widget needed by two or more screens. Single-screen widgets stay next to their page.

Size: soft limit ~400 LOC per file.

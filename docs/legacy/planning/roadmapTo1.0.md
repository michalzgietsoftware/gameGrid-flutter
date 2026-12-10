# GameGrid - Roadmap to 1.0.0

This document outlines the planned features for upcoming versions of GameGrid.

## Completed Versions

### ✅ v0.1.0 - MVP (Completed)
Core functionalities for league management:
- ✅ Authentication (Supabase Auth with email/password)
- ✅ League CRUD (create, read, delete)
- ✅ Team CRUD (create, read, update, delete with logo support)
- ✅ Double round-robin schedule generation
- ✅ Match result entry (3:0, 3:1, 3:2, 2:3, 1:3, 0:3)
- ✅ Standings calculation with volleyball scoring rules
- ✅ Database migrations with RLS and audit triggers

### ✅ v0.2.0 - Feature Enhancements (Completed)
Enhanced match management and league lifecycle:
- ✅ Set-by-set scoring (detailed match results with volleyball rules validation)
- ✅ Match detail pages with QR codes (public access)
- ✅ League lifecycle management (PLANNED → STARTED → FINISHED)
- ✅ Public leagues feature (unauthenticated access to standings)

---

## Upcoming Versions

## v0.3.0 - API & User Account Management (In Progress)

- **User Account Management**:
  - Profile page where users can change their password (`POST /api/auth/change-password`).
- **Mobile API Authentication**:
  - Dedicated endpoint (`POST /api/auth/externalLogin`) for mobile app login.
  - API Key protection (`X-API-Key`) and Rate Limiting (5 requests/min).
  - Bearer Token authentication support for all API resources.
  - Middleware enhancement for token validation via `Authorization: Bearer <token>`.
  - Documentation: `docs/api/mobile-auth.md`, `docs/api/flutter-integration-guide.md`.

## v0.4.0 - Business & Roles

- **User Roles & Monetization**:
  - Introduce a role-based access control system (e.g., League Owner, Team Manager) as a foundation for future monetization features.

## v0.5.0 - More Tournament/Leagues Formats
- **New formats for league matches**:
  - Knockout
  - Round-robin
  - Double-elimination
  - Swiss-system
  - Ladder

## v0.?.0 - Advanced Management

- **Advanced Match Management**:
  - Allow editing of submitted match results.
  - Allow manual addition/removal of matches.
- **League Editing**:
  - Allow editing of league name and season after creation.

## v0.?.0 - Feature Enhancements

- **Team Roster Management**:
  - Ability to add and manage a list of players for each team (name and number).
- **UI/UX Improvements**:
  - Introduce Dark Mode.
  - General improvements to the user interface and experience.

## v0.9.0 - i18n

## v1.0.0 - Production Release

- **Tournaments**:
  - Obsługa turniejów pucharowych i grupowych.
- **Referees**:
  - System powoływania sędziów na mecze.
- **Mobile Integration**:
  - Integracja z aplikacją mobilną dla sędziów do wprowadzania wyników na żywo.

_(Note: The roadmap is a living document and may be subject to change based on user feedback and priorities.)_

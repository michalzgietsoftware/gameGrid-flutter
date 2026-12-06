# UI Architecture for GameGrid

## 1. UI Structure Overview

The UI architecture for GameGrid is designed around a clear separation between public-facing pages for new users and a protected, feature-rich dashboard for authenticated users. The structure leverages a modern technology stack featuring Astro for the static shell and React for interactive "islands" of functionality. The visual foundation is provided by Shadcn/ui and Tailwind CSS, ensuring a consistent, responsive, and accessible user experience with built-in support for dark and light themes.

State management for server-side data is handled by TanStack Query, which simplifies data fetching, caching, and synchronization, providing a smooth experience with clear loading and error states. Client-side form validation is managed by Zod.

The core user experience for authenticated users is centered around two main views:

1.  **Dashboard**: The main landing page that provides a high-level overview of all the user's leagues.
2.  **League Details**: A comprehensive, tab-based interface for managing all aspects of a single league, including its teams, schedule, and standings.

Navigation is designed to be intuitive, with a persistent global header for access to key actions like theme switching and logging out, and contextual navigation within specific views.

## 2. View List

### Public Views

---

#### 1. Landing Page

- **View Path**: `/`
- **Main Purpose**: To introduce the application to prospective users and guide them towards registration or login.
- **Key Information**:
  - Product name and value proposition.
  - Call-to-action buttons for "Login" and "Register".
- **Key Components**: `Header`, `Button`.
- **Considerations**:
  - **UX**: The page must clearly and concisely communicate the purpose of the app.
  - **Accessibility**: All content should be easily readable and interactive elements clearly labeled.

#### 2. Login Page

- **View Path**: `/login`
- **Main Purpose**: To allow existing users to authenticate and access their dashboard.
- **Key Information**:
  - Email and password input fields.
  - "Login" button.
  - Link to the Register page.
- **Key Components**: `Card`, `Input`, `Label`, `Button`.
- **Considerations**:
  - **UX**: Provide clear, inline error messages for invalid credentials or validation failures.
  - **Accessibility**: Ensure all form fields are properly labeled and the form is navigable via keyboard.
  - **Security**: The password field must obscure input (`type="password"`).

#### 3. Register Page

- **View Path**: `/register`
- **Main Purpose**: To enable new users to create an account.
- **Key Information**:
  - Email and password input fields.
  - "Register" button.
  - Link to the Login page.
- **Key Components**: `Card`, `Input`, `Label`, `Button`.
- **Considerations**:
  - **UX**: Validate password strength and email format on the client side using Zod before submission.
  - **Accessibility**: All form controls must be accessible and keyboard-operable.

### Protected Views

---

#### 4. Dashboard

- **View Path**: `/dashboard`
- **Main Purpose**: To serve as the central hub for logged-in users, displaying all their leagues and allowing them to create new ones.
- **Key Information**:
  - A grid of cards, each representing a user-owned league.
  - A primary "Create New League" button.
  - A placeholder card for "Upcoming Matches" (future functionality).
- **Key Components**: `Grid`, `Card`, `Button`, `Dialog` (for creating a league), `Skeleton`.
- **Considerations**:
  - **UX**:
    - Display a `Skeleton` loading state while fetching leagues to prevent layout shifts.
    - Implement a clear empty state with a call-to-action if the user has no leagues.
    - League cards should be interactive, leading to the League Details view on click.
  - **Accessibility**: Cards should be focusable and provide context for screen reader users.

#### 5. League Details

- **View Path**: `/leagues/{league_id}`
- **Main Purpose**: To provide a detailed, all-in-one interface for managing a specific league.
- **Key Information**:
  - A persistent header displaying the league name and season.
  - A tabbed navigation system to switch between managing Teams, the Schedule, and the Standings.
- **Key Components**: `Tabs`, `Header`.
- **Considerations**:
  - **UX**: The persistent header ensures the user always has context. The active tab must be clearly indicated.
  - **Accessibility**: The tab component must adhere to WAI-ARIA patterns for keyboard navigation.

##### 5a. Teams Tab

- **Purpose**: To perform full CRUD operations on the teams within the league.
- **Key Information**:
  - A table listing all teams with their name and logo.
  - "Add Team" button.
  - "Edit" and "Delete" buttons for each team in the list.
- **Key Components**: `Table`, `Button`, `Dialog` (for add/edit forms), `AlertDialog` (for delete confirmation), `Toast`.
- **Considerations**:
  - **UX**: Use `Dialog` modals for adding and editing teams to avoid page reloads. Deletion requires confirmation via `AlertDialog` to prevent errors. Provide feedback on all actions with `Toast` notifications.
  - **Responsiveness**: The table should adapt to a "card per row" layout on mobile devices.

##### 5b. Schedule Tab

- **Purpose**: To generate and view the league's match schedule and input results.
- **Key Information**:
  - "Generate Schedule" button.
  - A list/table of all matches, showing date, teams, and score (if available).
  - "Add Result" button for each match that has not been played.
- **Key Components**: `Table`, `Button`, `Dialog` (for adding results), `Select`.
- **Considerations**:
  - **UX**: The "Generate Schedule" button must be disabled with an explanatory tooltip if the league has fewer than four teams. The match list should be clearly organized, potentially grouped by round.
    If matches are already scheduled, display "This will delete all scheduled matches. Continue?"
  - **Responsiveness**: The schedule table should be mobile-friendly.

##### 5c. Standings Tab

- **Purpose**: To display the automatically calculated and sorted league standings.
- **Key Information**: A table showing team rank, name, matches played, points, wins, losses, and set difference.
- **Key Components**: `Table`.
- **Considerations**:
  - **UX**: The data is read-only. The table should be clearly sorted by rank, which is determined by points, then set ratio.
  - **Responsiveness**: The standings table must be readable on mobile devices, likely adapting to a card-based layout.

## 3. User Journey Map

The primary user journey involves creating a league from scratch and managing it through its lifecycle.

1.  **Onboarding**: A new user arrives at the **Landing Page**, navigates to the **Register Page**, creates an account, and is automatically logged in and redirected to the **Dashboard**.
2.  **League Creation**: On the **Dashboard**, the user clicks "Create New League," which opens a `Dialog`. They fill in the league name and season and submit. The app then navigates them to the **League Details** page for the new league.
3.  **Team Management**: On the **League Details** page, the "Teams" tab is active by default. The user adds multiple teams using the "Add Team" `Dialog`.
4.  **Schedule Generation**: The user switches to the "Schedule" tab. Seeing that they have enough teams, they click "Generate Schedule." The system processes this, and the page updates to display the full match list.
5.  **Result Entry**: As games are played, the user returns to the "Schedule" tab and clicks "Add Result" for a given match. A `Dialog` appears where they input the final score.
6.  **Tracking Progress**: After entering a result, the user navigates to the "Standings" tab to see the updated league table, which automatically reflects the new match data.
7.  **Logout**: From any protected page, the user can click the user menu in the global header and select "Logout" to end their session.

## 4. Layout and Navigation Structure

- **Global Layout**: A single, persistent layout component wraps all authenticated views.
  - **Header**: A global header is always visible on protected pages. It contains:
    - Application Logo (links to Dashboard).
    - Dark/Light Mode Toggle.
    - User Dropdown Menu (displays user email and contains a "Logout" button).
- **Primary Navigation**:
  - Users navigate from the **Dashboard** to a specific **League Details** view by clicking on a league card.
  - A breadcrumb or a "Back to Dashboard" link should be present on the League Details page for easy return navigation.
- **Secondary Navigation**:
  - Within the **League Details** view, navigation between Teams, Schedule, and Standings is handled by the `Tabs` component. This contextual navigation keeps the user focused on managing a single league without leaving the page.

## 5. Key Components

This is a list of key Shadcn/ui components that will be used across multiple views to maintain consistency and speed up development.

- **`Card`**: Used to display self-contained information, such as leagues on the Dashboard and individual items in mobile table views.
- **`Dialog`**: For modal forms that require user input without navigating away from the current view (e.g., creating a league, adding/editing a team, entering a match result).
- **`AlertDialog`**: A specific type of modal used to confirm destructive actions, such as deleting a team.
- **`Tabs`**: The core navigation element on the League Details page, allowing users to switch between different management contexts.
- **`Table`**: Used to display structured, tabular data for teams, matches, and standings. It will be configured to be responsive.
- **`Button`**: The standard component for all user-initiated actions.
- **`Input` & `Label`**: Standard form elements for data entry.
- **`Select`**: Used for controlled choices, such as selecting a match result from a list of valid scores.
- **`Toast`**: Provides non-intrusive, temporary feedback to the user after an action (e.g., "Team created successfully," "Error: Could not generate schedule").
- **`Skeleton`**: Used as a placeholder to indicate that content is loading, improving the perceived performance and preventing content layout shifts.

# TaskMap iOS

A fully offline, single-user daily task manager for iPhone, built natively with SwiftUI and SQLite. The interface is Persian and right-to-left, with a Jalali (Solar Hijri) calendar, Persian digits, and a GitHub-style activity heatmap.

TaskMap iOS is the native iOS port of the TaskMap daily task manager. It needs no server, no bot, no internet connection, and no user account: everything is stored locally on the device.

## Features

- **Offline by design** — all data lives in a local SQLite database at `Application Support/TaskMap/taskmap.sqlite`. No network requests, analytics, or accounts.
- **Persian RTL interface** — right-to-left layout with bundled Vazirmatn fonts (Regular, Medium, SemiBold, Bold) and Persian digits everywhere.
- **Follows the system appearance** — light and dark palettes are derived from the device color scheme; sheets, dialogs, and controls follow the same theme.
- **Three kinds of tasks**
  - Once (a single day)
  - Daily (repeats every day from its start date)
  - Weekly (repeats on the selected weekdays, Saturday = 0 … Friday = 6)
- **Day section** — Jalali full date, "Today" badge, "Back to today", progress text and bar, new-task field (200-character limit), tick/untick, title editing, and confirmed deletion (single day or from this day onward for repeating tasks).
- **Day filter** — show all, open, or completed tasks; progress and summary cards always count the whole day.
- **Activity overview** — three summary cards (perfect streak, perfect days, active days) and a 53-week GitHub-style heatmap with Jalali month and year labels, weekday markers, per-day completion intensity (per-day or fixed scale), today/selected highlights, and accessible labels for every cell.
- **Search** — live title search over the local database, matching Persian ی/ک with Arabic ي/ك and ignoring extra spaces; results are grouped by date and show completion state.
- **Monthly Jalali calendar** — a month grid with day numbers, completion dots, and today/selected highlights that jumps straight to the chosen day.
- **Local daily reminder** — an optional repeating local notification at a chosen time ("نوبت انجام تسک‌های امروز است.").
- **JSON backup and restore** — export tasks, completions, and exclusions to a versioned JSON file through the system file picker, and import it back with validation and a choice between replacing or merging inside a single SQLite transaction.

All UI text is in Persian. The app has no third-party dependencies; it uses only Foundation, SwiftUI, SQLite3, UserNotifications, CoreText, and UniformTypeIdentifiers.

## Requirements

- iOS 26.0 or later (as configured in the Xcode project)
- Xcode 26 or later
- iPhone (the UI is designed for phone screens)

## Getting started

1. Open `TaskMap iOS.xcodeproj` in Xcode.
2. Select the **TaskMap iOS** scheme and an iPhone simulator or device.
3. Press **Run** (⌘R).

Or build from the command line:

```sh
xcodebuild -project "TaskMap iOS.xcodeproj" \
  -scheme "TaskMap iOS" \
  -destination 'generic/platform=iOS Simulator' \
  build
```

## Tests

The core layer (`TaskMap iOS/Core`) depends only on Foundation and SQLite3, so its tests can be compiled and run from the command line on macOS:

```sh
xcrun --sdk macosx swiftc "TaskMap iOS/Core/"*.swift tests/run-tests.swift -o /tmp/taskmap-tests
/tmp/taskmap-tests
```

The suite exercises date keys and Jalali helpers, statistics and streak calculation, database schema and migrations, task validation, once/daily/weekly flows, completion and version handling, search, and JSON backup/restore.

## Project structure

```
TaskMap iOS.xcodeproj/        Xcode project (synchronized app folder)
TaskMap iOS/
  TaskMapApp.swift           App entry point: font registration, store injection, RTL layout
  Core/
    Database.swift           SQLite3 wrapper, connection setup, migrations (user_version 1 → 2)
    Dates.swift              Local date keys, Jalali conversions, Persian digits and names
    Stats.swift              Daily totals and activity summary (streak, perfect, active days)
    TaskCore.swift           Task logic: once/daily/weekly tasks, completions, exclusions, versions, search
    Backup.swift             Versioned JSON backup export, validation, import (replace or merge)
  Store/
    TaskStore.swift          Observable app state: today/selected day, tasks, stats, settings, reminders
    ReminderScheduler.swift  Local notification authorization, scheduling, and cancellation
  UI/
    ContentView.swift        Main screen: header, summary cards, day section, activity overview
    DaySectionView.swift     Day tasks: add/edit/delete, progress, filter, weekly weekday picker
    HeatmapView.swift        53-week activity map
    CalendarSheet.swift      Monthly Jalali calendar sheet
    Dialogs.swift            Edit title, settings, guide, search, and backup document support
    Theme.swift              Light/dark palettes and shared controls
    Fonts.swift              Vazirmatn font registration
  Resources/Fonts/           Vazirmatn font files and OFL license
  Utils/ApiKeyManager.swift  Template keychain helper
tests/run-tests.swift        Core test suite
```

## Data and storage

- **Database**: `Application Support/TaskMap/taskmap.sqlite` (SQLite, WAL journal mode, foreign keys on).
- **Tables**: `tasks`, `task_completions`, `task_exclusions`, `task_events`.
- **Schema version**: `PRAGMA user_version`; migration 1 creates the tables, migration 2 adds `tasks.weekdays` for weekly tasks.
- **Dates**: Gregorian `YYYY-MM-DD` keys for storage; Jalali (Persian) calendar for display. "Today" always uses the device's local timezone and refreshes when the app returns to the foreground or a new day starts.
- **Backup file**: JSON with `version: 1` and a list of tasks; each task carries `title`, `type`, `startDate`, `endDate`, `completions`, `exclusions`, and (for weekly tasks) `weekdays`. Files without `weekdays` remain valid. Unknown versions are rejected with a Persian message.

## Privacy

TaskMap iOS works completely offline. It makes no network requests, contains no analytics or tracking, and the only permission it may request is local notifications for the optional daily reminder. All data stays on the device until the user explicitly exports a backup file.

## Fonts

The app bundles [Vazirmatn](https://github.com/rastikerdar/vazirmatn) by Saber Rastikerdar under the SIL Open Font License 1.1. The license text is included at `TaskMap iOS/Resources/Fonts/OFL.txt`.

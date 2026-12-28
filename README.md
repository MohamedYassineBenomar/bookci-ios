# BookCi for iPhone and iPad

The iPhone version of the BookCi app (Google Play: `app.bookci.mobile`). Clients see and manage their bookings; barbers, stylists and business owners open their dashboards and get an alert for every new booking. The pages come from https://bookci.app; this repository is the app around them, made with [Capacitor](https://capacitorjs.com) 8.

© BookCi. All rights reserved.

## What is where

| Path | What it is |
|---|---|
| `www/` | The app's own pages: the first screen and "No internet connection" |
| `ios/App/App/` | The native part (Swift) |
| `ios/App/AppUITests/`, `tests/` | Tests on the simulator, against a stand-in for the site |
| `.github/workflows/build.yml` | Builds and tests every change on a Mac of GitHub |

| Native file | What it does |
|---|---|
| `RootViewController` | Keeps the pages clear of the clock and the camera; paints that strip in the page's colour |
| `PagesViewController` | The web view: swipe back, the site's "Log out" button |
| `PageLinks` | Where a link opens: in the app, on a sheet, or in Safari |
| `PageSheetController` | Receipts and QR sheets inside the app; print, save or send them as a PDF |
| `BookCiPlugin`, `ScannerViewController` | The QR code scanner; the way to the phone's Settings |
| `AppDelegate` | Alerts for new bookings (Firebase Cloud Messaging) |

## Build

`npm ci && npx cap sync ios`, then open `ios/App/App.xcodeproj` in Xcode 26 or newer. Without a Mac: push to `main` and read the workflow's results (log files and pictures of the simulator).

For alerts, `ios/App/App/GoogleService-Info.plist` is needed. It is not in this repository; without it the app runs, only without alerts.

The site recognises the app by `BookCiApp/iOS` at the end of the browser signature.

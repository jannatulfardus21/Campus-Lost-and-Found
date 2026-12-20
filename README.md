# DIU Campus Lost & Found

**Mobile Application Development | University group project**

Campus Lost & Found is an Android mobile application built with Flutter and Firebase for the Daffodil International University (DIU) community. It provides a common platform to report missing belongings, publish found-item reports and contact the person who created a report.

## Problem and objectives

Students often misplace ID cards, wallets, phones, books and other belongings on campus. Information shared through informal channels can be difficult to find. This application brings lost and found reports together in one searchable place and gives authorized administrators tools to manage the community.

## Main features

- Account registration and login using a verified `@diu.edu.bd` email address.
- Separate lost-item and found-item reporting forms.
- Photo attachment for both report types, including camera capture and gallery selection.
- Search by item or location, with All, Lost and Found filters.
- Item details, category, location, date, description and contact information.
- My Items page for managing a user's own reports and marking recovered items as resolved.
- In-app messaging between eligible report owners and interested members.
- SMS and call buttons that open the device's messaging or dialer app; SMS charges may apply.
- Admin panel with report overview, moderation and verified-member management.
- Account blocking and unblocking by an authorized administrator.
- Cloud-based data stored in Firestore.

## Screenshots

Actual screenshots captured from the Android application during development and testing.

| Home | Admin reports |
| --- | --- |
| <img src="screenshots/home.webp" alt="Home screen with reports and search" width="260"> | <img src="screenshots/admin-reports.webp" alt="Admin report management screen" width="260"> |

| Blocked account | Home after unblocking |
| --- | --- |
| <img src="screenshots/blocked-account.webp" alt="Blocked account notice" width="260"> | <img src="screenshots/unblocked-home.webp" alt="Access restored after unblocking" width="260"> |

## Technology stack

| Technology | Purpose |
| --- | --- |
| Flutter and Dart | Android application and user interface |
| Firebase Authentication | Email/password authentication and email verification |
| Cloud Firestore | Reports, member profiles, admin roles, blocking and chat data |
| Firestore Security Rules | Backend access control |
| image_picker | Camera and gallery image selection |
| url_launcher | SMS and dialer actions |
| Git and GitHub | Source control and release distribution |

## System workflow

1. A member signs up using a DIU email and verifies the email address.
2. After verification, the member can browse reports, search and create a lost or found report.
3. Other authorized members can view details and contact the report owner.
4. A report can be marked as resolved when the item is recovered.
5. An authorized administrator can moderate reports and block or unblock members.

An email-domain restriction verifies control of a DIU email account; it does not independently check current student enrollment.

## Project structure

```text
campus_lost_found/
├── android/             Android project and resources
├── lib/                 Flutter application source
│   └── main.dart        Application entry point
├── firebase/            Reference Firestore rules
├── screenshots/         Android app screenshots
├── pubspec.yaml         Packages and project settings
└── README.md
```

## Install the Android application

Once the release has been published:

1. Open the repository's **Releases** section.
2. Download the latest APK from **Assets**.
3. Open the APK on an Android phone and allow installation from that source if Android asks.
4. Open Campus Lost & Found and register or sign in with a verified DIU email address.

The release APK uses the project team's configured Firebase backend. Internet connectivity and an enabled account are required for normal operation.

## Run from source

Requirements: Flutter SDK, Android SDK/Android Studio, a configured Firebase project and a connected Android device or emulator.

1. Clone or download this repository, then open its root directory.
2. Install dependencies:

   ```bash
   flutter pub get
   ```

3. If Firebase client configuration is not included, configure your own Firebase project. Enable Email/Password authentication, create the Firestore database, and install the Firebase CLI and FlutterFire CLI. Sign in and run:

   ```bash
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android
   ```

4. In Firebase Console, verify that the production Firestore rules match the actual app's data model. The included `firebase/firestore-reference.rules` is the project's previously prepared reference; review it against the currently deployed rules before publishing. Disable anonymous sign-in. Create an authorized admin document under `admins/{uid}` with the boolean field `enabled: true` using Firebase Console.
5. Run the app:

   ```bash
   flutter devices
   flutter run
   ```

6. To build a release APK:

   ```bash
   flutter build apk --release
   ```

   Output: `build/app/outputs/flutter-apk/app-release.apk`.

## Security and limitations

The application is intended for verified DIU email accounts. Admin permissions and blocking should be enforced by Firestore rules as well as the interface. In-app conversations involving older anonymous reports may not be supported; use a report's SMS option if a valid phone number is available. Users should avoid publishing unnecessary sensitive information in report photos or descriptions. Do not commit passwords, service-account credentials or signing keys to the repository.

## Acknowledgment

Developed as a group project for the Mobile Application Development course at Daffodil International University.

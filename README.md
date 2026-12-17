# Book Tracker

**Your reading life, in one place.**

Project 2 for *Sistemas Móveis Empresariais* (Universidade Lusófona, 2026/2027).

| Student | Number |
|---|---|
| Rodrigo Alexandre | a22403871 |
| Neel Hariche | a22405422 |

---

## 1. Project Overview

Book Tracker is a Flutter app for keeping track of the books you own, the ones you're reading and the ones you want to read next. It started as our Project 1 (a simple Firestore CRUD app) and in this second project we turned it into a proper multi-user app.

Every user has their own account, either with email and password or with Google, and their own library stored in Cloud Firestore. You can add a book in three ways: search for it on Open Library, scan the barcode on the back cover, or type it in by hand. If the cover from Open Library is missing or wrong, you can take a photo of your copy and it gets uploaded to Firebase Storage.

The app also follows your progress. Each time you read, you log a session (the page where you stopped and how many minutes it took) and the book moves forward on its own, from "Want to read" to "Reading" to "Completed". The statistics screen shows how many books and pages you've read and your average rating.

The book page pulls extra information from Open Library, like the description and the main subjects, and suggests other books from the same genre that you can add with one tap. If you want to recommend a book to a friend, you can show them a QR code and they scan it with the app.

Some things we cared about: the app works offline (Firestore keeps changes on the phone and API responses are cached), every error shows a clear message instead of a crash, and each user can only see and change their own data, which is enforced by the security rules and not only by the app.

**Demo video:** https://youtu.be/GECJQdEW4YM

### Screenshots
| Library | Book details | Open Library info |
|---|---|---|
| ![Library](docs/screenshots/01-library.png) | ![Details](docs/screenshots/02-details.png) | ![About](docs/screenshots/08-about.png) |

| Add / edit | Barcode scanner | Statistics |
|---|---|---|
| ![Form](docs/screenshots/03-form.png) | ![Scanner](docs/screenshots/04-scanner.png) | ![Stats](docs/screenshots/05-stats.png) |

| Profile | Settings (dark mode) |
|---|---|
| ![Profile](docs/screenshots/06-profile.png) | ![Settings](docs/screenshots/10-dark.png) |

---

## 2. Features

### Main features

- **Accounts:** register and sign in with email and password or with Google, password reset by email, email verification, and the session is kept when you close the app
- **Library:** add, edit and delete books, with real-time updates
- **Search, filters and sorting:** search by title or author, filter by status, sort by date, title, author or rating
- **Reading progress:** current page, progress bar and a history of reading sessions
- **Statistics:** total books, pages read, average rating, favourite genre and recently updated books
- **Book covers:** from Open Library or a photo taken with the camera / picked from the gallery
- **Book page enriched with Open Library:** description, subjects and suggestions of similar books
- **Share a book:** QR code that another user can scan to add the same book
- **Profile:** name, photo (from Google), sign-in method, email verification status, edit name and sign out
- **Settings:** light, dark or system theme, saved in the user's account

### Native features

| Feature | How it's used |
|---|---|
| **Camera & gallery** (`image_picker`) | Take a photo of the cover or choose one from the gallery. The image is resized and compressed before upload |
| **Barcode & QR scanner** (`mobile_scanner`) | Scan the ISBN barcode of a book to fill in the form automatically, or scan a QR code shared by another user |
| **QR generation** (`qr_flutter`) | Each book with an ISBN can be shown as a QR code to share |

### API integration

We use the **Open Library API** in five different endpoints (details in [section 6](#6-api-documentation)). The API isn't just displayed, it feeds the app's main flows:

- searching or scanning a book fills in the form (title, author, pages, cover, ISBN)
- the book page shows the description from Open Library
- the suggestions can be added to the library straight away

Responses are cached on the device for 24 hours, and if there's no connection the app uses the last cached response.

### Firebase services

- **Firebase Authentication** (email/password and Google)
- **Cloud Firestore** (users, books, reading sessions and settings)
- **Firebase Storage** (cover photos)

---

## 3. Architecture

### Folder structure

```
lib/
├── main.dart                 # Firebase init, providers and theme
├── models/                   # Data classes (fromFirestore / toFirestore)
│   ├── book.dart
│   ├── reading_session.dart
│   ├── user_model.dart
│   ├── open_library_book.dart
│   └── reading_stats.dart
├── services/                 # Everything that talks to Firebase or the API
│   ├── auth_service.dart
│   ├── firestore_service.dart
│   ├── storage_service.dart
│   ├── open_library_service.dart
│   └── api_cache.dart
├── providers/                # App-wide state
│   ├── auth_provider.dart
│   ├── books_provider.dart
│   └── settings_provider.dart
├── screens/
│   ├── auth/                 # auth gate, login, register, forgot password
│   ├── home/                 # library list
│   ├── detail/               # book details and add/edit form
│   ├── search/               # Open Library search
│   ├── scanner/              # barcode / QR scanner
│   ├── stats/                # statistics
│   ├── profile/
│   └── settings/
├── widgets/
│   ├── common/               # dialogs and snackbars used everywhere
│   └── specific/             # book card, cover, stars, status chip
└── utils/
    ├── validators.dart       # form validation
    └── helpers.dart          # date formatting and ISBN parsing
firebase_rules/
├── firestore.rules
└── storage.rules
test/                         # unit tests (statistics and Open Library parsing)
```

### State management

We used **Provider**, with three providers:

- **`AuthProvider`** – who is signed in and whether a sign-in request is running. It listens to Firebase Auth and also saves the user profile in Firestore after sign-in.
- **`BooksProvider`** – the user's books, the active filter, search and sort, and all the operations on books (CRUD, reading sessions and cover uploads). It receives the user id from the `AuthProvider` through a `ChangeNotifierProxyProvider`, so when someone signs out and another person signs in, the library switches on its own.
- **`SettingsProvider`** – user preferences (for now the theme). It reads and writes `users/{uid}/settings/preferences`, so the theme follows the user to another phone.

We used **`setState`** only for state that belongs to one screen: form fields, the password visibility toggle, search results, upload progress, etc.

Controllers, stream subscriptions, the HTTP client and the camera controller are all released in `dispose()`.

### Design decisions

- **Layers:** screens → providers → services → Firebase / API. Screens never call Firebase directly. The Open Library service is created by the screens that use it (search, details, form) because its data is only needed on that screen and isn't app-wide state.
- **Services translate errors:** each service catches the Firebase or HTTP exceptions and throws its own exception (`AuthException`, `BookServiceException`, `StorageException`, `OpenLibraryException`) with a message ready to show to the user.
- **Models with `fromFirestore` / `toFirestore`:** every field has a default value, so an old or incomplete document doesn't crash the app.
- **Streams created once:** streams for `StreamBuilder` are created in `initState` or in the provider and not in `build`, otherwise the list would reload on every rebuild.

### Architecture diagram

```mermaid
flowchart TD
    UI["Screens & widgets"] --> P["Providers<br/>AuthProvider · BooksProvider · SettingsProvider"]
    UI --> OLS["OpenLibraryService"]
    P --> AS["AuthService"]
    P --> FSS["FirestoreService"]
    P --> SS["StorageService"]
    AS --> FA[("Firebase Auth")]
    FSS --> FS[("Cloud Firestore")]
    SS --> ST[("Firebase Storage")]
    OLS --> OL[("Open Library API")]
    OLS --> C[("ApiCache<br/>SharedPreferences")]
```

---

## 4. Setup Instructions

### Prerequisites

- Flutter 3.47.2 and Dart 3.13
- Android Studio with an Android emulator (or an Android phone)
- A Firebase account and a project on the **Blaze** plan (Firebase Storage needs it; our usage stays inside the free quota)
- Node.js, to install the Firebase CLI

### Firebase setup

1. Create a project in the [Firebase console](https://console.firebase.google.com) and switch it to the Blaze plan. We recommend setting a budget alert.
2. **Authentication → Sign-in method:** enable *Email/Password* and *Google*.
3. **Firestore Database:** create the database.
4. **Storage:** create the default bucket. Choosing a US region keeps it inside the free tier.
5. Install the tools and connect the app to your project:
   ```bash
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<your-project-id> --platforms=android
   ```
   This generates `lib/firebase_options.dart` and `android/app/google-services.json`. These files are not in the repository (they're in `.gitignore`), so each developer has to run this step.
6. **Google Sign-In:** add the SHA-1 of your debug key in *Project settings → Your apps → Android app → Add fingerprint*, then run `flutterfire configure` again:
   ```bash
   keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android
   ```
7. **Security rules:** copy `firebase_rules/firestore.rules` to *Firestore → Rules* and `firebase_rules/storage.rules` to *Storage → Rules*, and publish them.
8. **Index:** the status filter needs a composite index on the `books` collection (`status` ascending, `updatedAt` descending). The first time you use the filter, the debug console prints a link that creates it.

### Run the app

```bash
git clone https://github.com/a22403871RodrigoAlexandre/project2-book-library-rodrigo-neel.git
cd project2-book-library-rodrigo-neel
flutter pub get
flutter run
```

Run the tests with:

```bash
flutter test
```

### Environment notes

- There are no API keys to configure: Open Library is public.
- **Camera in the emulator:** in the Device Manager, edit the emulator and set *Camera → Back* to *Webcam0* to use the computer's webcam. Use *Cold Boot* after changing it.
- **Open Library blocked:** some Portuguese internet providers redirect `openlibrary.org` at the DNS level, which shows up in the app as a certificate error. On the emulator (or phone) you can fix it with *Settings → Network & internet → Private DNS* → `one.one.one.one`.

---

## 5. Firebase Configuration

### Firestore structure

```
users/{userId}                               user profile
    displayName, email, photoUrl, provider, createdAt, lastLoginAt

users/{userId}/books/{bookId}                the user's books
    title, author, genre, pages, currentPage, status, rating, notes,
    coverUrl, isbn, workKey, createdAt, updatedAt

users/{userId}/readingSessions/{sessionId}   reading sessions
    bookId, bookTitle, startPage, endPage, duration (minutes), date

users/{userId}/settings/preferences          user preferences
    themeMode, updatedAt
```

`status` is one of `want_to_read`, `reading` or `completed`. `workKey` is the book's id on Open Library (e.g. `/works/OL82563W`) and is used to fetch the description.

Queries we use: `where` (filter by status and sessions of a book), `orderBy` (most recently updated first) and `limit` (recent books on the statistics screen).

**Batch writes:**
- On the first sign-in, the profile and the default settings are created together in one batch, so there is never a profile without settings.
- When a book is deleted, its reading sessions are deleted in the same batch.

**Transaction:** logging a reading session reads the book, checks that the new page is after the current one and not past the last page, and then saves the session and updates the book's page (and status) together. If the book changes on another device in the meantime, Firestore retries with the new data.

### Storage organization

```
users/{userId}/books/{bookId}/cover_{timestamp}.jpg
```

The timestamp in the name gives each new photo a new URL, so the app never shows an old cached image. When the cover is replaced or removed, the old file is deleted, and when a book is deleted its whole folder is removed.

### Security rules

**Firestore** (`firebase_rules/firestore.rules`):
- A user can only read and write documents under `users/{their own uid}`. Everything else is blocked, including the old collections from Project 1.
- Books are validated on create and update: the title and author are required, pages must be between 1 and 50 000, the status must be one of the three valid values, the rating between 0 and 5 and `currentPage` can't be greater than the number of pages.
- Reading sessions can be created and deleted but not edited, and `endPage` has to be greater than `startPage`.

**Storage** (`firebase_rules/storage.rules`):
- A user can only access files under `users/{their own uid}/`.
- Uploads must be images (`image/*`) and smaller than 5 MB.

---

## 6. API Documentation

We use the [Open Library API](https://openlibrary.org/developers/api). It's free and doesn't need a key. We chose it because it has good data for books (including ISBNs and covers) and we already used it in Project 1.

### Endpoints

| Endpoint | Used for |
|---|---|
| `GET /search.json?q={query}&fields=...&limit=15` | Search by title, author or ISBN |
| `GET /isbn/{isbn}.json` | Find a book from the scanned barcode |
| `GET /authors/{id}.json` | Author name (the ISBN endpoint only returns author ids) |
| `GET /works/{id}.json` | Description and subjects of a book |
| `GET /subjects/{subject}.json?limit=11` | Similar books from the same genre |
| `https://covers.openlibrary.org/b/id/{coverId}-M.jpg` | Cover images |

### Example responses (shortened)

**Search** – `/search.json?q=harry+potter`
```json
{
  "numFound": 1234,
  "docs": [
    {
      "key": "/works/OL82563W",
      "title": "Harry Potter and the Philosopher's Stone",
      "author_name": ["J. K. Rowling"],
      "first_publish_year": 1997,
      "number_of_pages_median": 223,
      "cover_i": 10521270,
      "isbn": ["9780747532699", "0747532699"]
    }
  ]
}
```

**ISBN** – `/isbn/9780747532699.json`
```json
{
  "title": "Harry Potter and the Philosopher's Stone",
  "number_of_pages": 223,
  "covers": [10521270],
  "works": [{ "key": "/works/OL82563W" }],
  "authors": [{ "key": "/authors/OL23919A" }]
}
```

**Author** – `/authors/OL23919A.json`
```json
{ "name": "J. K. Rowling" }
```

**Work** – `/works/OL82563W.json`
```json
{
  "title": "Harry Potter and the Philosopher's Stone",
  "description": "Harry Potter has never even heard of Hogwarts...",
  "subjects": ["Magic", "Wizards", "Schools", "Fantasy fiction"]
}
```
The `description` can also come as an object (`{"type": "/type/text", "value": "..."}`), so the app accepts both.

**Subject** – `/subjects/fantasy.json?limit=11`
```json
{
  "name": "fantasy",
  "works": [
    {
      "key": "/works/OL27448W",
      "title": "The Lord of the Rings",
      "authors": [{ "name": "J.R.R. Tolkien" }],
      "cover_id": 14625765
    }
  ]
}
```

### Caching and errors

- Every response is saved with `shared_preferences` and reused for 24 hours.
- Without a connection, the app uses the last saved response even if it's older.
- Timeouts (10 s), no connection, `404` (book not found), `429` (too many requests) and invalid JSON all show a specific message.
- If the cache itself fails, it's ignored and the request goes to the network as normal.

---

## 7. Technologies Used

- **Flutter** 3.47.2 / **Dart** 3.13
- **Firebase:** Authentication, Cloud Firestore, Storage
- **Native:** camera and gallery, barcode/QR scanning

| Package | Version | What for |
|---|---|---|
| firebase_core | ^4.2.0 | Firebase initialisation |
| cloud_firestore | ^6.0.3 | Database |
| firebase_auth | ^6.7.1 | Authentication |
| firebase_storage | ^13.6.1 | Cover photos |
| google_sign_in | ^6.2.1 | Google sign-in |
| provider | ^6.0.0 | State management |
| http | ^1.1.0 | Open Library requests |
| shared_preferences | ^2.5.6 | API cache |
| image_picker | ^1.2.4 | Camera and gallery |
| mobile_scanner | ^7.0.0 | Barcode and QR scanning |
| qr_flutter | ^4.1.0 | QR code generation |

---

## 8. Challenges & Solutions

**Open Library stopped working at home.** Searches suddenly failed with `CERTIFICATE_VERIFY_FAILED: self signed certificate`. With `nslookup` we saw that our internet provider's DNS was sending `openlibrary.org` to a different server. We fixed it by using a private DNS on the emulator, and we also changed the code so this kind of error shows a clear message and falls back to the cache instead of failing silently.

**Search loading forever.** Before that, the search screen only caught Open Library errors. The certificate error was a different exception, so the loading spinner never stopped. We added a general `catch` so any unexpected error ends in a message with a "Try again" button.

**Switching users.** The books provider needs the current user id, but it's created before anyone signs in. We used a `ChangeNotifierProxyProvider` that passes the uid from the `AuthProvider`. Since that update runs during a build, notifying listeners there caused an error, so we delay the notification with `Future.microtask`.

**Editing a book reset its progress.** After adding reading sessions, we noticed that editing a book set `currentPage` back to 0, because the form builds a new `Book` instead of copying the old one. We now keep the current page from the original book.

**Transactions don't work offline.** Normal Firestore writes are queued when there's no connection, but transactions need the server. We wrapped transactions separately so the user gets a message saying sessions can only be saved online, instead of a generic error.

**Firebase Storage requires the Blaze plan.** Since late 2024, Storage doesn't work on the free Spark plan. We upgraded with a budget alert and picked a US region for the bucket, which is inside the free quota.

**QR code dialog didn't open.** `QrImageView` inside an `AlertDialog` throws an error because the dialog asks the content for its size before drawing it. Giving the QR a fixed size solved it.

**Google Sign-In versions.** Version 7 of `google_sign_in` changed the whole API, so we kept version 6, which works with the code from the labs. Each computer also needs its own SHA-1 registered in Firebase, otherwise Google sign-in fails with `ApiException: 10`.

**What we learned:** how to organise a Flutter app in layers, when to use a provider and when `setState` is enough, the difference between a batch and a transaction, how much of the security has to be in the rules and not only in the app, and that a lot of debugging is reading the error message carefully.

---

## 9. Future Enhancements

**With more time we would add:**
- Reading reminders with local notifications
- Biometric lock (fingerprint) when opening the app
- An offline banner so the user knows when they're working without a connection
- Portuguese and English versions of the app
- Editing and deleting reading sessions
- Sharing books that don't have an ISBN
- A yearly reading goal on the statistics screen
- Pagination for very large libraries
- iOS support (it's configured for Android only)

**Known limitations:**
- Only tested on Android.
- Suggested books don't include the number of pages, so it has to be typed in before saving.
- Open Library data isn't always complete: some books have no description, cover or page count.
- Open Library may be blocked by some internet providers (see [Environment notes](#environment-notes)).
- Google Sign-In needs the SHA-1 of each developer's computer registered in Firebase.

---

## 10. Credits

- **Book data and covers:** [Open Library](https://openlibrary.org) (Internet Archive)
- **Backend:** [Firebase](https://firebase.google.com)
- **Icons:** Material Icons (included in Flutter)
- **Documentation and tutorials:**
    - [FlutterFire documentation](https://firebase.flutter.dev)
    - [Flutter documentation](https://docs.flutter.dev)
    - [Open Library developer documentation](https://openlibrary.org/developers/api)
    - [Firebase Security Rules documentation](https://firebase.google.com/docs/rules)
    - The labs from the *Sistemas Móveis Empresariais* course
- **Packages:** all the packages listed in [section 7](#7-technologies-used), from [pub.dev](https://pub.dev)
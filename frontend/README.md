# Stall Management frontend (Flutter)

Works on Android, iOS, web and Windows. It needs the updated backend
(`stall_management_backend.zip`), running on port 8003.

All colours are in `lib/core/theme.dart`.

## 1. Start the app

Needs Flutter 3.24 or newer (`flutter --version`).

    cd stall_management_frontend
    flutter create --project-name stall_management --platforms=android,ios,web,windows .
    flutter pub get
    flutter analyze
    flutter test
    flutter run -d chrome            (or choose a phone or emulator)

`flutter create` only adds the android, ios, web and windows folders. It keeps
the files that are already here. Run it once.

### Server address

| Where the app runs | Address |
|---|---|
| Web or Windows | http://127.0.0.1:8003 (automatic) |
| Android emulator | http://10.0.2.2:8003 (automatic) |
| Real phone, same Wi-Fi | http://YOUR-COMPUTER-IP:8003, set under "Server address" on the login page |

## 2. Bazaars: area > location > bazaar > structure

1. Bazaars > choose PMC or PCMC > choose a location, such as Shivajinagar >
   choose a bazaar. Its complete stall map opens.
2. Main admin: "Add bazaar" asks for the corporation and location.
3. Open a bazaar > Create structure > Choose a shape: one line, two lines, L,
   square, U, curve, circle or rows. A preview shows the result.
4. Any other shape: "Draw a line" (stalls follow it) or "Place one by one".
5. Drag, turn or delete stalls. Add roads, gates and labels. Save.

The area list is in `lib/core/places.dart`. The place is saved in the existing
`city` field as "Shivajinagar, PMC", so the database does not change. Older
bazaars saved as "Shivajinagar" or "Kothrud, Pune" are shown under PMC.

The structure opens in 3D. The buttons on the map switch to the top view, turn
the bazaar and zoom. Editing uses the top view, with a 3D preview.
The 3D shapes and their colours are in `lib/core/scene3d.dart`.

### Bazaars by day, stall types and the graph

1. Bazaars > tap Monday. All Monday bazaars appear with location, structure and
   a graph of what they sell. The date is the next Monday (today, on a Monday).
   A bazaar appears only if its opening days are filled in.
2. Open a bazaar. Map > "What they sell" colours each stall by type. "Analysis"
   shows the graph, and every stall with its type and customer.
3. The type comes from the customer's "Products sold" for the booked date. If
   that is empty, it comes from the stall's own type. Main admin: Analysis >
   "Set stall types" sets many stalls at once.

Types, their colours and the words that match them (English and Marathi) are in
`lib/core/stall_types.dart`.

### Let sub-admins save structures

The backend allows only the main admin. In `app/routes/layouts.py`, in
`save_layout`, change

    require_roles("MAIN_ADMIN")

to

    require_roles("MAIN_ADMIN", "SUB_ADMIN")

and restart the backend. The app needs no change.

## 3. Import bazaars from Excel or PDF (main admin)

1. Bazaars > Import Excel or PDF > Choose file.
2. Check the list. "No location" and "Check location" show what needs a look.
3. Save. Nothing is stored before this step. Add the structures later.

The file can be a list below each day (SUNDAY, then number, bazaar, caretaker)
or a table with headings: Bazaar, Day, Caretaker, Location, Address. Scanned
PDFs and old .xls files cannot be read.

A bazaar on several days becomes one bazaar with several days, and each day has
its own caretaker. Importing again adds new days and changes caretakers. It
never removes anything or adds the same bazaar twice.

Societies and areas that are recognised are in `backend/app/services/places.py`.

## Before you publish the app

- Android: add `<uses-permission android:name="android.permission.INTERNET"/>`
  to `android/app/src/main/AndroidManifest.xml`.
- iOS: add `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` to
  `ios/Runner/Info.plist`.
- Put the backend behind HTTPS and set `FRONTEND_ORIGINS` for a hosted web app.

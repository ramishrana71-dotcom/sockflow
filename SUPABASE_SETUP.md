# SockFlow + Supabase (one-time setup, ~10 minutes)

1. **Create a project** at https://supabase.com (free plan is fine). Choose a strong database password and save it.
2. **Create the tables and rules**
   Dashboard -> *SQL Editor* -> *New query* -> paste the whole of `supabase/schema.sql` -> *Run*.
3. **Turn OFF e-mail confirmation**
   Dashboard -> *Authentication* -> *Providers* (or *Sign In / Providers*) -> *Email* -> switch **Confirm email** OFF -> Save.
   (The app creates accounts for the Admin and GMs directly; with confirmation ON they could not log in.)
4. **Copy the keys**
   Dashboard -> *Project Settings* -> *API*:
   - **Project URL**
   - **anon / public key**  (never the `service_role` key)
5. **Paste them** into `lib/app_config.dart` (the two `defaultValue: ''`), or run with
   `flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
6. Start the app. The login screen no longer says "Local mode". **Create the Admin account immediately** -
   the first account ever created becomes the Admin; after that the database refuses a second Admin.

## How accounts work
* Login = e-mail + password, stored by Supabase (passwords are hashed by Supabase, never visible to the app).
* Exactly **one Admin** (enforced by a unique index in the database). Trying to create another gives "An Admin already exists".
* The Admin adds **GM** accounts from the *Users* screen. GMs can work with stock, production, orders and dispatch, but cannot manage users.
* Anyone who signs up by calling the API directly gets role *Pending* and can read nothing.
* Dispatch runs inside the database (`create_dispatch`): stock and order balance are re-checked and the invoice number is
  assigned in one transaction, so two phones can never ship the same pairs twice.

## Admin sees what every GM enters
* Every record (material, customer, production, order, dispatch, stock movement) is stamped by the **database** with the
  logged-in user's e-mail (`created_by` / `created_by_name`) - it cannot be faked from the app.
* Cards show "Entered by <e-mail>". The Admin's *Users* screen shows, per GM, how many production / order / dispatch / stock
  entries they made; tapping a GM lists everything they entered, newest first.
* A GM is linked to the Admin who added them (`profiles.created_by`).
* All staff work on the same shared factory data (so stock, orders and dispatch always agree); the Admin can see all of it and who did what.

# SockFlow + Supabase (one-time setup, ~10 minutes)

1. **Create a project** at https://supabase.com (free plan is fine). Choose a strong database password and save it.
2. **Create the tables and rules**
   Dashboard -> *SQL Editor* -> *New query* -> paste the whole of `supabase/schema.sql` -> *Run*.
   (Already set up before? Run the new `schema.sql` again - it is safe to re-run and only adds the sign-up columns/functions.)
3. **Turn OFF e-mail confirmation**
   Dashboard -> *Authentication* -> *Providers* (or *Sign In / Providers*) -> *Email* -> switch **Confirm email** OFF -> Save.
   (People sign up inside the app; with confirmation ON they could not log in.)
4. **Copy the keys**
   Dashboard -> *Project Settings* -> *API*:
   - **Project URL**
   - **anon / public key**  (never the `service_role` key)
5. **Paste them** into `lib/app_config.dart` (the two `defaultValue: ''`), or run with
   `flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
6. Start the app. The login screen no longer says "Local mode". Sign up as **Admin (owner)** - you get your own factory.

## How accounts work
* **Sign Up** asks for: full name, email, username, phone number, role, password, confirm password.
* **Sign In** = the same **username** (or the e-mail) + password. Passwords are hashed by Supabase, never visible to the app.
  The app looks up the e-mail that belongs to the username (`email_for_username`) and signs in with it.
* **Anyone can sign up as an Admin (owner) - as many owners as you like - and every owner gets a completely separate factory.**
  An owner is logged in at once, starts with empty data, and never sees (or can touch) another owner's customers, orders, stock,
  production, dispatches, activity log or business name. Two owners may even use the same customer name.
* **A GM belongs to one owner.** On the Sign Up form a GM picks *GM* and types the **owner's username (or e-mail)**. There is **no
  approval step**: the GM is logged in at once and works only inside that owner's factory. Anyone who knows an owner's username can
  therefore join that factory, so the owner should only share it with their own staff - and can remove any GM in the *Users* screen.
* Roles and owners are decided by the database, never by the form (a forged `role` is ignored).
* Usernames and e-mails are unique across all owners.
* If you upgraded from an older version, run `supabase/schema.sql` again. Everything you already entered moves into the factory
  of the first Admin, existing GMs stay with that Admin, and sign-ups that were still waiting become GMs. Running it twice is safe.
* An owner can also add a **GM** directly with *Add GM* (active at once, no approval).
* Accounts created before this update have no username yet - they keep logging in with their e-mail.
* Anyone who signs up by calling the API directly gets role *Pending* and can read nothing.
* Dispatch runs inside the database (`create_dispatch`): stock and order balance are re-checked and the invoice number is
  assigned in one transaction, so two phones can never ship the same pairs twice.

## Admin sees what every GM enters
* Every record (material, customer, production, order, dispatch, stock movement) is stamped by the **database** with the
  logged-in user's e-mail (`created_by` / `created_by_name`) - it cannot be faked from the app.
* Cards show "Entered by <username>". The Admin's *Users* screen shows, per GM, how many production / order / dispatch / stock
  entries they made; tapping a GM lists everything they entered, newest first.
* A GM is linked to their owner (`profiles.owner_id`).
* The owner and that owner's GMs work on the same factory data (so stock, orders and dispatch always agree); the owner can see all of it and who did what. Other owners' factories are invisible to them.
* Sign-up is open, so anyone with the link can create their own empty factory. On Supabase's free plan keep an eye on the number of users and e-mail limits.
